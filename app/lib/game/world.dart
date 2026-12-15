import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/assets.dart';
import '../core/audio.dart';
import '../core/settings.dart';

/// Android 逻辑像素约为 1/160 英寸，1 cm ≈ 63 dp。手机和平板上猎物物理大小一致。
const double cm = 63.0;
const double tau = pi * 2;

double lerpD(double a, double b, double t) => a + (b - a) * t;

/// 帧率无关的平滑系数：[perFrame60] 是 60fps 下每帧的插值比例，按实际 [dt] 换算。
/// 120Hz 平板上和 60Hz 手机上的手感一致。
double fr(double perFrame60, double dt) => 1 - pow(1 - perFrame60, dt * 60).toDouble();

/// 归一化到 [-π, π)。用取模而不是循环：朝向会持续累加，循环次数会越来越多。
double wrapAngle(double a) {
  if (!a.isFinite) return 0;
  final r = (a + pi) % tau;
  return (r < 0 ? r + tau : r) - pi;
}

/// 朝 [target] 角度转向，单步最多 [maxStep] 弧度。
double turnToward(double current, double target, double maxStep) {
  final d = wrapAngle(target - current);
  if (d.abs() <= maxStep) return target;
  return current + maxStep * d.sign;
}

Offset fromAngle(double a, [double len = 1]) => Offset(cos(a) * len, sin(a) * len);

/// 平滑一维噪声（多正弦叠加），用于自然的游走。
double smoothNoise(double t, double seed) =>
    (sin(t * 1.0 + seed) * 0.5 + sin(t * 2.3 + seed * 1.7) * 0.3 + sin(t * 4.1 + seed * 2.9) * 0.2);

class Body {
  Offset pos;
  Offset vel = Offset.zero;
  double heading;
  Body(this.pos, [this.heading = 0]);
}

// ───────────────────────── 特效 ─────────────────────────

class _Paw {
  Offset pos;
  double rot;
  double size;
  double age = 0;
  final double life;
  _Paw(this.pos, this.rot, this.size, this.life);
}

class _Particle {
  Offset pos;
  Offset vel;
  double age = 0;
  final double life;
  final Color color;
  final double size;
  final int kind; // 0 圆点 1 闪光 2 水滴
  double spin;
  _Particle(this.pos, this.vel, this.life, this.color, this.size, this.kind, this.spin);
}

class _Ring {
  Offset pos;
  double age = 0;
  final double life;
  final double maxR;
  final Color color;
  _Ring(this.pos, this.life, this.maxR, this.color);
}

class _Splash {
  Offset pos;
  double age = 0;
  final double life;
  final double size;
  _Splash(this.pos, this.life, this.size);
}

class EffectLayer {
  final List<_Paw> _paws = [];
  final List<_Particle> _parts = [];
  final List<_Ring> _rings = [];
  final List<_Splash> _splashes = [];
  final Random _rng = Random();

  void paw(Offset p, double size) {
    _paws.add(_Paw(p, (_rng.nextDouble() - 0.5) * 0.9, size, 1.6));
    if (_paws.length > 24) _paws.removeAt(0);
  }

  void sparkle(Offset p, {int n = 14, Color color = const Color(0xFFFFF3A0), double speed = 260}) {
    for (var i = 0; i < n; i++) {
      final a = _rng.nextDouble() * tau;
      final s = speed * (0.4 + _rng.nextDouble() * 0.8);
      _parts.add(_Particle(p, fromAngle(a, s), 0.5 + _rng.nextDouble() * 0.5, color, 10 + _rng.nextDouble() * 16, 1,
          (_rng.nextDouble() - 0.5) * 8));
    }
  }

  void dust(Offset p, {int n = 8, Color color = const Color(0x66FFFFFF)}) {
    for (var i = 0; i < n; i++) {
      final a = _rng.nextDouble() * tau;
      _parts.add(_Particle(p, fromAngle(a, 60 + _rng.nextDouble() * 120), 0.4 + _rng.nextDouble() * 0.3, color,
          4 + _rng.nextDouble() * 6, 0, 0));
    }
  }

  void droplets(Offset p, {int n = 12}) {
    for (var i = 0; i < n; i++) {
      final a = _rng.nextDouble() * tau;
      _parts.add(_Particle(p, fromAngle(a, 120 + _rng.nextDouble() * 220), 0.45 + _rng.nextDouble() * 0.35,
          const Color(0xDDEAF8FF), 5 + _rng.nextDouble() * 7, 2, 0));
    }
  }

  void ripple(Offset p, {double maxR = 160, double life = 1.4, Color color = const Color(0xAAFFFFFF)}) {
    _rings.add(_Ring(p, life, maxR, color));
    if (_rings.length > 30) _rings.removeAt(0);
  }

  void splash(Offset p, double size) {
    _splashes.add(_Splash(p, 0.55, size));
  }

  void update(double dt) {
    for (final p in _paws) {
      p.age += dt;
    }
    _paws.removeWhere((p) => p.age >= p.life);
    for (final p in _parts) {
      p.age += dt;
      p.pos += p.vel * dt;
      p.vel = p.vel * pow(0.04, dt).toDouble();
      if (p.kind == 2) p.vel += Offset(0, 300 * dt);
    }
    _parts.removeWhere((p) => p.age >= p.life);
    for (final r in _rings) {
      r.age += dt;
    }
    _rings.removeWhere((r) => r.age >= r.life);
    for (final s in _splashes) {
      s.age += dt;
    }
    _splashes.removeWhere((s) => s.age >= s.life);
  }

  void paintUnder(Canvas c, ImageBank img) {
    final ripple = img['fx/ripple.png'];
    for (final r in _rings) {
      final t = r.age / r.life;
      final radius = r.maxR * Curves.easeOut.transform(t);
      final alpha = (1 - t) * (r.color.a);
      if (ripple != null) {
        drawSprite(c, ripple, r.pos, radius * 2, opacity: alpha);
      } else {
        c.drawCircle(
            r.pos,
            radius,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3 * (1 - t) + 1
              ..color = r.color.withValues(alpha: alpha));
      }
    }
    final paw = img['fx/paw_print.png'];
    for (final p in _paws) {
      final t = p.age / p.life;
      final op = (1 - t) * 0.55;
      if (paw != null) {
        drawSprite(c, paw, p.pos, p.size, rot: p.rot, opacity: op);
      } else {
        _fallbackPaw(c, p.pos, p.size, p.rot, op);
      }
    }
  }

  void paintOver(Canvas c, ImageBank img) {
    final splash = img['fx/splash.png'];
    for (final s in _splashes) {
      final t = s.age / s.life;
      if (splash != null) {
        drawSprite(c, splash, s.pos, s.size * (0.6 + t * 0.6), opacity: (1 - t) * 0.9);
      } else {
        final paint = Paint()..color = Colors.white.withValues(alpha: (1 - t) * 0.7);
        for (var i = 0; i < 8; i++) {
          final a = i / 8 * tau;
          c.drawCircle(s.pos + fromAngle(a, s.size * 0.35 * (0.4 + t)), s.size * 0.06 * (1 - t), paint);
        }
      }
    }
    final sparkle = img['fx/sparkle.png'];
    final paint = Paint();
    for (final p in _parts) {
      final t = p.age / p.life;
      final op = (1 - t).clamp(0.0, 1.0);
      if (p.kind == 1 && sparkle != null) {
        drawSprite(c, sparkle, p.pos, p.size * (1.2 - t * 0.5), rot: p.spin * p.age, opacity: op,
            tint: p.color);
      } else if (p.kind == 1) {
        paint.color = p.color.withValues(alpha: op);
        _star(c, p.pos, p.size * 0.5 * (1.2 - t * 0.5), p.spin * p.age, paint);
      } else {
        paint.color = p.color.withValues(alpha: p.color.a * op);
        c.drawCircle(p.pos, p.size * 0.5 * (1 - t * 0.5), paint);
      }
    }
  }

  static void _star(Canvas c, Offset o, double r, double rot, Paint paint) {
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final rr = i.isEven ? r : r * 0.35;
      final a = rot + i / 8 * tau;
      final pt = o + fromAngle(a, rr);
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    path.close();
    c.drawPath(path, paint);
  }

  static void _fallbackPaw(Canvas c, Offset o, double size, double rot, double op) {
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(rot);
    final p = Paint()..color = Colors.white.withValues(alpha: op);
    c.drawOval(Rect.fromCenter(center: Offset(0, size * 0.12), width: size * 0.42, height: size * 0.36), p);
    for (final t in const [Offset(-0.28, -0.12), Offset(-0.1, -0.28), Offset(0.1, -0.28), Offset(0.28, -0.12)]) {
      c.drawOval(Rect.fromCenter(center: t * size, width: size * 0.16, height: size * 0.2), p);
    }
    c.restore();
  }
}

// ───────────────────────── 绘制工具 ─────────────────────────

final Paint _spritePaint = Paint()..filterQuality = FilterQuality.medium;

/// 以 [anchor]（0–1 归一化）为中心把图片画在 [center]，宽度 [width]（高度按比例）。
void drawSprite(
  Canvas c,
  ui.Image img,
  Offset center,
  double width, {
  double rot = 0,
  bool flipX = false,
  bool flipY = false,
  double opacity = 1,
  Offset anchor = const Offset(0.5, 0.5),
  Color? tint,
}) {
  if (opacity <= 0.003) return;
  final h = width * img.height / img.width;
  c.save();
  c.translate(center.dx, center.dy);
  if (rot != 0) c.rotate(rot);
  if (flipX || flipY) c.scale(flipX ? -1 : 1, flipY ? -1 : 1);
  _spritePaint
    ..color = Color.fromRGBO(255, 255, 255, opacity.clamp(0.0, 1.0))
    ..colorFilter = tint == null ? null : ColorFilter.mode(tint, BlendMode.modulate);
  c.drawImageRect(
    img,
    Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
    Rect.fromLTWH(-anchor.dx * width, -anchor.dy * h, width, h),
    _spritePaint,
  );
  c.restore();
}

final Paint _shadowPaint = Paint()
  ..color = const Color(0x40000000)
  ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);

void drawShadow(Canvas c, Offset center, double w, double h, {double rot = 0, double opacity = 1}) {
  c.save();
  c.translate(center.dx, center.dy);
  c.rotate(rot);
  _shadowPaint.color = Color.fromRGBO(0, 0, 0, 0.25 * opacity);
  c.drawOval(Rect.fromCenter(center: Offset.zero, width: w, height: h), _shadowPaint);
  c.restore();
}

/// 平铺背景。[tileSize] 为一块瓷砖在屏幕上的逻辑像素宽度。
void paintTiledBackground(Canvas c, Size size, ui.Image? img, Color fallback, {double tileSize = 520}) {
  final rect = Offset.zero & size;
  if (img == null) {
    c.drawRect(rect, Paint()..color = fallback);
    // 后备纹理：细格子
    final p = Paint()
      ..color = Colors.black.withValues(alpha: 0.05)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 48) {
      c.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (double y = 0; y < size.height; y += 48) {
      c.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
    return;
  }
  // 着色器按 (图片, 缩放) 缓存，避免每帧新建原生对象
  if (!identical(_bgImg, img) || _bgTile != tileSize) {
    final sc = tileSize / img.width;
    _bgPaint = Paint()
      ..shader = ImageShader(img, TileMode.repeated, TileMode.repeated, Matrix4.diagonal3Values(sc, sc, 1).storage)
      ..filterQuality = FilterQuality.medium;
    _bgImg = img;
    _bgTile = tileSize;
  }
  c.drawRect(rect, _bgPaint!);
}

ui.Image? _bgImg;
double _bgTile = 0;
Paint? _bgPaint;

// ───────────────────────── 世界 ─────────────────────────

class GameWorld {
  Size size;
  final ImageBank images;
  final SoundBank sound;
  final AppSettings settings;
  final Random rng = Random();
  final EffectLayer fx = EffectLayer();
  final void Function(bool strong) haptic;

  /// 主人遥控模式：主人手指拖动控制猎物。
  bool remote;

  double time = 0;
  double difficulty = 1.0;
  int paws = 0;
  int hits = 0;
  int catches = 0;

  /// 正在休息（时间到，猎物离场）。
  bool resting = false;

  /// 当前正在处理的触点。同一次按下（含其滑动）最多计 1 次命中，保证命中率不超过 100%。
  int? currentPointer;
  final Set<int> _pointersHit = {};

  /// 触点抬起后调用，释放该触点的命中记录。
  void releasePointer(int pointer) => _pointersHit.remove(pointer);

  /// 安全边距：不超过短边的 [maxFrac]，避免大猎物在小屏上边界倒置。
  double margin(double raw, {double maxFrac = 0.25}) => min(raw, min(size.width, size.height) * maxFrac);

  // 自适应难度窗口
  final List<(double, int)> _events = []; // (时间, 0=拍 1=中 2=抓)
  double _evalTimer = 0;

  GameWorld({
    required this.size,
    required this.images,
    required this.sound,
    required this.settings,
    required this.haptic,
    this.remote = false,
  });

  double get speedMul =>
      settings.speed == SpeedLevel.adaptive ? difficulty : settings.speed.base;
  double get scale => settings.preyScale;
  int get count => settings.preyCount;

  double rand(double a, double b) => a + rng.nextDouble() * (b - a);
  bool chance(double p) => rng.nextDouble() < p;

  Offset randomPoint({double margin = 80}) {
    final m = min(margin, min(size.width, size.height) * 0.3);
    return Offset(rand(m, size.width - m), rand(m, size.height - m));
  }

  /// 屏幕外的一点（用于从边缘入场），返回点和朝内的方向角。
  (Offset, double) offscreenPoint({double pad = 120}) {
    final side = rng.nextInt(4);
    final w = size.width, h = size.height;
    return switch (side) {
      0 => (Offset(-pad, rand(0.15, 0.85) * h), 0.0),
      1 => (Offset(w + pad, rand(0.15, 0.85) * h), pi),
      2 => (Offset(rand(0.15, 0.85) * w, -pad), pi / 2),
      _ => (Offset(rand(0.15, 0.85) * w, h + pad), -pi / 2),
    };
  }

  /// 把点限制在屏幕内并留边距；屏幕比边距的两倍还小时退化为居中，避免 clamp 区间倒置。
  Offset clampIn(Offset p, double margin) {
    final mx = min(margin, size.width / 2), my = min(margin, size.height / 2);
    return Offset(p.dx.clamp(mx, size.width - mx), p.dy.clamp(my, size.height - my));
  }

  bool isOffscreen(Offset p, {double pad = 160}) =>
      p.dx < -pad || p.dy < -pad || p.dx > size.width + pad || p.dy > size.height + pad;

  void notePaw() {
    paws++;
    _events.add((time, 0));
  }

  void hit(Offset at) {
    final p = currentPointer;
    if (p == null || _pointersHit.add(p)) {
      hits++;
      _events.add((time, 1));
    }
    if (settings.vibration) haptic(false);
  }

  void caught(Offset at, {Color color = const Color(0xFFFFF3A0)}) {
    catches++;
    _events.add((time, 2));
    sound.play('catch', gain: 0.9, minGapMs: 200);
    fx.sparkle(at, n: 22, color: color, speed: 360);
    fx.ripple(at, maxR: 140, life: 0.8, color: const Color(0xCCFFFFFF));
    if (settings.vibration) haptic(true);
  }

  void update(double dt) {
    time += dt;
    fx.update(dt);
    _evalTimer += dt;
    if (_evalTimer >= 5) {
      _evalTimer = 0;
      _evaluateDifficulty();
    }
  }

  void _evaluateDifficulty() {
    _events.removeWhere((e) => time - e.$1 > 25);
    final pawsN = _events.where((e) => e.$2 == 0).length;
    final hitsN = _events.where((e) => e.$2 == 1).length;
    final catchN = _events.where((e) => e.$2 == 2).length;
    if (pawsN >= 4) {
      final rate = hitsN / pawsN;
      if (rate > 0.45 || catchN >= 4) {
        difficulty += 0.08;
      } else if (rate < 0.15) {
        difficulty -= 0.08;
      }
    } else if (pawsN == 0) {
      // 猫不感兴趣：回到中等速度，让猎物显得更活跃
      difficulty = lerpD(difficulty, 1.0, 0.2);
    }
    difficulty = difficulty.clamp(0.55, 1.7);
  }
}

/// 每种玩法的基类。
abstract class GameMode {
  final GameWorld w;
  GameMode(this.w);

  String get id;
  String get bgKey;
  Color get bgFallback;
  double get bgTile => 520;

  /// 需要在屏幕尺寸变化时按比例重映射的物体。
  Iterable<Body> get bodies;

  void start();
  void update(double dt);
  void paint(Canvas c);

  /// 猫拍击。[swipe] 为滑动过程中的检测。返回是否命中。
  bool paw(Offset p, double r, {bool swipe = false});

  void ownerDrag(Offset p) {}
  void ownerRelease() {}

  /// 时间到：让猎物离场或躲起来。
  void beginRest() {}

  void resized(Size oldSize, Size newSize) {
    if (!validResize(oldSize, newSize)) return;
    for (final b in bodies) {
      b.pos = scalePoint(b.pos, oldSize, newSize);
    }
  }

  static bool validResize(Size o, Size n) => o.width > 0 && o.height > 0 && n.width > 0 && n.height > 0;

  static Offset scalePoint(Offset p, Size o, Size n) => Offset(p.dx * n.width / o.width, p.dy * n.height / o.height);

  void dispose() {}

  void paintBackground(Canvas c) =>
      paintTiledBackground(c, w.size, w.images[bgKey], bgFallback, tileSize: bgTile);

  /// 帧动画索引。
  int frameAt(double t, double fps, int n) => n == 0 ? 0 : (t * fps).floor() % n;
}
