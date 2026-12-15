// ignore_for_file: library_private_types_in_public_api
import 'dart:math';

import 'package:flutter/material.dart';

import '../fallback.dart';
import '../world.dart';

class _Ball extends Body {
  double spin = 0;
  double idle = 0;
  double lastHit = -10;
  final List<double> combo = [];
  final List<Offset> trail = [];
  final Color yarn;
  _Ball(super.pos, this.yarn);
}

class YarnMode extends GameMode {
  YarnMode(super.w);

  final List<_Ball> balls = [];

  @override
  String get id => 'yarn';
  @override
  String get bgKey => 'bg/bg_wood.png';
  @override
  Color get bgFallback => const Color(0xFFD8B98F);
  @override
  Iterable<Body> get bodies => balls;

  // 上限：球直径接近屏宽时左右墙会同时生效、每帧来回瞬移
  double get radius => min(3.0 * cm * w.scale, min(w.size.width, w.size.height) * 0.28);
  double get kick => 70 * cm * w.speedMul.clamp(0.6, 1.6);
  double get maxTrail => 45 * cm;

  static const _yarnColors = [Color(0xFF3A6FD8), Color(0xFF3466C8), Color(0xFF4A7EE0)];

  @override
  void start() {
    final n = ((w.count + 1) ~/ 2).clamp(1, 3);
    for (var i = 0; i < n; i++) {
      final b = _Ball(w.randomPoint(margin: radius * 2), _yarnColors[i % _yarnColors.length]);
      b.vel = fromAngle(w.rand(-pi, pi), kick * 0.3);
      balls.add(b);
    }
  }

  @override
  void resized(Size oldSize, Size newSize) {
    super.resized(oldSize, newSize);
    for (final b in balls) {
      b.trail.clear();
    }
  }

  @override
  void update(double dt) {
    final s = w.size;
    final friction = pow(w.resting ? 0.08 : 0.42, dt).toDouble();
    for (final b in balls) {
      b.vel = b.vel * friction;
      b.pos += b.vel * dt;
      final speed = b.vel.distance;
      b.spin += speed * dt / radius;
      // 墙壁反弹
      var bounced = 0.0;
      if (b.pos.dx < radius) {
        b.pos = Offset(radius, b.pos.dy);
        bounced = b.vel.dx.abs();
        b.vel = Offset(-b.vel.dx * 0.72, b.vel.dy);
      } else if (b.pos.dx > s.width - radius) {
        b.pos = Offset(s.width - radius, b.pos.dy);
        bounced = b.vel.dx.abs();
        b.vel = Offset(-b.vel.dx * 0.72, b.vel.dy);
      }
      if (b.pos.dy < radius) {
        b.pos = Offset(b.pos.dx, radius);
        bounced = max(bounced, b.vel.dy.abs());
        b.vel = Offset(b.vel.dx, -b.vel.dy * 0.72);
      } else if (b.pos.dy > s.height - radius) {
        b.pos = Offset(b.pos.dx, s.height - radius);
        bounced = max(bounced, b.vel.dy.abs());
        b.vel = Offset(b.vel.dx, -b.vel.dy * 0.72);
      }
      if (bounced > 6 * cm) {
        w.sound.play('bounce', gain: (bounced / kick).clamp(0.15, 1.0), minGapMs: 70);
      }
      // 毛线拖尾
      if (b.trail.isEmpty || (b.trail.last - b.pos).distance > 6) {
        b.trail.add(b.pos);
        var total = 0.0;
        for (var i = b.trail.length - 1; i > 0; i--) {
          total += (b.trail[i] - b.trail[i - 1]).distance;
          if (total > maxTrail) {
            b.trail.removeRange(0, i);
            break;
          }
        }
      }
      // 静止太久：像被风吹一样自己滚一下
      if (speed < 1.5 * cm) {
        b.idle += dt;
        if (b.idle > w.rand(2.5, 5) && !w.resting) {
          b.vel += fromAngle(w.rand(-pi, pi), kick * w.rand(0.2, 0.45));
          b.idle = 0;
        }
      } else {
        b.idle = 0;
      }
    }
    // 球与球碰撞
    for (var i = 0; i < balls.length; i++) {
      for (var j = i + 1; j < balls.length; j++) {
        final a = balls[i], b = balls[j];
        final d = b.pos - a.pos;
        final dist = d.distance;
        if (dist < radius * 2 && dist > 0.01) {
          final nrm = d / dist;
          final overlap = radius * 2 - dist;
          a.pos -= nrm * overlap / 2;
          b.pos += nrm * overlap / 2;
          final rel = (b.vel - a.vel).dx * nrm.dx + (b.vel - a.vel).dy * nrm.dy;
          if (rel < 0) {
            final imp = nrm * (-rel * 0.9);
            a.vel -= imp;
            b.vel += imp;
            if (rel.abs() > 8 * cm) w.sound.play('bounce', gain: 0.5, minGapMs: 80);
          }
        }
      }
    }
  }

  @override
  void paint(Canvas c) {
    paintBackground(c);
    w.fx.paintUnder(c, w.images);
    for (final b in balls) {
      if (w.settings.trails && b.trail.length > 2) {
        final path = Path()..moveTo(b.trail.first.dx, b.trail.first.dy);
        for (var i = 1; i < b.trail.length - 1; i++) {
          final mid = (b.trail[i] + b.trail[i + 1]) / 2;
          path.quadraticBezierTo(b.trail[i].dx, b.trail[i].dy, mid.dx, mid.dy);
        }
        path.lineTo(b.pos.dx, b.pos.dy);
        c.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3
              ..strokeCap = StrokeCap.round
              ..color = b.yarn.withValues(alpha: 0.9));
      }
    }
    final img = w.images['toys/yarn_ball.png'];
    for (final b in balls) {
      drawShadow(c, b.pos + Offset(radius * 0.15, radius * 0.25), radius * 1.9, radius * 1.6);
      if (img != null) {
        // 多个球时用灰度差异区分（素材本身为蓝色）
        drawSprite(c, img, b.pos, radius * 2.15, rot: b.spin,
            tint: b.yarn == _yarnColors[0] ? null : const Color(0xFFE6E6E6));
      } else {
        Fallback.yarn(c, b.pos, radius, b.spin);
      }
    }
    w.fx.paintOver(c, w.images);
  }

  @override
  bool paw(Offset p, double r, {bool swipe = false}) {
    var hitAny = false;
    for (final b in balls) {
      final d = b.pos - p;
      if (d.distance < radius + r * 0.5) {
        if (w.time - b.lastHit < 0.15) continue;
        b.lastHit = w.time;
        hitAny = true;
        final dir = d.distance < 1 ? fromAngle(w.rand(-pi, pi)) : d / d.distance;
        b.vel = b.vel * 0.3 + dir * kick * w.rand(0.8, 1.2);
        w.hit(b.pos);
        w.sound.play('bounce', gain: 0.8, minGapMs: 60);
        b.combo.add(w.time);
        b.combo.removeWhere((t) => w.time - t > 2.5);
        if (b.combo.length >= 3) {
          b.combo.clear();
          w.caught(b.pos, color: const Color(0xFFCFE0FF));
        }
      }
    }
    return hitAny;
  }
}
