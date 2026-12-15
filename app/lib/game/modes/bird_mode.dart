// ignore_for_file: library_private_types_in_public_api
import 'dart:math';

import 'package:flutter/material.dart';

import '../fallback.dart';
import '../world.dart';

enum _BrS { flyIn, stand, peck, hop, flyAway, wait }

class _Bird extends Body {
  _BrS state = _BrS.wait;
  double timer = 0;
  Offset to = Offset.zero;
  Offset hopFrom = Offset.zero;
  double hopT = 0;
  bool faceLeft = false;
  double alt = 1;
  double anim = 0;
  _Bird(super.pos);
}

class BirdMode extends GameMode {
  BirdMode(super.w);

  final List<_Bird> birds = [];

  @override
  String get id => 'bird';
  @override
  String get bgKey => 'bg/bg_grass.png';
  @override
  Color get bgFallback => const Color(0xFF7DB356);
  @override
  Iterable<Body> get bodies => birds;

  double get size => 7.5 * cm * w.scale;
  double get flySpeed => 30 * cm * w.speedMul.clamp(0.7, 1.5);

  @override
  void start() {
    final n = w.count.clamp(1, 5);
    for (var i = 0; i < n; i++) {
      final b = _Bird(Offset.zero)..timer = 0.4 + i * 1.3;
      birds.add(b);
    }
  }

  void _flyIn(_Bird b) {
    final (p, _) = w.offscreenPoint(pad: size);
    b.pos = p;
    b.to = w.randomPoint(margin: w.margin(size * 1.2));
    b.state = _BrS.flyIn;
    b.alt = 1;
    b.faceLeft = b.to.dx < b.pos.dx;
    w.sound.play('chirp', gain: 0.6, minGapMs: 400);
  }

  void _flyAway(_Bird b, {Offset? from}) {
    final away = from == null ? w.rand(-pi, pi) : atan2(b.pos.dy - from.dy, b.pos.dx - from.dx);
    // 飞行距离 = 屏幕对角线 + 2 倍体长：无论从哪里往哪飞，终点都一定在离场判定线外
    final s = w.size;
    b.to = b.pos + fromAngle(away, sqrt(s.width * s.width + s.height * s.height) + size * 2);
    b.state = _BrS.flyAway;
    b.faceLeft = b.to.dx < b.pos.dx;
    w.sound.play('rustle', gain: 0.7, minGapMs: 150);
    if (from != null) w.sound.play('chirp', gain: 0.8, minGapMs: 250);
  }

  @override
  void resized(Size oldSize, Size newSize) {
    if (!GameMode.validResize(oldSize, newSize)) return;
    super.resized(oldSize, newSize);
    for (final b in birds) {
      b.to = GameMode.scalePoint(b.to, oldSize, newSize);
      b.hopFrom = GameMode.scalePoint(b.hopFrom, oldSize, newSize);
    }
  }

  void _idle(_Bird b) {
    final r = w.rng.nextDouble();
    if (r < 0.35) {
      b.state = _BrS.peck;
      b.timer = w.rand(0.6, 1.8);
    } else if (r < 0.75) {
      b.state = _BrS.hop;
      b.hopFrom = b.pos;
      final dir = w.chance(0.5) ? -1.0 : 1.0;
      b.faceLeft = dir < 0;
      var t = b.pos + Offset(dir * w.rand(0.6, 1.4) * size * 0.5, w.rand(-0.3, 0.3) * size);
      t = w.clampIn(t, w.margin(size));
      b.to = t;
      b.hopT = 0;
    } else {
      b.state = _BrS.stand;
      b.timer = w.rand(0.5, 1.5);
      if (w.chance(0.4)) w.sound.play('chirp', gain: 0.55, minGapMs: 700);
    }
  }

  @override
  void update(double dt) {
    var anyFlying = false;
    for (final b in birds) {
      b.timer -= dt;
      switch (b.state) {
        case _BrS.wait:
          if (b.timer <= 0 && !w.resting) _flyIn(b);
        case _BrS.flyIn:
        case _BrS.flyAway:
          anyFlying = true;
          final d = b.to - b.pos;
          final dist = d.distance;
          b.pos += d / max(dist, 0.001) * min(dist, flySpeed * dt);
          b.anim += dt * 12;
          if (b.state == _BrS.flyIn) {
            b.alt = (dist / (size * 3)).clamp(0.0, 1.0);
            if (dist < 2) {
              b.alt = 0;
              _idle(b);
            }
          } else {
            b.alt = lerpD(b.alt, 1, fr(0.1, dt));
            if (w.isOffscreen(b.pos, pad: size) || dist < 4) {
              b.state = _BrS.wait;
              b.timer = w.resting ? 1e9 : w.rand(1.5, 4.0);
            }
          }
        case _BrS.hop:
          b.hopT += dt / 0.28;
          final e = b.hopT.clamp(0.0, 1.0);
          b.pos = Offset.lerp(b.hopFrom, b.to, e)!;
          b.alt = sin(e * pi) * 0.25;
          if (b.hopT >= 1) {
            b.alt = 0;
            if (w.chance(0.5)) {
              _idle(b);
            } else {
              b.state = _BrS.stand;
              b.timer = w.rand(0.2, 0.7);
            }
          }
        case _BrS.peck:
          b.anim += dt * 5;
          if (b.timer <= 0) _idle(b);
        case _BrS.stand:
          if (b.timer <= 0) {
            if (w.chance(0.06)) {
              _flyAway(b);
            } else {
              _idle(b);
            }
          }
      }
    }
    w.sound.setLoop('flutter_loop', anyFlying, gain: 0.3);
  }

  @override
  void paint(Canvas c) {
    paintBackground(c);
    w.fx.paintUnder(c, w.images);
    final fly = w.images.frames('bird/bird_fly', 4);
    final stand = w.images['bird/bird_stand.png'];
    final peck = w.images['bird/bird_peck.png'];
    final sorted = birds.where((b) => b.state != _BrS.wait).toList()..sort((a, b) => a.pos.dy.compareTo(b.pos.dy));
    for (final b in sorted) {
      final flying = b.state == _BrS.flyIn || b.state == _BrS.flyAway;
      final lift = b.alt * size * 0.9;
      drawShadow(c, b.pos + Offset(0, size * 0.28), size * 0.5 * (1 - b.alt * 0.4), size * 0.14,
          opacity: 1 - b.alt * 0.6);
      final drawPos = b.pos - Offset(0, lift);
      final pecking = b.state == _BrS.peck && (b.anim % 1) < 0.5;
      if (fly.isNotEmpty) {
        final img = flying || b.state == _BrS.hop && b.alt > 0.15
            ? fly[frameAt(b.anim, 1, fly.length)]
            : (pecking ? (peck ?? stand ?? fly.first) : (stand ?? fly.first));
        drawSprite(c, img, drawPos, size, flipX: b.faceLeft);
      } else {
        Fallback.bird(c, drawPos, size, b.faceLeft, flying ? 0 : (pecking ? 2 : 1), b.anim % 1);
      }
    }
    w.fx.paintOver(c, w.images);
  }

  @override
  bool paw(Offset p, double r, {bool swipe = false}) {
    var hitAny = false;
    for (final b in birds) {
      if (b.state == _BrS.wait || b.state == _BrS.flyAway) continue;
      final center = b.pos - Offset(0, b.alt * size * 0.9);
      final d = (center - p).distance;
      if (d < size * 0.35 + r * 0.5) {
        hitAny = true;
        w.hit(center);
        if (b.alt < 0.3) {
          w.caught(center, color: const Color(0xFFF3DDB8));
          w.fx.dust(center, n: 12, color: const Color(0xCC9C7350));
        }
        _flyAway(b, from: p);
      } else if (d < size * 1.3 && b.alt < 0.3) {
        // 太近了：先跳开，再近就飞走
        if (b.state == _BrS.hop || w.chance(0.5)) {
          _flyAway(b, from: p);
        } else {
          b.state = _BrS.hop;
          b.hopFrom = b.pos;
          final away = (b.pos - p);
          var t = b.pos + away / max(away.distance, 1) * size * 0.8;
          t = w.clampIn(t, w.margin(size));
          b.to = t;
          b.faceLeft = t.dx < b.pos.dx;
          b.hopT = 0;
        }
      }
    }
    return hitAny;
  }

  @override
  void beginRest() {
    for (final b in birds) {
      if (b.state == _BrS.wait) {
        b.timer = 1e9;
      } else {
        _flyAway(b);
      }
    }
  }

  @override
  void dispose() => w.sound.setLoop('flutter_loop', false);
}
