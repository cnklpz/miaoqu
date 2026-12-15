// ignore_for_file: library_private_types_in_public_api
import 'dart:math';

import 'package:flutter/material.dart';

import '../fallback.dart';
import '../world.dart';

enum _BS { crawl, pause, fly, stunned, away, wait }

class _Bug extends Body {
  final bool beetle;
  _BS state = _BS.crawl;
  double timer = 0;
  double speed = 0;
  double anim = 0;
  double seed;
  Offset flyTo = Offset.zero;
  double alt = 0; // 0 地面 1 最高
  int hitCount = 0;
  double flyTime = 0; // 本次飞行已用时，兜底防止绕圈
  _Bug(super.pos, super.heading, this.beetle, this.seed);
}

class BugMode extends GameMode {
  BugMode(super.w);

  final List<_Bug> bugs = [];

  @override
  String get id => 'bug';
  @override
  String get bgKey => 'bg/bg_grass.png';
  @override
  Color get bgFallback => const Color(0xFF7DB356);
  @override
  Iterable<Body> get bodies => bugs;

  double get size => 2.4 * cm * w.scale;
  double get crawlSpeed => 3.8 * cm * w.speedMul;
  double get flySpeed => 26 * cm * w.speedMul.clamp(0.7, 1.5);

  @override
  void start() {
    final n = w.count;
    for (var i = 0; i < n; i++) {
      final b = _Bug(w.randomPoint(margin: size * 2), w.rand(-pi, pi), i.isOdd, w.rand(0, 100));
      _crawl(b);
      bugs.add(b);
    }
  }

  void _crawl(_Bug b) {
    b.state = _BS.crawl;
    b.timer = w.rand(1.5, 5);
    b.speed = crawlSpeed * w.rand(0.7, 1.3);
  }

  void _fly(_Bug b, {Offset? to}) {
    b.state = _BS.fly;
    b.flyTo = to ?? w.randomPoint(margin: w.margin(size * 2));
    b.heading = atan2(b.flyTo.dy - b.pos.dy, b.flyTo.dx - b.pos.dx);
    b.flyTime = 0;
  }

  void _flyAway(_Bug b) {
    final (p, _) = w.offscreenPoint(pad: size * 3);
    b.state = _BS.away;
    b.flyTo = p;
    b.heading = atan2(p.dy - b.pos.dy, p.dx - b.pos.dx); // 直接朝目标起飞
    b.flyTime = 0;
  }

  @override
  void resized(Size oldSize, Size newSize) {
    if (!GameMode.validResize(oldSize, newSize)) return;
    super.resized(oldSize, newSize);
    for (final b in bugs) {
      b.flyTo = GameMode.scalePoint(b.flyTo, oldSize, newSize);
    }
  }

  @override
  void update(double dt) {
    var anyFlying = false;
    for (final b in bugs) {
      b.timer -= dt;
      switch (b.state) {
        case _BS.crawl:
          final desired = b.heading + smoothNoise(w.time * 0.8, b.seed) * 2.5 * dt;
          b.heading = desired;
          // 边界转向
          final m = w.margin(size * 1.2);
          if (b.pos.dx < m || b.pos.dy < m || b.pos.dx > w.size.width - m || b.pos.dy > w.size.height - m) {
            b.heading = turnToward(
                b.heading, atan2(w.size.height / 2 - b.pos.dy, w.size.width / 2 - b.pos.dx), 3 * dt);
          }
          b.pos += fromAngle(b.heading, b.speed * dt);
          b.anim += dt * 6 * (b.speed / crawlSpeed);
          if (b.timer <= 0) {
            if (w.chance(0.25)) {
              _fly(b);
            } else {
              b.state = _BS.pause;
              b.timer = w.rand(0.5, 2.2);
            }
          }
        case _BS.pause:
          b.heading += sin(w.time * 5 + b.seed) * dt * 0.8;
          if (b.timer <= 0) {
            _crawl(b);
            b.heading += w.rand(-1.2, 1.2);
          }
        case _BS.stunned:
          b.heading += dt * 14;
          if (b.timer <= 0) _fly(b);
        case _BS.fly:
        case _BS.away:
          anyFlying = true;
          b.flyTime += dt;
          final d = b.flyTo - b.pos;
          final dist = d.distance;
          b.alt = lerpD(b.alt, b.state == _BS.away ? 1.0 : (dist > size * 2 ? 1.0 : 0.0), fr(0.12, dt));
          // 离目标越近转得越快；快到时直接对准，保证不会绕着目标打转
          final turn = dist < flySpeed * 0.35 ? 30.0 : 8.0;
          b.heading = turnToward(b.heading, atan2(d.dy, d.dx), turn * dt);
          final step = min(flySpeed * dt, dist);
          b.pos += fromAngle(b.heading, step) + Offset(0, sin(w.time * 25) * 0.6);
          b.anim += dt * 30;
          final arrived = dist < max(size * 0.5, flySpeed * dt * 1.5) ||
              (b.state == _BS.away && w.isOffscreen(b.pos, pad: size * 1.5)) ||
              b.flyTime > 4;
          if (arrived) {
            if (b.state == _BS.away) {
              b.state = _BS.wait;
              b.timer = w.resting ? 1e9 : w.rand(1.0, 3.0);
            } else {
              b.alt = 0;
              _crawl(b);
            }
          }
        case _BS.wait:
          if (b.timer <= 0 && !w.resting) {
            final (p, a) = w.offscreenPoint(pad: size * 2);
            b.pos = p;
            b.heading = a;
            b.hitCount = 0;
            b.alt = 1;
            _fly(b);
          }
      }
      if (b.state != _BS.fly && b.state != _BS.away) b.alt = lerpD(b.alt, 0, fr(0.2, dt));
    }
    w.sound.setLoop('buzz_loop', anyFlying, gain: 0.35);
  }

  @override
  void paint(Canvas c) {
    paintBackground(c);
    w.fx.paintUnder(c, w.images);
    final lady = w.images.frames('bug/ladybug', 2);
    final beetle = w.images.frames('bug/beetle', 2);
    final ladyFly = w.images['bug/ladybug_fly.png'];
    for (final b in bugs) {
      if (b.state == _BS.wait) continue;
      final flying = b.state == _BS.fly || b.state == _BS.away;
      final sc = 1 + b.alt * 0.35;
      final sz = size * sc;
      drawShadow(c, b.pos + Offset(4 + b.alt * size * 0.9, 5 + b.alt * size * 1.2), size * 0.6, size * 0.7,
          rot: b.heading + pi / 2, opacity: 1 - b.alt * 0.5);
      final frames = b.beetle ? beetle : lady;
      final rot = b.heading + pi / 2;
      if (frames.isNotEmpty) {
        var img = frames[frameAt(b.anim, 1, frames.length)];
        if (flying && !b.beetle && ladyFly != null) img = ladyFly;
        drawSprite(c, img, b.pos, sz * 1.4, rot: rot);
        if (flying && (b.beetle || ladyFly == null)) _wingBlur(c, b.pos, sz, rot);
      } else {
        Fallback.bug(c, b.pos, sz, rot, b.anim % 1, beetle: b.beetle, flying: flying);
      }
    }
    w.fx.paintOver(c, w.images);
  }

  void _wingBlur(Canvas c, Offset p, double sz, double rot) {
    c.save();
    c.translate(p.dx, p.dy);
    c.rotate(rot);
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.35 + 0.15 * sin(w.time * 60));
    for (final s in [-1.0, 1.0]) {
      c.drawOval(Rect.fromCenter(center: Offset(s * sz * 0.35, -sz * 0.05), width: sz * 0.45, height: sz * 0.75), paint);
    }
    c.restore();
  }

  @override
  bool paw(Offset p, double r, {bool swipe = false}) {
    var hitAny = false;
    for (final b in bugs) {
      if (b.state == _BS.wait || b.state == _BS.away || b.state == _BS.stunned) continue;
      final d = (b.pos - p).distance;
      final grounded = b.alt < 0.4;
      if (d < size * 0.5 + r * 0.5 && grounded) {
        hitAny = true;
        b.hitCount++;
        w.hit(b.pos);
        w.fx.dust(b.pos, color: const Color(0x88E8F5C8));
        if (b.hitCount >= 2) {
          w.caught(b.pos, color: b.beetle ? const Color(0xFF9FD3FF) : const Color(0xFFFFE08A));
          w.sound.play('rustle', gain: 0.8);
          _flyAway(b);
        } else {
          b.state = _BS.stunned;
          b.timer = 0.35;
          w.sound.play('rustle', gain: 0.6);
        }
      } else if (d < size * 2.5 && (b.state == _BS.crawl || b.state == _BS.pause)) {
        if (w.chance(0.6)) {
          _fly(b);
        } else {
          b.heading = atan2(b.pos.dy - p.dy, b.pos.dx - p.dx);
          _crawl(b);
          b.speed *= 2.2;
          b.timer = 0.8;
        }
      }
    }
    return hitAny;
  }

  @override
  void beginRest() {
    for (final b in bugs) {
      if (b.state == _BS.wait) {
        b.timer = 1e9;
      } else {
        _flyAway(b);
      }
    }
  }

  @override
  void dispose() => w.sound.setLoop('buzz_loop', false);
}
