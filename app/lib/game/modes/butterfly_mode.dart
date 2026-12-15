// ignore_for_file: library_private_types_in_public_api
import 'dart:math';

import 'package:flutter/material.dart';

import '../fallback.dart';
import '../world.dart';

enum _FS { flutter, landed, startled, away, wait }

class _Fly extends Body {
  _FS state = _FS.flutter;
  double timer = 0;
  Offset way = Offset.zero;
  double alt = 1;
  double flap = 0; // 翅膀相位
  double flapRate = 9;
  double seed;
  _Fly(super.pos, super.heading, this.seed);
}

class ButterflyMode extends GameMode {
  ButterflyMode(super.w);

  final List<_Fly> flies = [];

  @override
  String get id => 'butterfly';
  @override
  String get bgKey => 'bg/bg_grass.png';
  @override
  Color get bgFallback => const Color(0xFF7DB356);
  @override
  Iterable<Body> get bodies => flies;

  double get size => 5.5 * cm * w.scale;
  double get speed => 9 * cm * w.speedMul;

  @override
  void start() {
    final n = w.count.clamp(1, 5);
    for (var i = 0; i < n; i++) {
      final f = _Fly(w.randomPoint(margin: size), w.rand(-pi, pi), w.rand(0, 100));
      _flutter(f);
      flies.add(f);
    }
  }

  void _flutter(_Fly f) {
    f.state = _FS.flutter;
    f.way = w.randomPoint(margin: w.margin(size));
    f.timer = w.rand(3, 7);
  }

  void _land(_Fly f) {
    f.state = _FS.landed;
    f.timer = w.rand(2.0, 5.5);
  }

  void _startle(_Fly f, Offset from) {
    f.state = _FS.startled;
    f.timer = 0.9;
    final away = atan2(f.pos.dy - from.dy, f.pos.dx - from.dx) + w.rand(-0.5, 0.5);
    f.way = f.pos + fromAngle(away, size * 4);
    f.way = w.clampIn(f.way, w.margin(size));
    w.sound.play('rustle', gain: 0.4, minGapMs: 250);
  }

  @override
  void update(double dt) {
    var anyFlying = false;
    for (final f in flies) {
      f.timer -= dt;
      switch (f.state) {
        case _FS.flutter:
        case _FS.startled:
        case _FS.away:
          anyFlying = true;
          final k = f.state == _FS.startled ? 2.4 : (f.state == _FS.away ? 1.6 : 1.0);
          final d = f.way - f.pos;
          var desired = atan2(d.dy, d.dx) + sin(w.time * 3 + f.seed) * 0.9;
          f.heading = turnToward(f.heading, desired, 4 * dt);
          // 正弦上下起伏的飘飞
          final bob = sin(w.time * 6 + f.seed) * size * 0.4;
          f.pos += fromAngle(f.heading, speed * k * dt) + Offset(0, bob * dt);
          f.alt = lerpD(f.alt, f.state == _FS.startled ? 1.4 : 1.0, fr(0.08, dt));
          f.flapRate = f.state == _FS.startled ? 16 : 10;
          f.flap += dt * f.flapRate;
          if (f.state == _FS.away) {
            if (w.isOffscreen(f.pos, pad: size)) {
              f.state = _FS.wait;
              f.timer = w.resting ? 1e9 : w.rand(1.5, 3.5);
            }
          } else if (d.distance < size * 0.6 || f.timer <= 0) {
            if (f.state == _FS.startled) {
              _flutter(f);
            } else if (w.chance(0.55)) {
              _land(f);
            } else {
              _flutter(f);
            }
          }
        case _FS.landed:
          f.alt = lerpD(f.alt, 0, fr(0.1, dt));
          // 停落：慢慢开合
          f.flapRate = 0.8;
          f.flap += dt * f.flapRate;
          if (f.timer <= 0) _flutter(f);
        case _FS.wait:
          if (f.timer <= 0 && !w.resting) {
            final (p, a) = w.offscreenPoint(pad: size);
            f.pos = p;
            f.heading = a;
            _flutter(f);
          }
      }
    }
    w.sound.setLoop('flutter_loop', anyFlying, gain: 0.18);
  }

  /// 翅膀张开度 0–1
  double _open(_Fly f) => f.state == _FS.landed ? 0.55 + 0.45 * (sin(f.flap * tau) * 0.5 + 0.5) : (sin(f.flap * tau) * 0.5 + 0.5);

  @override
  void paint(Canvas c) {
    paintBackground(c);
    w.fx.paintUnder(c, w.images);
    final frames = w.images.frames('butterfly/butterfly', 4);
    for (final f in flies) {
      if (f.state == _FS.wait) continue;
      final sc = 1 + f.alt * 0.25;
      final sz = size * sc;
      final rot = f.heading + pi / 2;
      final open = _open(f);
      drawShadow(c, f.pos + Offset(6 + f.alt * size * 0.6, 8 + f.alt * size * 0.9), size * (0.3 + 0.5 * open),
          size * 0.4, rot: rot, opacity: 1 - f.alt * 0.4);
      if (frames.isNotEmpty) {
        // 素材帧序：0 全开、1 半开、2 闭合、3 半开
        final idx = (open > 0.66 ? 0 : (open > 0.3 ? 1 : 2)).clamp(0, frames.length - 1);
        drawSprite(c, frames[idx], f.pos, sz, rot: rot);
      } else {
        Fallback.butterfly(c, f.pos, sz, rot, open);
      }
    }
    w.fx.paintOver(c, w.images);
  }

  @override
  bool paw(Offset p, double r, {bool swipe = false}) {
    var hitAny = false;
    for (final f in flies) {
      if (f.state == _FS.wait || f.state == _FS.away) continue;
      final d = (f.pos - p).distance;
      if (d < size * 0.42 + r * 0.5) {
        hitAny = true;
        w.hit(f.pos);
        if (f.state == _FS.landed || f.alt < 0.5) {
          w.caught(f.pos, color: const Color(0xFFFFE27A));
          f.state = _FS.away;
          final (pt, _) = w.offscreenPoint(pad: size * 2);
          f.way = pt;
        } else {
          w.fx.sparkle(f.pos, n: 6, color: const Color(0xFFFFF2B0), speed: 120);
          _startle(f, p);
        }
      } else if (d < size * 1.6) {
        if (f.state == _FS.landed || f.state == _FS.flutter) _startle(f, p);
      }
    }
    return hitAny;
  }

  @override
  void resized(Size oldSize, Size newSize) {
    if (!GameMode.validResize(oldSize, newSize)) return;
    super.resized(oldSize, newSize);
    for (final f in flies) {
      if (f.state == _FS.away) {
        // 离场目标按新尺寸重选，保证在离场判定线外
        final (pt, _) = w.offscreenPoint(pad: size * 2);
        f.way = pt;
      } else {
        f.way = GameMode.scalePoint(f.way, oldSize, newSize);
      }
    }
  }

  @override
  void beginRest() {
    for (final f in flies) {
      if (f.state == _FS.wait) {
        f.timer = 1e9;
        continue;
      }
      f.state = _FS.away;
      final (pt, _) = w.offscreenPoint(pad: size * 2);
      f.way = pt;
    }
  }

  @override
  void dispose() => w.sound.setLoop('flutter_loop', false);
}
