import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/catalog.dart';
import '../core/services.dart';
import '../core/stats.dart';
import 'modes/modes.dart';
import 'world.dart';

class GameArgs {
  final String modeId; // 具体玩法或 random
  final bool remote;
  final int minutes; // 0 = 不限
  const GameArgs({required this.modeId, this.remote = false, required this.minutes});
}

class GameScreen extends StatefulWidget {
  /// 当前运行的玩法，仅供测试和演示录制读取猎物位置。
  @visibleForTesting
  static GameMode? debugMode;

  final GameArgs args;
  const GameScreen({super.key, required this.args});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _PointerTrack {
  final Offset downPos;
  final double downTime;
  Offset pos;
  double lastCheck;
  bool owner = false;
  bool hitCounted = false;
  _PointerTrack(this.downPos, this.downTime) : pos = downPos, lastCheck = downTime;
}

class _GameScreenState extends State<GameScreen> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker;
  final ValueNotifier<int> _frame = ValueNotifier(0);
  final ValueNotifier<int> _shownSec = ValueNotifier(-1); // 倒计时显示，只在秒数变化时重建
  GameWorld? _world;
  GameMode? _mode;
  Duration _last = Duration.zero;
  final DateTime _start = DateTime.now();
  /// 实际游玩秒数（休息期间不计）。
  double _played = 0;

  /// 到这个秒数进入休息；0 = 不限。「再玩 5 分钟」只把它往后推。
  late double _nextRestAt = widget.args.minutes * 60.0;
  int? _ownerPointer; // 当前遥控的手指
  bool _exiting = false;
  final Map<String, double> _modeSeconds = {};
  final Map<int, _PointerTrack> _pointers = {};

  // 随机轮播
  late final bool _random = widget.args.modeId == randomModeId;
  double _rotateTimer = 0;
  double _fade = 1; // 1 = 全黑，入场淡入
  String? _pendingMode;
  final List<String> _recentModes = [];

  // 状态
  bool _resting = false;
  double _restTime = 0;
  bool _showHint = true;
  String? _toast;
  double _toastTime = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable().catchError((_) {});
    _ticker = createTicker(_tick)..start();
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) setState(() => _showHint = false);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      _last = Duration.zero; // 回来后的第一帧不计时
    } else {
      // 切后台、锁屏、来电：停循环音，放开所有触点，先把本局存一次（进程可能被回收）
      services.sound.stopLoops();
      _releaseAllPointers();
      _record();
    }
  }

  void _releaseAllPointers() {
    for (final id in _pointers.keys) {
      _world?.releasePointer(id);
    }
    _pointers.clear();
    if (_ownerPointer != null) {
      _ownerPointer = null;
      _mode?.ownerRelease();
    }
  }

  String _pickRandomMode() {
    final pool = modeCatalog.map((m) => m.id).where((id) => !_recentModes.contains(id)).toList();
    final id = pool[Random().nextInt(pool.length)];
    _recentModes.add(id);
    if (_recentModes.length > 3) _recentModes.removeAt(0);
    return id;
  }

  void _ensureWorld(Size size) {
    final w = _world;
    if (w == null) {
      _world = GameWorld(
        size: size,
        images: services.images,
        sound: services.sound,
        settings: services.settings,
        remote: widget.args.remote,
        haptic: (strong) => strong ? HapticFeedback.mediumImpact() : HapticFeedback.selectionClick(),
      );
      _switchTo(_random ? _pickRandomMode() : widget.args.modeId);
      _rotateTimer = services.settings.rotateSeconds.toDouble();
    } else if (w.size != size) {
      final old = w.size;
      w.size = size;
      _mode?.resized(old, size);
    }
  }

  void _switchTo(String id) {
    _mode?.dispose();
    final m = createMode(id, _world!);
    m.start();
    _mode = m;
    GameScreen.debugMode = m;
  }

  void _tick(Duration now) {
    final first = _last == Duration.zero;
    final raw = (now - _last).inMicroseconds / 1e6;
    _last = now;
    // 物理步长：首帧或卡顿后避免跳跃
    final dt = (first || raw <= 0 || raw > 0.1) ? 1 / 60 : raw;
    // 计时用真实时间（单帧最多 1 秒；首帧、从后台回来不计）
    final realDt = (first || raw <= 0) ? 0.0 : min(raw, 1.0);
    final w = _world;
    final m = _mode;
    if (w == null || m == null) return;

    if (!_resting) {
      _played += realDt;
      _modeSeconds[m.id] = (_modeSeconds[m.id] ?? 0) + realDt;
    }
    if (_toast != null) {
      _toastTime -= dt;
      if (_toastTime <= 0) setState(() => _toast = null);
    }

    // 时间到 → 休息
    if (_nextRestAt > 0 && !_resting && _played >= _nextRestAt) _beginRest();
    final shown = (_nextRestAt == 0 ? _played : max(0.0, _nextRestAt - _played)).floor();
    if (shown != _shownSec.value) _shownSec.value = shown;
    if (_resting) _restTime += dt;

    // 随机轮播
    if (_random && !_resting) {
      _rotateTimer -= realDt;
      if (_rotateTimer <= 0 && _pendingMode == null) {
        _pendingMode = _pickRandomMode();
      }
    }
    if (_pendingMode != null) {
      _fade += dt / 0.6;
      if (_fade >= 1) {
        _fade = 1;
        _switchTo(_pendingMode!);
        _pendingMode = null;
        _rotateTimer = services.settings.rotateSeconds.toDouble();
      }
    } else if (_fade > 0) {
      _fade = max(0, _fade - dt / 0.6);
    }

    w.update(dt);
    m.update(dt);
    _frame.value++;
  }

  void _beginRest() {
    _resting = true;
    _releaseAllPointers();
    _restTime = 0;
    _world?.resting = true;
    _mode?.beginRest();
    _pendingMode = null;
    setState(() {});
  }

  void _continuePlaying() {
    final w = _world;
    if (w == null) return;
    setState(() {
      _resting = false;
      w.resting = false;
      // 再玩 5 分钟：只推后休息点，已玩时长不变
      _nextRestAt = _played + 5 * 60;
      _pendingMode = _random ? _pickRandomMode() : _mode!.id;
    });
  }

  /// 可多次调用：同一局按开始时间覆盖更新（切后台时先存一次，退出时再更新）。
  void _record() {
    final w = _world;
    if (w == null) return;
    services.stats.upsertRecord(SessionRecord(
      catId: services.stats.currentCatId,
      mode: widget.args.modeId,
      start: _start,
      seconds: _played.round(),
      paws: w.paws,
      hits: w.hits,
      catches: w.catches,
      modeSeconds: _modeSeconds.map((k, v) => MapEntry(k, v.round())),
    ));
  }

  void _exit() {
    if (_exiting) return; // 退场动画期间重复触发会把首页也弹掉
    _exiting = true;
    _record();
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    if (GameScreen.debugMode == _mode) GameScreen.debugMode = null;
    WidgetsBinding.instance.removeObserver(this);
    _record();
    _ticker.dispose();
    _frame.dispose();
    _shownSec.dispose();
    _mode?.dispose();
    services.sound.stopLoops();
    WakelockPlus.disable().catchError((_) {});
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  // ───────── 触摸 ─────────

  double _radiusOf(PointerEvent e) {
    // 肉垫接触面通常比手指大；radiusMajor 为 0 的设备给一个默认值
    // 上限防止整条前肢压屏时一次命中半个屏幕
    final r = e.radiusMajor;
    return (r.isFinite ? r : 0.0).clamp(0.55 * cm, 2.2 * cm);
  }

  void _onDown(PointerDownEvent e) {
    final w = _world, m = _mode;
    if (w == null || m == null || _fade > 0.6) return;
    final t = _PointerTrack(e.localPosition, w.time);
    _pointers[e.pointer] = t;
    if (_resting) return;
    w.notePaw();
    if (services.settings.pawPrints) w.fx.paw(e.localPosition, 2.8 * cm);
    w.currentPointer = e.pointer;
    final hitsBefore = w.hits;
    m.paw(e.localPosition, _radiusOf(e));
    t.hitCounted = w.hits > hitsBefore;
    w.currentPointer = null;
  }

  void _onMove(PointerMoveEvent e) {
    final w = _world, m = _mode;
    final t = _pointers[e.pointer];
    if (w == null || m == null || t == null || _resting) return;
    t.pos = e.localPosition;
    // 遥控：按住超过 0.25 秒再拖动的手指视为主人；同一时间只有一根手指能遥控
    if (widget.args.remote &&
        !t.owner &&
        _ownerPointer == null &&
        w.time - t.downTime > 0.25 &&
        (t.pos - t.downPos).distance > 0.8 * cm) {
      t.owner = true;
      _ownerPointer = e.pointer;
      // 撤销这根手指按下时记的拍击/命中，不污染猫的统计和自适应难度
      w.paws = max(0, w.paws - 1);
      if (t.hitCounted) w.hits = max(0, w.hits - 1);
    }
    if (t.owner) {
      m.ownerDrag(e.localPosition);
      return;
    }
    // 猫的滑动扫击：节流检测
    if (w.time - t.lastCheck > 0.07) {
      t.lastCheck = w.time;
      w.currentPointer = e.pointer;
      final hitsBefore = w.hits;
      m.paw(e.localPosition, _radiusOf(e), swipe: true);
      if (w.hits > hitsBefore) t.hitCounted = true;
      w.currentPointer = null;
    }
  }

  void _onUp(PointerEvent e) {
    _pointers.remove(e.pointer);
    _world?.releasePointer(e.pointer);
    if (e.pointer == _ownerPointer) {
      _ownerPointer = null;
      _mode?.ownerRelease();
    }
  }

  bool get _hold => services.settings.exitNeedsHold;
  String get _exitHint => _hold ? '长按左上角的锁 2 秒退出' : '点左上角的锁退出';

  void _showToast(String s) {
    setState(() {
      _toast = s;
      _toastTime = 2.2;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _showToast(_exitHint);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: LayoutBuilder(builder: (context, c) {
          final size = Size(c.maxWidth, c.maxHeight);
          _ensureWorld(size);
          return Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _onDown,
                  onPointerMove: _onMove,
                  onPointerUp: _onUp,
                  onPointerCancel: _onUp,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _GamePainter(this),
                      size: size,
                    ),
                  ),
                ),
              ),
              // 剩余时间（主人看）
              Positioned(
                top: MediaQuery.paddingOf(context).top + 12,
                right: MediaQuery.paddingOf(context).right + 16,
                child: IgnorePointer(
                  child: ValueListenableBuilder<int>(
                    valueListenable: _shownSec,
                    builder: (_, s, _) {
                      s = max(0, s);
                      final txt = '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
                      return Text(
                        _nextRestAt == 0 ? '已玩 $txt' : '剩余 $txt',
                        style: const TextStyle(color: Color(0x88FFFFFF), fontSize: 13, fontFeatures: [FontFeature.tabularFigures()]),
                      );
                    },
                  ),
                ),
              ),
              Positioned(
                top: MediaQuery.paddingOf(context).top + 8,
                left: MediaQuery.paddingOf(context).left + 8,
                child: _HoldButton(
                  icon: Icons.lock_outline,
                  hold: _hold ? const Duration(seconds: 2) : const Duration(milliseconds: 1),
                  onDone: _exit,
                  onTapHint: _hold ? () => _showToast('长按 2 秒退出') : null,
                ),
              ),
              if (_showHint)
                Positioned(
                  top: MediaQuery.paddingOf(context).top + 18,
                  left: MediaQuery.paddingOf(context).left + 72,
                  child: IgnorePointer(
                      child: _Pill(widget.args.remote ? '${_hold ? '长按锁 2 秒退出' : '点锁退出'} · 按住拖动可遥控' : (_hold ? '长按锁 2 秒退出' : '点锁退出'))),
                ),
              if (_toast != null)
                Positioned(
                  bottom: 40,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(child: Center(child: _Pill(_toast!))),
                ),
              if (_resting) _RestOverlay(world: _world!, seconds: _played, restTime: _restTime, onContinue: _continuePlaying, onExit: _exit),
            ],
          );
        }),
      ),
    );
  }
}

class _GamePainter extends CustomPainter {
  final _GameScreenState s;
  _GamePainter(this.s) : super(repaint: s._frame);

  @override
  void paint(Canvas canvas, Size size) {
    final m = s._mode;
    if (m == null) return;
    canvas.clipRect(Offset.zero & size);
    m.paint(canvas);
    if (s._resting) {
      final k = (s._restTime / 2.5).clamp(0.0, 1.0);
      canvas.drawRect(Offset.zero & size, Paint()..color = Color.fromRGBO(0, 0, 0, 0.55 * k));
    }
    if (s._fade > 0) {
      canvas.drawRect(Offset.zero & size, Paint()..color = Color.fromRGBO(0, 0, 0, s._fade));
    }
  }

  @override
  bool shouldRepaint(covariant _GamePainter old) => false;
}

class _Pill extends StatelessWidget {
  final String text;
  const _Pill(this.text);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: const Color(0xCC000000), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 13)),
      );
}

/// 长按触发的按钮，显示进度圈。猫的随机拍打不会误触。
class _HoldButton extends StatefulWidget {
  final IconData icon;
  final Duration hold;
  final VoidCallback onDone;
  final VoidCallback? onTapHint;
  final String? label;
  final bool light;
  const _HoldButton({required this.icon, required this.hold, required this.onDone, this.onTapHint, this.label, this.light = false});

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.hold)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        HapticFeedback.heavyImpact();
        widget.onDone();
      }
    });
  double _downAt = 0;
  int? _pointer; // 只跟踪第一个按下的触点，其他触点不干扰

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _cancel() {
    _pointer = null;
    if (_c.status != AnimationStatus.completed) _c.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.light ? Colors.black : Colors.white;
    final bg = widget.light ? Colors.white : const Color(0x55000000);
    return Listener(
      onPointerDown: (e) {
        if (_pointer != null) return;
        _pointer = e.pointer;
        _downAt = DateTime.now().millisecondsSinceEpoch.toDouble();
        _c.forward(from: 0);
      },
      onPointerMove: (e) {
        if (e.pointer != _pointer) return;
        // 拖出按钮（留 16dp 容差）就取消：猫爪按住后拖走不会触发
        final box = context.findRenderObject() as RenderBox?;
        if (box != null && !(Offset.zero & box.size).inflate(16).contains(e.localPosition)) _cancel();
      },
      onPointerUp: (e) {
        if (e.pointer != _pointer) return;
        if (_c.status != AnimationStatus.completed &&
            DateTime.now().millisecondsSinceEpoch - _downAt < 300) {
          widget.onTapHint?.call();
        }
        _cancel();
      },
      onPointerCancel: (e) {
        if (e.pointer == _pointer) _cancel();
      },
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final ring = SizedBox(
            width: 48,
            height: 48,
            child: Stack(alignment: Alignment.center, children: [
              Container(width: 48, height: 48, decoration: BoxDecoration(shape: BoxShape.circle, color: bg)),
              SizedBox(
                width: 44,
                height: 44,
                child: CircularProgressIndicator(
                  value: _c.value,
                  strokeWidth: 3,
                  color: fg,
                  backgroundColor: Colors.transparent,
                ),
              ),
              Icon(widget.icon, color: fg.withValues(alpha: 0.85), size: 22),
            ]),
          );
          if (widget.label == null) return Transform.scale(scale: 1 + _c.value * 0.12, child: ring);
          return Container(
            padding: const EdgeInsets.fromLTRB(6, 6, 18, 6),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(32), border: Border.all(color: fg.withValues(alpha: 0.2))),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              ring,
              const SizedBox(width: 8),
              Text(widget.label!, style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w600)),
            ]),
          );
        },
      ),
    );
  }
}

class _RestOverlay extends StatelessWidget {
  final GameWorld world;
  final double seconds;
  final double restTime;
  final VoidCallback onContinue;
  final VoidCallback onExit;
  const _RestOverlay({required this.world, required this.seconds, required this.restTime, required this.onContinue, required this.onExit});

  @override
  Widget build(BuildContext context) {
    final s = seconds.round();
    final rate = world.paws == 0 ? 0 : (world.hits * 100 / world.paws).round();
    return Positioned.fill(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOut,
        builder: (context, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 20 * (1 - v)), child: child)),
        child: Center(
          child: SingleChildScrollView(
            child: Container(
            constraints: const BoxConstraints(maxWidth: 460),
            margin: const EdgeInsets.all(24),
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('本局结束', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('${services.stats.currentCat.name} · ${s ~/ 60} 分 ${s % 60} 秒', style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 20),
              Row(children: [
                _stat('拍击', '${world.paws}'),
                _stat('命中', '${world.hits}'),
                _stat('抓到', '${world.catches}'),
                _stat('命中率', '$rate%'),
              ]),
              const SizedBox(height: 24),
              const Text('按钮需长按 1 秒，防止猫误触', style: TextStyle(color: Colors.black45, fontSize: 12)),
              const SizedBox(height: 10),
              Wrap(spacing: 12, runSpacing: 12, children: [
                _HoldButton(icon: Icons.replay, label: '再玩 5 分钟', light: true, hold: const Duration(seconds: 1), onDone: onContinue),
                _HoldButton(icon: Icons.close, label: '退出', light: true, hold: const Duration(seconds: 1), onDone: onExit),
              ]),
            ]),
          ),
          ),
        ),
      ),
    );
  }

  Widget _stat(String k, String v) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(v, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
          Text(k, style: const TextStyle(color: Colors.black54, fontSize: 12)),
        ]),
      );
}
