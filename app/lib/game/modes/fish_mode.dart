// ignore_for_file: library_private_types_in_public_api
import 'dart:math';

import 'package:flutter/material.dart';

import '../fallback.dart';
import '../world.dart';

class _Fish extends Body {
  final String kind; // gold koi blue
  double speed;
  final double speedK; // 个体速度系数，实际巡游速度 = cruiseSpeed * speedK（跟随自适应难度）
  double cruise = 0;
  double anim = 0;
  double seed;
  double flee = 0; // 惊逃剩余时间
  double dive = 0; // >0 正在下潜消失
  double respawn = 0; // >0 等待重生
  double lastHit = -10;
  double sizeK;
  _Fish(super.pos, super.heading, this.kind, this.speed, this.seed, this.sizeK, this.speedK);
}

class FishMode extends GameMode {
  FishMode(super.w);

  final List<_Fish> fish = [];

  @override
  String get id => 'fish';
  @override
  String get bgKey => 'bg/bg_pond.png';
  @override
  Color get bgFallback => const Color(0xFF7EC3D8);
  @override
  Iterable<Body> get bodies => fish;

  double get len => 9.0 * cm * w.scale;
  double get cruiseSpeed => 5.5 * cm * w.speedMul;

  static const _kinds = ['blue', 'gold', 'koi', 'blue', 'gold', 'koi'];

  @override
  void start() {
    final n = (w.count + 1).clamp(2, 6);
    for (var i = 0; i < n; i++) {
      final k = w.rand(0.7, 1.2);
      final f = _Fish(w.randomPoint(margin: w.margin(len)), w.rand(-pi, pi), _kinds[i % _kinds.length],
          cruiseSpeed * k, w.rand(0, 100), w.rand(0.85, 1.15), k);
      fish.add(f);
    }
  }

  void _respawn(_Fish f) {
    final (p, a) = w.offscreenPoint(pad: len);
    f.pos = p;
    f.heading = a;
    f.dive = 0;
    f.flee = 0;
    f.speed = cruiseSpeed * f.speedK;
  }

  @override
  void update(double dt) {
    final s = w.size;
    for (final f in fish) {
      f.cruise = cruiseSpeed * f.speedK;
      if (f.respawn > 0) {
        f.respawn -= dt;
        if (f.respawn <= 0 && !w.resting) _respawn(f);
        continue;
      }
      if (f.dive > 0) {
        f.dive -= dt;
        f.pos += fromAngle(f.heading, f.speed * 0.5 * dt);
        if (f.dive <= 0) f.respawn = w.rand(1.5, 3.0);
        continue;
      }
      // 游走
      var desired = f.heading + smoothNoise(w.time * 0.6, f.seed) * 1.6 * dt * 3;
      if (!w.resting) {
        // 软边界：靠近边缘时转向中心
        final margin = w.margin(len * 0.9);
        final c = Offset(s.width / 2, s.height / 2);
        if (f.pos.dx < margin || f.pos.dx > s.width - margin || f.pos.dy < margin || f.pos.dy > s.height - margin) {
          desired = atan2(c.dy - f.pos.dy, c.dx - f.pos.dx);
        }
        // 分离：避免重叠
        for (final o in fish) {
          if (identical(o, f) || o.dive > 0 || o.respawn > 0) continue;
          final d = f.pos - o.pos;
          if (d.distance < len * 0.8 && d.distance > 0.1) {
            desired = turnToward(desired, atan2(d.dy, d.dx), 0.6);
          }
        }
      }
      final turnRate = f.flee > 0 ? 5.0 : 1.6;
      f.heading = turnToward(f.heading, desired, turnRate * dt);
      if (f.flee > 0) {
        f.flee -= dt;
        f.speed = lerpD(f.speed, f.cruise * 3.2, fr(0.2, dt));
      } else {
        // 偶尔冲刺一下
        if (w.chance(dt * 0.08)) f.flee = 0.4;
        f.speed = lerpD(f.speed, f.cruise * (0.7 + 0.5 * (smoothNoise(w.time * 0.3, f.seed + 9) + 1) / 2), fr(0.05, dt));
      }
      f.pos += fromAngle(f.heading, f.speed * dt);
      f.anim += dt * (0.8 + f.speed / f.cruise * 1.2);
      if (w.resting && w.isOffscreen(f.pos, pad: len)) f.respawn = 1e9;
    }
    // 偶尔自然的小涟漪
    if (w.chance(dt * 0.6)) w.fx.ripple(w.randomPoint(), maxR: 60, life: 1.6, color: const Color(0x55FFFFFF));
  }

  @override
  void paint(Canvas c) {
    paintBackground(c);
    w.fx.paintUnder(c, w.images);
    for (final f in fish) {
      if (f.respawn > 0) continue;
      final l = len * f.sizeK;
      final op = f.dive > 0 ? (f.dive / 0.8).clamp(0.0, 1.0) : 1.0;
      final sc = f.dive > 0 ? 0.7 + 0.3 * op : 1.0;
      // 水下阴影偏移更大
      drawShadow(c, f.pos + Offset(l * 0.12, l * 0.18), l * 0.75 * sc, l * 0.25 * sc,
          rot: f.heading, opacity: 0.7 * op);
      final frames = w.images.frames('fish/fish_${f.kind}', 4);
      if (frames.isNotEmpty) {
        drawSprite(c, frames[frameAt(f.anim, 3, frames.length)], f.pos, l * sc,
            rot: f.heading, flipY: cos(f.heading) < 0, opacity: op, anchor: const Offset(0.61, 0.5));
      } else {
        final (body, fin) = switch (f.kind) {
          'gold' => (const Color(0xFFFF9A2E), const Color(0xFFFFC46B)),
          'koi' => (const Color(0xFFF7F1E8), const Color(0xFFE5502F)),
          _ => (const Color(0xFF2F6BFF), const Color(0xFF7FB0FF)),
        };
        c.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, op));
        Fallback.fish(c, f.pos, l * sc, f.heading, f.anim % 1, body, fin);
        c.restore();
      }
    }
    _paintCaustics(c);
    w.fx.paintOver(c, w.images);
  }

  final Paint _caustic = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.2
    ..color = const Color(0x1FFFFFFF);

  void _paintCaustics(Canvas c) {
    final s = w.size;
    final t = w.time;
    for (var i = 0; i < 7; i++) {
      final y0 = s.height * (i + 0.5) / 7;
      final path = Path()..moveTo(0, y0);
      for (double x = 0; x <= s.width; x += 40) {
        path.lineTo(x, y0 + sin(x / 90 + t * 0.8 + i * 1.3) * 18 + sin(x / 37 - t * 1.1 + i) * 6);
      }
      c.drawPath(path, _caustic);
    }
  }

  @override
  bool paw(Offset p, double r, {bool swipe = false}) {
    if (!swipe) {
      w.fx.ripple(p, maxR: 150, life: 1.2);
      w.fx.droplets(p, n: 8);
      w.sound.play('splash', gain: 0.6, minGapMs: 120);
    } else if (w.chance(0.3)) {
      w.fx.ripple(p, maxR: 80, life: 0.8, color: const Color(0x77FFFFFF));
    }
    var hitAny = false;
    for (final f in fish) {
      if (f.respawn > 0 || f.dive > 0) continue;
      final d = (f.pos - p).distance;
      final l = len * f.sizeK;
      if (d < l * 0.32 + r * 0.5) {
        hitAny = true;
        w.hit(f.pos);
        w.fx.splash(f.pos, l * 0.9);
        w.sound.play('splash', gain: 1.0, minGapMs: 60);
        if (w.time - f.lastHit < 3.0) {
          // 3 秒内第二次拍中：抓到，鱼下潜
          w.caught(f.pos, color: const Color(0xFFBFE9FF));
          f.dive = 0.8;
          f.lastHit = -10;
        } else {
          f.lastHit = w.time;
          _scare(f, p);
        }
      } else if (d < l * 2.4) {
        _scare(f, p);
      }
    }
    return hitAny;
  }

  void _scare(_Fish f, Offset from) {
    final away = atan2(f.pos.dy - from.dy, f.pos.dx - from.dx);
    f.heading = turnToward(f.heading, away + w.rand(-0.5, 0.5), 1.5);
    f.flee = w.rand(0.6, 1.1);
  }

  @override
  void beginRest() {
    for (final f in fish) {
      if (f.respawn > 0) {
        f.respawn = 1e9;
        continue;
      }
      // 游向最近的边离开
      final s = w.size;
      final cands = [
        (f.pos.dx, pi),
        (s.width - f.pos.dx, 0.0),
        (f.pos.dy, -pi / 2),
        (s.height - f.pos.dy, pi / 2),
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      f.heading = cands.first.$2;
      f.flee = 0;
    }
  }
}
