// ignore_for_file: library_private_types_in_public_api
import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/settings.dart';
import '../fallback.dart';
import '../world.dart';

enum _LS { dash, hover, circle, zigzag, landing, gone }

class LaserMode extends GameMode {
  LaserMode(super.w);

  final Body dot = Body(Offset.zero);
  _LS state = _LS.hover;
  double timer = 1;
  Offset from = Offset.zero, to = Offset.zero;
  double dashT = 0, dashDur = 1;
  Offset orbitC = Offset.zero;
  double orbitR = 0, orbitA = 0, orbitDir = 1;
  int zigLeft = 0;
  final List<(Offset, double)> trail = [];
  double opacity = 1;

  // 回合与零食
  double roundTime = 0;
  int roundHits = 0;
  Body? treat;
  double treatAge = 0;
  double treatTimeout = 0;
  Offset? _remote;

  @override
  String get id => 'laser';
  @override
  String get bgKey => 'bg/bg_carpet.png';
  @override
  Color get bgFallback => const Color(0xFF3A3340);
  @override
  Iterable<Body> get bodies => [dot, ?treat];

  Color get color => Color(w.settings.laserColor.argb);
  double get dotR => 0.45 * cm * w.scale;
  double get speed => 38 * cm * w.speedMul;
  double get roundLen => 40;

  @override
  void start() {
    dot.pos = w.randomPoint();
    _hover();
  }

  void _dash(Offset target, {double k = 1}) {
    state = _LS.dash;
    from = dot.pos;
    to = target;
    dashT = 0;
    final dist = (to - from).distance;
    dashDur = (dist / (speed * k)).clamp(0.12, 1.6);
  }

  void _hover() {
    state = _LS.hover;
    timer = w.rand(0.25, 1.6) / w.speedMul.clamp(0.7, 1.5);
  }

  void _next() {
    if (w.resting) {
      state = _LS.gone;
      return;
    }
    if (roundTime > roundLen || roundHits >= 8) {
      _land();
      return;
    }
    final r = w.rng.nextDouble();
    if (r < 0.45) {
      _dash(w.randomPoint(margin: 60));
    } else if (r < 0.65) {
      _hover();
    } else if (r < 0.82) {
      state = _LS.circle;
      orbitC = dot.pos;
      orbitR = w.rand(1.5, 4) * cm;
      orbitA = 0;
      orbitDir = w.chance(0.5) ? 1 : -1;
      orbitC = dot.pos - fromAngle(orbitA, orbitR);
      timer = w.rand(0.8, 2.0);
    } else {
      state = _LS.zigzag;
      zigLeft = 3 + w.rng.nextInt(4);
      _zigStep();
    }
  }

  void _zigStep() {
    final a = w.rand(-pi, pi);
    var t = dot.pos + fromAngle(a, w.rand(2, 6) * cm);
    t = w.clampIn(t, 40);
    from = dot.pos;
    to = t;
    dashT = 0;
    dashDur = ((to - from).distance / (speed * 1.3)).clamp(0.08, 0.5);
  }

  void _land() {
    state = _LS.landing;
    from = dot.pos;
    to = w.randomPoint(margin: 120);
    dashT = 0;
    dashDur = ((to - from).distance / (speed * 0.6)).clamp(0.4, 1.8);
  }

  @override
  void update(double dt) {
    roundTime += dt;
    // 拖尾
    trail.add((dot.pos, w.time));
    trail.removeWhere((e) => w.time - e.$2 > 0.22);

    if (treat != null) {
      treatAge += dt;
      treatTimeout -= dt;
      if (treatTimeout <= 0) {
        treat = null;
        _startRound();
      }
    }

    if (_remote != null && state != _LS.landing && state != _LS.gone && treat == null) {
      // 遥控：带延迟和抖动跟随手指
      final jitter = Offset(smoothNoise(w.time * 8, 1), smoothNoise(w.time * 8, 7)) * (0.25 * cm);
      dot.pos = Offset.lerp(dot.pos, _remote! + jitter, (dt * 9).clamp(0.0, 1.0))!;
      opacity = lerpD(opacity, 1, fr(0.2, dt));
      return;
    }

    switch (state) {
      case _LS.dash:
        dashT += dt / dashDur;
        final e = Curves.easeInOutCubic.transform(dashT.clamp(0.0, 1.0));
        dot.pos = Offset.lerp(from, to, e)!;
        if (dashT >= 1) _next();
      case _LS.hover:
        timer -= dt;
        dot.pos += Offset(smoothNoise(w.time * 14, 3), smoothNoise(w.time * 14, 11)) * (dt * 60);
        if (timer <= 0) _next();
      case _LS.circle:
        timer -= dt;
        orbitA += orbitDir * dt * 6 * w.speedMul;
        dot.pos = orbitC + fromAngle(orbitA, orbitR);
        if (timer <= 0) _next();
      case _LS.zigzag:
        dashT += dt / dashDur;
        dot.pos = Offset.lerp(from, to, Curves.easeOut.transform(dashT.clamp(0.0, 1.0)))!;
        if (dashT >= 1) {
          zigLeft--;
          zigLeft <= 0 ? _hover() : _zigStep();
        }
      case _LS.landing:
        dashT += dt / dashDur;
        dot.pos = Offset.lerp(from, to, Curves.easeOutCubic.transform(dashT.clamp(0.0, 1.0)))!;
        if (dashT >= 1) {
          opacity -= dt * 1.5;
          if (opacity <= 0 && treat == null) {
            treat = Body(dot.pos, w.rand(-0.5, 0.5));
            treatAge = 0;
            treatTimeout = 14;
            w.fx.sparkle(dot.pos, n: 10, color: color, speed: 160);
            w.sound.play('bell', gain: 0.5);
            state = _LS.gone;
          }
        }
      case _LS.gone:
        if (!w.resting) opacity = 0;
    }
    if (state != _LS.landing && state != _LS.gone) opacity = lerpD(opacity, 1, fr(0.15, dt));
    if (w.resting) opacity = max(0, opacity - dt * 2);
    dot.pos = w.clampIn(dot.pos, 10);
  }

  void _startRound() {
    roundTime = 0;
    roundHits = 0;
    opacity = 0;
    dot.pos = w.randomPoint();
    if (!w.resting) _hover();
  }

  @override
  void paint(Canvas c) {
    paintBackground(c);
    w.fx.paintUnder(c, w.images);
    final t = treat;
    if (t != null) {
      final pop = Curves.elasticOut.transform((treatAge / 0.6).clamp(0.0, 1.0));
      final sz = 3.2 * cm * w.scale * pop;
      drawShadow(c, t.pos + const Offset(3, 5), sz * 0.7, sz * 0.35);
      final img = w.images['toys/treat.png'];
      if (img != null) {
        drawSprite(c, img, t.pos, sz, rot: t.heading);
      } else {
        Fallback.treat(c, t.pos, sz, t.heading);
      }
    }
    if (opacity > 0.01) {
      final col = color;
      if (w.settings.trails && trail.length > 1) {
        for (var i = 1; i < trail.length; i++) {
          final k = i / trail.length;
          c.drawLine(
              trail[i - 1].$1,
              trail[i].$1,
              Paint()
                ..color = col.withValues(alpha: 0.35 * k * opacity)
                ..strokeWidth = dotR * 1.4 * k
                ..strokeCap = StrokeCap.round);
        }
      }
      final flicker = 0.85 + 0.15 * sin(w.time * 40);
      c.drawCircle(
          dot.pos,
          dotR * 2.6,
          Paint()
            ..color = col.withValues(alpha: 0.28 * opacity * flicker)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
      c.drawCircle(dot.pos, dotR, Paint()..color = col.withValues(alpha: opacity));
      c.drawCircle(dot.pos, dotR * 0.45, Paint()..color = Colors.white.withValues(alpha: 0.85 * opacity));
    }
    w.fx.paintOver(c, w.images);
  }

  @override
  bool paw(Offset p, double r, {bool swipe = false}) {
    final t = treat;
    if (t != null && (t.pos - p).distance < 1.8 * cm * w.scale + r * 0.5) {
      w.hit(t.pos);
      w.caught(t.pos, color: color);
      treat = null;
      _startRound();
      return true;
    }
    if (opacity < 0.5 || state == _LS.landing || state == _LS.gone) return false;
    final d = (dot.pos - p).distance;
    if (d < 1.3 * cm * w.scale + r * 0.5) {
      w.hit(dot.pos);
      roundHits++;
      w.fx.sparkle(dot.pos, n: 8, color: color, speed: 200);
      if (_remote == null) {
        final away = atan2(dot.pos.dy - p.dy, dot.pos.dx - p.dx) + w.rand(-0.8, 0.8);
        var target = dot.pos + fromAngle(away, w.rand(5, 12) * cm);
        target = w.clampIn(target, 40);
        _dash(target, k: 1.6);
      }
      return true;
    }
    if (d < 4 * cm && state == _LS.hover && _remote == null) {
      // 爪子靠近：立刻逃开
      final away = atan2(dot.pos.dy - p.dy, dot.pos.dx - p.dx);
      var target = dot.pos + fromAngle(away, w.rand(4, 8) * cm);
      target = w.clampIn(target, 40);
      _dash(target, k: 1.4);
    }
    return false;
  }

  @override
  void ownerDrag(Offset p) => _remote = p;
  @override
  void ownerRelease() {
    _remote = null;
    if (state != _LS.landing && state != _LS.gone) _hover();
  }

  @override
  void beginRest() {
    _remote = null;
    state = _LS.gone; // 休息时触摸已关闭，不再掉零食（猫抓不到反而挫败）
    treat = null;
  }

  @override
  void resized(Size oldSize, Size newSize) {
    if (!GameMode.validResize(oldSize, newSize)) return;
    super.resized(oldSize, newSize);
    Offset sc(Offset p) => GameMode.scalePoint(p, oldSize, newSize);
    from = sc(from);
    to = sc(to);
    orbitC = sc(orbitC);
    trail.clear();
  }
}
