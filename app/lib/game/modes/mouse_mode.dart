// ignore_for_file: library_private_types_in_public_api
import 'dart:math';

import 'package:flutter/material.dart';

import '../fallback.dart';
import '../world.dart';

enum _MS { peek, run, pause, hiding, startled }

class _Hole {
  Offset edge; // 洞口在屏幕边缘的位置
  double rot; // 让洞的底边贴着屏幕边
  int side; // 0 下 1 上 2 左 3 右
  _Hole(this.edge, this.rot, this.side);

  Offset get inward => switch (side) {
        0 => const Offset(0, -1),
        1 => const Offset(0, 1),
        2 => const Offset(1, 0),
        _ => const Offset(-1, 0),
      };
}

class _Mouse extends Body {
  _MS state = _MS.run;
  double timer = 0;
  Offset target;
  double speed = 0;
  double anim = 0;
  int hitCount = 0;
  _Hole? hole;
  bool goingHome = false;
  double lastHit = -10;
  double wobbleSeed;
  _Mouse(super.pos, super.heading, this.target, this.wobbleSeed);
}

class MouseMode extends GameMode {
  MouseMode(super.w);

  final List<_Mouse> mice = [];
  final List<_Hole> holes = [];

  @override
  String get id => 'mouse';
  @override
  String get bgKey => 'bg/bg_wood.png';
  @override
  Color get bgFallback => const Color(0xFFD8B98F);

  @override
  Iterable<Body> get bodies => mice;

  double get bodyLen => 4.5 * cm * w.scale;
  double get spriteW => bodyLen * 1.7; // 素材含尾巴
  double get holeW => 3.2 * cm * w.scale;
  double get baseSpeed => 13 * cm * w.speedMul;

  @override
  void start() {
    _placeHoles();
    for (var i = 0; i < w.count; i++) {
      final m = _Mouse(Offset.zero, 0, Offset.zero, w.rand(0, 100));
      _enterFromHole(m, delay: i * 0.9 + w.rand(0, 0.6));
      mice.add(m);
    }
  }

  void _placeHoles() {
    holes.clear();
    final s = w.size;
    holes.add(_Hole(Offset(s.width * w.rand(0.2, 0.4), s.height), 0, 0));
    holes.add(_Hole(Offset(s.width * w.rand(0.6, 0.85), 0), pi, 1));
    holes.add(_Hole(Offset(0, s.height * w.rand(0.25, 0.75)), pi / 2, 2));
    holes.add(_Hole(Offset(s.width, s.height * w.rand(0.25, 0.75)), -pi / 2, 3));
  }

  @override
  void resized(Size oldSize, Size newSize) {
    if (!GameMode.validResize(oldSize, newSize)) return;
    super.resized(oldSize, newSize);
    for (final h in holes) {
      h.edge = GameMode.scalePoint(h.edge, oldSize, newSize);
    }
    for (final m in mice) {
      m.target = GameMode.scalePoint(m.target, oldSize, newSize);
    }
  }

  void _enterFromHole(_Mouse m, {double delay = 0}) {
    final h = holes[w.rng.nextInt(holes.length)];
    m.hole = h;
    m.pos = h.edge - h.inward * bodyLen * 0.2;
    m.heading = atan2(h.inward.dy, h.inward.dx);
    m.state = _MS.hiding;
    m.timer = delay;
    m.goingHome = false;
    m.hitCount = 0;
  }

  Offset _wanderTarget() {
    // 老鼠喜欢贴边跑：60% 选靠边的点
    final s = w.size;
    final margin = w.margin(bodyLen * 0.9);
    final Offset p;
    if (w.chance(0.6)) {
      final side = w.rng.nextInt(4);
      p = switch (side) {
        0 => Offset(w.rand(margin, s.width - margin), margin),
        1 => Offset(w.rand(margin, s.width - margin), s.height - margin),
        2 => Offset(margin, w.rand(margin, s.height - margin)),
        _ => Offset(s.width - margin, w.rand(margin, s.height - margin)),
      };
    } else {
      p = w.randomPoint(margin: margin * 1.5);
    }
    // 目标必须落在老鼠能到达的范围内（与 _move 的边距一致），否则会顶墙原地跑
    return w.clampIn(p, _pad);
  }

  /// 跑动时离屏幕边的最小距离。
  double get _pad => w.margin(bodyLen * 0.4);

  void _newRun(_Mouse m, {double speedK = 1}) {
    m.state = _MS.run;
    m.goingHome = false;
    m.timer = 6; // 兜底：6 秒还没到就换目标
    m.target = _wanderTarget();
    m.speed = baseSpeed * w.rand(0.75, 1.25) * speedK;
  }

  void _goHome(_Mouse m, {double speedK = 1.4}) {
    // 最近的洞
    _Hole best = holes.first;
    var bd = double.infinity;
    for (final h in holes) {
      final d = (h.edge - m.pos).distance;
      if (d < bd) {
        bd = d;
        best = h;
      }
    }
    m.hole = best;
    m.goingHome = true;
    m.state = _MS.run;
    m.target = best.edge - best.inward * bodyLen * 0.1;
    m.speed = baseSpeed * speedK;
    m.timer = 8;
  }

  @override
  void update(double dt) {
    final remoteTarget = _remoteTarget;
    for (var i = 0; i < mice.length; i++) {
      final m = mice[i];
      m.timer -= dt;
      switch (m.state) {
        case _MS.hiding:
          if (m.timer <= 0 && !w.resting) {
            if (m.hole == null || w.chance(0.7)) _enterFromHole(m);
            m.state = _MS.peek;
            m.timer = w.rand(0.6, 1.4);
            m.pos = m.hole!.edge + m.hole!.inward * bodyLen * 0.45;
            if (w.chance(0.5)) w.sound.play('squeak', gain: 0.5, minGapMs: 400);
          }
        case _MS.peek:
          // 探头：小幅左右摆动
          m.heading = atan2(m.hole!.inward.dy, m.hole!.inward.dx) + sin(w.time * 7 + m.wobbleSeed) * 0.35;
          if (m.timer <= 0) _newRun(m);
        case _MS.pause:
          m.heading += sin(w.time * 9 + m.wobbleSeed) * dt * 1.5;
          if (m.timer <= 0) {
            if (w.chance(0.2)) {
              _goHome(m, speedK: 1.0);
            } else {
              _newRun(m, speedK: w.chance(0.3) ? 1.6 : 1.0);
            }
          }
        case _MS.startled:
          _move(m, dt, turnRate: 9, wander: 0.4);
          if (m.timer <= 0) _newRun(m);
        case _MS.run:
          if (i == _remoteIdx && remoteTarget != null && !m.goingHome) {
            m.target = remoteTarget;
            m.speed = baseSpeed * 1.2;
          }
          _move(m, dt, turnRate: 7 * w.speedMul.clamp(0.7, 1.4), wander: 0.25);
          final d = (m.target - m.pos).distance;
          if (m.timer <= 0 && !(i == _remoteIdx && remoteTarget != null)) {
            // 超时兜底：回洞的直接钻进去，其他的换个目标
            if (m.goingHome) {
              m.state = _MS.hiding;
              m.timer = w.resting ? 1e9 : w.rand(1.2, 4.0);
              m.goingHome = false;
            } else {
              _newRun(m);
            }
          } else if (d < bodyLen * 0.4) {
            if (m.goingHome) {
              m.state = _MS.hiding;
              m.timer = w.resting ? 1e9 : w.rand(1.2, 4.0);
              m.goingHome = false;
            } else if (i == _remoteIdx && remoteTarget != null) {
              // 遥控：到达手指处原地嗅探
              m.state = _MS.pause;
              m.timer = 0.3;
            } else if (w.chance(0.45)) {
              m.state = _MS.pause;
              m.timer = w.rand(0.4, 2.0);
            } else {
              _newRun(m, speedK: w.chance(0.25) ? 1.5 : 1.0);
            }
          }
      }
      if (m.state == _MS.run || m.state == _MS.startled) {
        m.anim += dt * 14 * (m.speed / baseSpeed).clamp(0.5, 2.0);
      }
    }
  }

  void _move(_Mouse m, double dt, {required double turnRate, double wander = 0}) {
    var desired = atan2(m.target.dy - m.pos.dy, m.target.dx - m.pos.dx);
    desired += smoothNoise(w.time * 2, m.wobbleSeed) * wander;
    m.heading = turnToward(m.heading, desired, turnRate * dt);
    m.pos += fromAngle(m.heading, m.speed * dt);
    // 不跑出屏幕（回洞时允许贴边）
    final pad = m.goingHome ? 0.0 : _pad;
    m.pos = w.clampIn(m.pos, pad);
  }

  @override
  void paint(Canvas c) {
    paintBackground(c);
    final holeImg = w.images['mouse/mouse_hole.png'];
    for (final h in holes) {
      if (holeImg != null) {
        drawSprite(c, holeImg, h.edge, holeW, rot: h.rot, anchor: const Offset(0.5, 0.9));
      } else {
        Fallback.hole(c, h.edge, holeW, h.rot);
      }
    }
    w.fx.paintUnder(c, w.images);
    final run = w.images.frames('mouse/mouse_run', 4);
    final idle = w.images['mouse/mouse_idle.png'];
    for (final m in mice) {
      if (m.state == _MS.hiding) continue;
      final moving = m.state == _MS.run || m.state == _MS.startled;
      drawShadow(c, m.pos + const Offset(4, 6), bodyLen * 0.95, bodyLen * 0.5, rot: m.heading);
      if (run.isNotEmpty) {
        final img = moving ? run[frameAt(m.anim, 1, run.length)] : (idle ?? run.first);
        // 侧视素材：往左跑时上下镜像，保持脚朝下
        drawSprite(c, img, m.pos, spriteW, rot: m.heading, flipY: cos(m.heading) < 0, anchor: const Offset(0.55, 0.54));
      } else {
        Fallback.mouse(c, m.pos, bodyLen, m.heading, (m.anim / 4) % 1, idle: !moving);
      }
    }
    w.fx.paintOver(c, w.images);
  }

  @override
  bool paw(Offset p, double r, {bool swipe = false}) {
    var hitAny = false;
    for (final m in mice) {
      if (m.state == _MS.hiding) continue;
      final d = (m.pos - p).distance;
      if (d < bodyLen * 0.42 + r * 0.5) {
        if (w.time - m.lastHit < 0.3) continue; // 受击冷却：一爪扫过不连算多次
        m.lastHit = w.time;
        hitAny = true;
        m.hitCount++;
        w.hit(m.pos);
        w.sound.play('squeak', gain: 1.0);
        w.fx.dust(m.pos);
        if (m.hitCount >= 3) {
          w.caught(m.pos);
          m.hitCount = 0;
          _goHome(m, speedK: 1.8);
        } else {
          _flee(m, p, 2.0);
        }
      } else if (d < bodyLen * 1.8 && m.state != _MS.startled && !m.goingHome) {
        _flee(m, p, 1.6);
        if (!swipe) w.sound.play('squeak', gain: 0.5, minGapMs: 300);
      }
    }
    return hitAny;
  }

  void _flee(_Mouse m, Offset from, double k) {
    final away = atan2(m.pos.dy - from.dy, m.pos.dx - from.dx) + w.rand(-0.6, 0.6);
    m.state = _MS.startled;
    m.goingHome = false;
    m.timer = w.rand(0.5, 0.9);
    m.heading = turnToward(m.heading, away, 1.2);
    m.target = m.pos + fromAngle(away, bodyLen * 4);
    m.target = w.clampIn(m.target, _pad);
    m.speed = baseSpeed * k;
  }

  Offset? _remoteTarget;

  int _remoteIdx = 0;

  @override
  void ownerDrag(Offset p) {
    if (mice.isEmpty) return;
    if (_remoteTarget == null) {
      // 开始遥控：选一只看得见的老鼠；都在洞里就叫出第一只
      final vis = mice.indexWhere((m) => m.state != _MS.hiding);
      _remoteIdx = vis >= 0 ? vis : 0;
    }
    _remoteTarget = p;
    final m = mice[_remoteIdx];
    if (m.state == _MS.hiding) {
      m.state = _MS.peek;
      m.timer = 0.2;
      m.pos = m.hole!.edge + m.hole!.inward * bodyLen * 0.45;
    } else if (m.state == _MS.pause || m.goingHome) {
      _newRun(m);
    }
  }

  @override
  void ownerRelease() => _remoteTarget = null;

  @override
  void beginRest() {
    for (final m in mice) {
      if (m.state != _MS.hiding) {
        _goHome(m, speedK: 0.8);
      } else {
        m.timer = 1e9;
      }
    }
  }
}
