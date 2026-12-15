import 'dart:math';

import 'package:flutter/material.dart';

import '../fallback.dart';
import '../world.dart';

class FeatherMode extends GameMode {
  FeatherMode(super.w);

  static const n = 16;
  final List<Offset> pts = [];
  final List<Offset> prev = [];
  final Body anchor = Body(Offset.zero);
  Offset anchorGoal = Offset.zero;
  double moveTimer = 0;
  double grabTimer = 0;
  Offset grabAt = Offset.zero;
  int grabs = 0;
  Offset? _remote;
  double seed = 0;
  double bellCooldown = 0;

  @override
  String get id => 'feather';
  @override
  String get bgKey => 'bg/bg_wood.png';
  @override
  Color get bgFallback => const Color(0xFFD8B98F);
  @override
  Iterable<Body> get bodies => [anchor];

  double get ropeLen => min(w.size.height * 0.55, 22 * cm);
  double get seg => ropeLen / (n - 1);
  double get featherLen => 9 * cm * w.scale;

  @override
  void start() {
    seed = w.rand(0, 100);
    anchor.pos = Offset(w.size.width / 2, w.size.height * 0.08);
    anchorGoal = anchor.pos;
    pts.clear();
    prev.clear();
    for (var i = 0; i < n; i++) {
      final p = anchor.pos + Offset(0, seg * i);
      pts.add(p);
      prev.add(p);
    }
  }

  @override
  void resized(Size oldSize, Size newSize) {
    if (!GameMode.validResize(oldSize, newSize)) return;
    super.resized(oldSize, newSize);
    final sx = newSize.width / oldSize.width, sy = newSize.height / oldSize.height;
    for (var i = 0; i < pts.length; i++) {
      pts[i] = Offset(pts[i].dx * sx, pts[i].dy * sy);
      prev[i] = pts[i];
    }
    anchorGoal = Offset(anchorGoal.dx * sx, anchorGoal.dy * sy);
  }

  void _pickGoal() {
    final s = w.size;
    final r = w.rng.nextDouble();
    if (r < 0.35) {
      // 快速横扫
      anchorGoal = Offset(w.rand(0.05, 0.95) * s.width, w.rand(0.0, 0.3) * s.height);
      moveTimer = w.rand(0.5, 1.1);
    } else if (r < 0.6) {
      // 往下探，让羽毛贴地拖行
      anchorGoal = Offset(w.rand(0.2, 0.8) * s.width, w.rand(0.3, 0.55) * s.height);
      moveTimer = w.rand(1.0, 2.0);
    } else {
      // 小幅抖动逗弄
      anchorGoal = anchor.pos + Offset(w.rand(-1, 1) * 3 * cm, w.rand(-1, 1) * 2 * cm);
      moveTimer = w.rand(0.6, 1.4);
    }
  }

  @override
  void update(double dt) {
    bellCooldown -= dt;
    final s = w.size;
    if (_remote != null) {
      anchorGoal = _remote!;
    } else if (w.resting) {
      anchorGoal = Offset(s.width / 2, -ropeLen - featherLen * 1.5);
    } else {
      moveTimer -= dt;
      if (moveTimer <= 0) _pickGoal();
    }
    // 锚点追随目标（带噪声抖动）
    final wob = Offset(smoothNoise(w.time * 3, seed), smoothNoise(w.time * 3, seed + 5)) * (0.6 * cm);
    final follow = (_remote != null ? 14.0 : 5.0 * w.speedMul) * dt;
    anchor.pos = Offset.lerp(anchor.pos, anchorGoal + (_remote == null ? wob : Offset.zero), follow.clamp(0.0, 1.0))!;

    if (grabTimer > 0) {
      grabTimer -= dt;
      if (grabTimer <= 0 && _remote == null && !w.resting) {
        // 被抓后猛地抽走
        final away = atan2(anchor.pos.dy - grabAt.dy, anchor.pos.dx - grabAt.dx);
        anchorGoal = anchor.pos + fromAngle(away, 8 * cm);
        anchorGoal = Offset(anchorGoal.dx.clamp(0, s.width), anchorGoal.dy.clamp(-s.height * 0.1, s.height * 0.5));
        moveTimer = 0.6;
        w.sound.play('bell', gain: 0.8);
      }
    }

    // Verlet 积分
    const gravity = Offset(0, 380);
    const sub = 2;
    final h = dt / sub;
    final damp = pow(0.12, h).toDouble(); // 每个子步只衰减子步时长，避免阻尼被算两次
    for (var k = 0; k < sub; k++) {
      for (var i = 1; i < n; i++) {
        final v = (pts[i] - prev[i]) * damp;
        prev[i] = pts[i];
        pts[i] = pts[i] + v + gravity * h * h;
      }
      pts[0] = anchor.pos;
      if (grabTimer > 0) pts[n - 1] = grabAt;
      for (var it = 0; it < 10; it++) {
        for (var i = 0; i < n - 1; i++) {
          final d = pts[i + 1] - pts[i];
          final dist = d.distance;
          if (dist == 0) continue;
          final diff = (dist - seg) / dist;
          final corr = d * diff * 0.5;
          if (i == 0) {
            pts[i + 1] -= corr * 2;
          } else if (i + 1 == n - 1 && grabTimer > 0) {
            pts[i] += corr * 2;
          } else {
            pts[i] += corr;
            pts[i + 1] -= corr;
          }
        }
      }
    }
    // 甩得快时铃铛响
    final tipV = (pts[n - 1] - prev[n - 1]).distance / max(h, 1e-4);
    if (tipV > 1500 && bellCooldown <= 0) {
      w.sound.play('bell', gain: 0.35);
      bellCooldown = 0.8;
    }
  }

  Offset get _featherCenter {
    final a = _tipAngle;
    return pts[n - 1] + fromAngle(a, featherLen * 0.5);
  }

  double get _tipAngle {
    final d = pts[n - 1] - pts[n - 2];
    return atan2(d.dy, d.dx);
  }

  @override
  void paint(Canvas c) {
    paintBackground(c);
    w.fx.paintUnder(c, w.images);
    // 羽毛影子
    final fc = _featherCenter;
    drawShadow(c, fc + const Offset(10, 16), featherLen * 0.35, featherLen * 0.9, rot: _tipAngle - pi / 2, opacity: 0.8);
    // 棍子：从屏幕外伸到锚点
    final stickDir = Offset(0, -1);
    c.drawLine(
        anchor.pos,
        anchor.pos + stickDir * (w.size.height * 0.8),
        Paint()
          ..color = const Color(0xFF8B5A2B)
          ..strokeWidth = 0.8 * cm
          ..strokeCap = StrokeCap.round);
    // 绳子
    final rope = Path()..moveTo(pts[0].dx, pts[0].dy);
    for (var i = 1; i < n - 1; i++) {
      final mid = (pts[i] + pts[i + 1]) / 2;
      rope.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
    }
    rope.lineTo(pts[n - 1].dx, pts[n - 1].dy);
    c.drawPath(
        rope,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = const Color(0xFF2A2A2A));
    // 羽毛（挂点在顶端，沿 +y 方向）
    final rot = _tipAngle - pi / 2;
    final img = w.images['feather/feather.png'];
    final flutter = sin(w.time * 18) * 0.06;
    if (img != null) {
      drawSprite(c, img, pts[n - 1], featherLen / 3, rot: rot + flutter, anchor: const Offset(0.5, 0.02));
    } else {
      Fallback.feather(c, pts[n - 1], featherLen, rot + flutter);
    }
    // 铃铛
    c.drawCircle(pts[n - 1], 0.45 * cm, Paint()..color = const Color(0xFFE8C547));
    c.drawCircle(pts[n - 1] + const Offset(-3, -3), 0.15 * cm, Paint()..color = const Color(0xFFFFF4C0));
    w.fx.paintOver(c, w.images);
  }

  @override
  bool paw(Offset p, double r, {bool swipe = false}) {
    if (grabTimer > 0) return false;
    final fc = _featherCenter;
    final tip = pts[n - 1];
    final d = min((fc - p).distance, (tip - p).distance);
    if (d < featherLen * 0.38 + r * 0.5) {
      w.hit(fc);
      grabs++;
      grabAt = p;
      grabTimer = 0.45;
      w.sound.play('rustle', gain: 0.9);
      w.fx.dust(p, n: 8, color: const Color(0xAA9FC4FF));
      if (grabs % 3 == 0) w.caught(fc, color: const Color(0xFFBFD6FF));
      return true;
    }
    // 绳子也能被拍到（不计命中，只拨动）
    for (var i = n ~/ 2; i < n; i++) {
      if ((pts[i] - p).distance < r + 12) {
        prev[i] = pts[i] - (pts[i] - p) * 0.3;
        break;
      }
    }
    return false;
  }

  @override
  void ownerDrag(Offset p) => _remote = p;
  @override
  void ownerRelease() {
    _remote = null;
    moveTimer = 0.3;
  }

  @override
  void beginRest() => _remote = null;
}
