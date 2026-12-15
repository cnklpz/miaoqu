import 'dart:math';

import 'package:flutter/material.dart';

/// 素材缺失时的矢量后备绘制。所有函数在局部坐标系绘制：原点为中心，朝向 +x（虫子/蝴蝶朝 -y）。
class Fallback {
  static final Paint _p = Paint()..isAntiAlias = true;
  static final Paint _s = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = true;

  static void _begin(Canvas c, Offset o, double rot, bool flipX) {
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(rot);
    if (flipX) c.scale(-1, 1);
  }

  /// 老鼠：[len] 为身长（不含尾），[phase] 0–1 跑动相位。
  static void mouse(Canvas c, Offset o, double len, double rot, double phase, {bool idle = false}) {
    _begin(c, o, rot, false);
    final wob = idle ? 0.0 : sin(phase * 2 * pi) * 0.12;
    // 尾巴
    _s
      ..color = const Color(0xFFD9A3A0)
      ..strokeWidth = len * 0.05;
    final tail = Path()..moveTo(-len * 0.45, 0);
    tail.cubicTo(-len * 0.8, len * (0.15 + wob), -len * 1.0, -len * (0.12 + wob), -len * 1.25, len * 0.05);
    c.drawPath(tail, _s);
    // 脚
    _p.color = const Color(0xFFE8B4B0);
    for (final f in [const Offset(0.25, 0.28), const Offset(0.25, -0.28), const Offset(-0.25, 0.3), const Offset(-0.25, -0.3)]) {
      final k = f.dx > 0 ? wob : -wob;
      c.drawCircle(Offset(f.dx * len + k * len * 0.6, f.dy * len), len * 0.06, _p);
    }
    // 身体
    _p.color = const Color(0xFF8E8E94);
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: len * 0.95, height: len * 0.55), _p);
    _p.color = const Color(0xFFA9A9AF);
    c.drawOval(Rect.fromCenter(center: Offset(len * 0.05, 0), width: len * 0.6, height: len * 0.32), _p);
    // 头
    _p.color = const Color(0xFF8E8E94);
    final head = Path()
      ..moveTo(len * 0.25, -len * 0.22)
      ..quadraticBezierTo(len * 0.6, -len * 0.16, len * 0.72, 0)
      ..quadraticBezierTo(len * 0.6, len * 0.16, len * 0.25, len * 0.22)
      ..close();
    c.drawPath(head, _p);
    // 耳朵
    for (final s in [-1.0, 1.0]) {
      _p.color = const Color(0xFF7A7A80);
      c.drawCircle(Offset(len * 0.32, s * len * 0.24), len * 0.13, _p);
      _p.color = const Color(0xFFF0B8B8);
      c.drawCircle(Offset(len * 0.33, s * len * 0.24), len * 0.08, _p);
    }
    // 鼻子、眼睛
    _p.color = const Color(0xFFF08A9A);
    c.drawCircle(Offset(len * 0.72, 0), len * 0.04, _p);
    _p.color = Colors.black;
    for (final s in [-1.0, 1.0]) {
      c.drawCircle(Offset(len * 0.52, s * len * 0.09), len * 0.035, _p);
    }
    // 胡须
    _s
      ..color = const Color(0xAAFFFFFF)
      ..strokeWidth = 1;
    for (final s in [-1.0, 1.0]) {
      for (final d in [-0.08, 0.0, 0.08]) {
        c.drawLine(Offset(len * 0.66, s * len * 0.04), Offset(len * 0.82, s * len * (0.16 + d)), _s);
      }
    }
    c.restore();
  }

  static void hole(Canvas c, Offset o, double w, double rot) {
    _begin(c, o, rot, false);
    _p.color = const Color(0xFF6B4A2E);
    c.drawArc(Rect.fromCenter(center: Offset.zero, width: w * 1.15, height: w * 1.15), pi, pi, true, _p);
    _p.color = const Color(0xFF151010);
    c.drawArc(Rect.fromCenter(center: Offset.zero, width: w, height: w), pi, pi, true, _p);
    c.restore();
  }

  static void fish(Canvas c, Offset o, double len, double rot, double phase, Color body, Color fin) {
    _begin(c, o, rot, false);
    final sw = sin(phase * 2 * pi);
    // 尾鳍
    _p.color = fin.withValues(alpha: 0.85);
    final tail = Path()
      ..moveTo(-len * 0.32, 0)
      ..lineTo(-len * 0.55, -len * 0.2 + sw * len * 0.1)
      ..quadraticBezierTo(-len * 0.48, sw * len * 0.08, -len * 0.55, len * 0.2 + sw * len * 0.1)
      ..close();
    c.drawPath(tail, _p);
    // 胸鳍
    for (final s in [-1.0, 1.0]) {
      c.drawOval(
          Rect.fromCenter(center: Offset(len * 0.08, s * len * 0.14), width: len * 0.18, height: len * 0.08), _p);
    }
    // 身体
    _p.color = body;
    final b = Path()
      ..moveTo(len * 0.42, 0)
      ..quadraticBezierTo(len * 0.25, -len * 0.18, -len * 0.05, -len * 0.14)
      ..quadraticBezierTo(-len * 0.3, -len * 0.06 + sw * len * 0.03, -len * 0.36, sw * len * 0.04)
      ..quadraticBezierTo(-len * 0.3, len * 0.06 + sw * len * 0.03, -len * 0.05, len * 0.14)
      ..quadraticBezierTo(len * 0.25, len * 0.18, len * 0.42, 0)
      ..close();
    c.drawPath(b, _p);
    // 背脊高光
    _s
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = len * 0.03;
    c.drawLine(Offset(len * 0.25, 0), Offset(-len * 0.2, sw * len * 0.02), _s);
    _p.color = Colors.black;
    for (final s in [-1.0, 1.0]) {
      c.drawCircle(Offset(len * 0.3, s * len * 0.07), len * 0.025, _p);
    }
    c.restore();
  }

  /// 瓢虫/甲虫（朝 -y）
  static void bug(Canvas c, Offset o, double size, double rot, double phase, {bool beetle = false, bool flying = false}) {
    _begin(c, o, rot, false);
    final legWob = sin(phase * 2 * pi) * size * 0.05;
    _s
      ..color = Colors.black
      ..strokeWidth = size * 0.035;
    for (final s in [-1.0, 1.0]) {
      for (var i = -1; i <= 1; i++) {
        final y = i * size * 0.16;
        final w = (i.isEven ? legWob : -legWob) * s;
        c.drawLine(Offset(s * size * 0.2, y), Offset(s * size * 0.42, y + w - size * 0.04 * i), _s);
      }
    }
    if (flying) {
      _p.color = Colors.white.withValues(alpha: 0.5);
      for (final s in [-1.0, 1.0]) {
        c.save();
        c.rotate(s * (0.6 + sin(phase * 20) * 0.2));
        c.drawOval(Rect.fromCenter(center: Offset(s * size * 0.3, size * 0.05), width: size * 0.4, height: size * 0.7), _p);
        c.restore();
      }
    }
    _p.color = beetle ? const Color(0xFF1F6FB0) : const Color(0xFFE53424);
    c.drawOval(Rect.fromCenter(center: Offset(0, size * 0.05), width: size * 0.62, height: size * 0.74), _p);
    _p.color = Colors.black;
    c.drawOval(Rect.fromCenter(center: Offset(0, -size * 0.33), width: size * 0.38, height: size * 0.24), _p);
    if (!beetle) {
      for (final d in const [Offset(-0.15, -0.05), Offset(0.15, -0.05), Offset(-0.17, 0.2), Offset(0.17, 0.2), Offset(0, 0.3)]) {
        c.drawCircle(d * size, size * 0.07, _p);
      }
      _s.strokeWidth = size * 0.02;
      c.drawLine(Offset(0, -size * 0.22), Offset(0, size * 0.42), _s);
    } else {
      _p.color = Colors.white.withValues(alpha: 0.35);
      c.drawOval(Rect.fromCenter(center: Offset(-size * 0.1, -size * 0.05), width: size * 0.12, height: size * 0.35), _p);
    }
    c.restore();
  }

  /// 蝴蝶（朝 -y），[open] 0–1 翅膀张开程度
  static void butterfly(Canvas c, Offset o, double size, double rot, double open) {
    _begin(c, o, rot, false);
    final sx = 0.15 + open * 0.85;
    for (final s in [-1.0, 1.0]) {
      c.save();
      c.scale(s * sx, 1);
      _p.color = const Color(0xFFFFD23F);
      c.drawPath(
          Path()
            ..moveTo(0, -size * 0.05)
            ..cubicTo(size * 0.25, -size * 0.55, size * 0.55, -size * 0.35, size * 0.45, -size * 0.05)
            ..close(),
          _p);
      _p.color = const Color(0xFF3A7BFF);
      c.drawPath(
          Path()
            ..moveTo(0, 0)
            ..cubicTo(size * 0.35, size * 0.05, size * 0.4, size * 0.4, size * 0.12, size * 0.35)
            ..close(),
          _p);
      _p.color = Colors.black;
      c.drawCircle(Offset(size * 0.32, -size * 0.22), size * 0.05, _p);
      c.restore();
    }
    _p.color = const Color(0xFF2A2420);
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: size * 0.07, height: size * 0.5), _p);
    _s
      ..color = const Color(0xFF2A2420)
      ..strokeWidth = 1.2;
    c.drawLine(Offset(0, -size * 0.24), Offset(-size * 0.1, -size * 0.38), _s);
    c.drawLine(Offset(0, -size * 0.24), Offset(size * 0.1, -size * 0.38), _s);
    c.restore();
  }

  /// 麻雀侧视（朝 +x）。[pose] 0 飞 1 站 2 啄
  static void bird(Canvas c, Offset o, double size, bool flipX, int pose, double phase) {
    _begin(c, o, 0, flipX);
    final peck = pose == 2;
    // 尾巴
    _p.color = const Color(0xFF6B4A33);
    c.drawPath(
        Path()
          ..moveTo(-size * 0.2, -size * 0.02)
          ..lineTo(-size * 0.48, -size * 0.12)
          ..lineTo(-size * 0.46, size * 0.04)
          ..close(),
        _p);
    // 身体
    _p.color = const Color(0xFF9C7350);
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: size * 0.55, height: size * 0.36), _p);
    _p.color = const Color(0xFFE7D6BE);
    c.drawOval(Rect.fromCenter(center: Offset(size * 0.04, size * 0.07), width: size * 0.38, height: size * 0.2), _p);
    // 头
    final hp = peck ? Offset(size * 0.3, size * 0.12) : Offset(size * 0.25, -size * 0.14);
    _p.color = const Color(0xFF7A5537);
    c.drawCircle(hp, size * 0.14, _p);
    _p.color = Colors.black;
    c.drawCircle(hp + Offset(size * 0.05, -size * 0.02), size * 0.025, _p);
    _p.color = const Color(0xFFE0A83A);
    c.drawPath(
        Path()
          ..moveTo(hp.dx + size * 0.12, hp.dy - size * 0.03)
          ..lineTo(hp.dx + size * 0.24, hp.dy + (peck ? size * 0.06 : 0))
          ..lineTo(hp.dx + size * 0.12, hp.dy + size * 0.04)
          ..close(),
        _p);
    // 翅膀
    _p.color = const Color(0xFF5C3F2A);
    if (pose == 0) {
      final up = sin(phase * 2 * pi);
      c.drawPath(
          Path()
            ..moveTo(-size * 0.1, -size * 0.05)
            ..quadraticBezierTo(size * 0.05, -size * (0.1 + 0.4 * up), size * 0.15, -size * (0.05 + 0.35 * up))
            ..lineTo(size * 0.1, -size * 0.02)
            ..close(),
          _p);
    } else {
      c.drawOval(Rect.fromCenter(center: Offset(-size * 0.05, -size * 0.02), width: size * 0.36, height: size * 0.18), _p);
      _s
        ..color = const Color(0xFFB07A3A)
        ..strokeWidth = size * 0.025;
      c.drawLine(Offset(0, size * 0.16), Offset(-size * 0.02, size * 0.3), _s);
      c.drawLine(Offset(size * 0.08, size * 0.16), Offset(size * 0.08, size * 0.3), _s);
    }
    c.restore();
  }

  /// 羽毛：挂点在原点，沿 +y 方向下垂。
  static void feather(Canvas c, Offset o, double len, double rot) {
    _begin(c, o, rot, false);
    final colors = [const Color(0xFF2F6BFF), const Color(0xFFFFD23F), const Color(0xFF39B0FF)];
    for (var i = 0; i < 3; i++) {
      c.save();
      c.rotate((i - 1) * 0.25);
      _p.color = colors[i];
      c.drawPath(
          Path()
            ..moveTo(0, len * 0.08)
            ..quadraticBezierTo(len * 0.16, len * 0.5, 0, len)
            ..quadraticBezierTo(-len * 0.16, len * 0.5, 0, len * 0.08)
            ..close(),
          _p);
      _s
        ..color = Colors.white.withValues(alpha: 0.6)
        ..strokeWidth = 1.2;
      c.drawLine(Offset(0, len * 0.08), Offset(0, len * 0.95), _s);
      c.restore();
    }
    _p.color = const Color(0xFFDDDDDD);
    c.drawCircle(Offset.zero, len * 0.06, _p);
    c.restore();
  }

  static void yarn(Canvas c, Offset o, double r, double rot) {
    _begin(c, o, rot, false);
    _p.color = const Color(0xFF3A6FD8);
    c.drawCircle(Offset.zero, r, _p);
    _s
      ..color = const Color(0xFF8FB2FF)
      ..strokeWidth = r * 0.06;
    for (var i = 0; i < 6; i++) {
      c.save();
      c.rotate(i * pi / 6);
      c.drawArc(Rect.fromCenter(center: Offset.zero, width: r * 1.7, height: r * 0.9), 0, pi * 2, false, _s);
      c.restore();
    }
    c.restore();
  }

  static void treat(Canvas c, Offset o, double size, double rot) {
    _begin(c, o, rot, false);
    _p.color = const Color(0xFFC98A3E);
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: size * 0.7, height: size * 0.38), _p);
    c.drawPath(
        Path()
          ..moveTo(-size * 0.3, 0)
          ..lineTo(-size * 0.5, -size * 0.18)
          ..lineTo(-size * 0.5, size * 0.18)
          ..close(),
        _p);
    _p.color = Colors.black;
    c.drawCircle(Offset(size * 0.2, -size * 0.04), size * 0.04, _p);
    c.restore();
  }
}
