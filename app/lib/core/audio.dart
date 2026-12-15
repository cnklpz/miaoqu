import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'settings.dart';

/// 音效分组：名称 -> 变体数量。文件为 `assets/audio/<name>_<i>.wav` 或 `<name>.wav`。
const _groups = <String, int>{
  'squeak': 3,
  'chirp': 3,
  'splash': 2,
  'bell': 2,
  'rustle': 2,
  'bounce': 2,
  'catch': 1,
  'ui_tap': 1,
};

const _loops = ['buzz_loop', 'flutter_loop'];

/// 一个音效文件的固定播放器环。lowLatency 模式收不到播放完成事件，
/// 用 AudioPool 会每次新建播放器且永不回收（越玩越卡），所以这里预建固定数量轮流使用。
class _Voice {
  final List<AudioPlayer> players;
  int next = 0;
  _Voice(this.players);

  void play(double volume) {
    final p = players[next];
    next = (next + 1) % players.length;
    () async {
      try {
        await p.stop();
        await p.setVolume(volume);
        await p.resume();
      } catch (_) {}
    }();
  }
}

class SoundBank {
  static const voicesPerFile = 3;

  final AppSettings settings;
  final Map<String, List<_Voice>> _pools = {};
  final Map<String, AudioPlayer> _loopPlayers = {};
  final Map<String, bool> _loopOn = {};
  final Map<String, int> _lastPlay = {};
  final _rng = Random();
  bool ready = false;

  SoundBank(this.settings);

  Future<void> load(void Function(double) onProgress) async {
    try {
      await AudioPlayer.global.setAudioContext(
        AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build(),
      );
    } catch (_) {}
    final total = _groups.values.fold<int>(0, (a, b) => a + b) + _loops.length;
    var done = 0;
    for (final e in _groups.entries) {
      final list = <_Voice>[];
      for (var i = 0; i < e.value; i++) {
        final file = e.value == 1 ? 'audio/${e.key}.wav' : 'audio/${e.key}_$i.wav';
        try {
          final players = <AudioPlayer>[];
          for (var k = 0; k < voicesPerFile; k++) {
            final p = AudioPlayer();
            await p.setPlayerMode(PlayerMode.lowLatency);
            await p.setReleaseMode(ReleaseMode.stop);
            await p.setSource(AssetSource(file));
            players.add(p);
          }
          list.add(_Voice(players));
        } catch (err) {
          debugPrint('sound missing $file: $err');
        }
        onProgress(++done / total);
      }
      _pools[e.key] = list;
    }
    for (final l in _loops) {
      try {
        final p = AudioPlayer();
        await p.setPlayerMode(PlayerMode.mediaPlayer);
        await p.setReleaseMode(ReleaseMode.loop);
        await p.setSource(AssetSource('audio/$l.wav'));
        _loopPlayers[l] = p;
      } catch (err) {
        debugPrint('loop missing $l: $err');
      }
      onProgress(++done / total);
    }
    ready = true;
  }

  /// 播放一组音效中的随机变体。[gain] 为相对音量，[minGapMs] 防止同一音效刷屏。
  void play(String group, {double gain = 1.0, int minGapMs = 90}) {
    if (!settings.sound || !ready) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - (_lastPlay[group] ?? 0) < minGapMs) return;
    _lastPlay[group] = now;
    final pools = _pools[group];
    if (pools == null || pools.isEmpty) return;
    pools[_rng.nextInt(pools.length)].play((settings.volume * gain).clamp(0.0, 1.0));
  }

  final Map<String, double> _loopVol = {};

  /// 每帧都可能调用：只有开关或音量真正变化时才发原生调用。
  void setLoop(String name, bool on, {double gain = 0.5}) {
    final p = _loopPlayers[name];
    if (p == null) return;
    final want = on && settings.sound;
    final vol = (settings.volume * gain).clamp(0.0, 1.0);
    if (want && ((_loopVol[name] ?? -1) - vol).abs() > 0.01) {
      _loopVol[name] = vol;
      p.setVolume(vol);
    }
    if (_loopOn[name] == want) return;
    _loopOn[name] = want;
    want ? p.resume() : p.pause();
  }

  void stopLoops() {
    for (final n in _loopPlayers.keys) {
      setLoop(n, false);
    }
  }
}
