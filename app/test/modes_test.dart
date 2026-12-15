import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaoqu/core/assets.dart';
import 'package:miaoqu/core/audio.dart';
import 'package:miaoqu/core/catalog.dart';
import 'package:miaoqu/core/settings.dart';
import 'package:miaoqu/game/modes/modes.dart';
import 'package:miaoqu/game/world.dart';

/// 逐个玩法模拟运行：随机拍击、滑动、遥控、旋转屏幕、进入休息，确保无异常且状态有效。
void runMode(String id, ImageBank images, {required bool remote}) {
  final settings = AppSettings()..preyCount = 6;
  final w = GameWorld(
    size: const Size(1280, 800),
    images: images,
    sound: SoundBank(settings),
    settings: settings,
    haptic: (_) {},
    remote: remote,
  );
  final m = createMode(id, w)..start();
  final rng = Random(42);
  const dt = 1 / 60;
  for (var f = 0; f < 3600; f++) {
    // 1 分钟游戏
    if (f == 1500) {
      final old = w.size;
      w.size = const Size(800, 1280); // 旋转为竖屏
      m.resized(old, w.size);
    }
    if (f % 7 == 0) {
      w.notePaw();
      // 一半拍击瞄准猎物附近，保证覆盖命中逻辑
      final bodies = m.bodies.toList();
      final target = bodies.isNotEmpty && rng.nextBool()
          ? bodies[rng.nextInt(bodies.length)].pos + Offset(rng.nextDouble() * 30 - 15, rng.nextDouble() * 30 - 15)
          : Offset(rng.nextDouble() * w.size.width, rng.nextDouble() * w.size.height);
      m.paw(target, 35, swipe: f % 21 == 0);
    }
    if (remote && f > 600 && f < 900) m.ownerDrag(Offset(400 + 200 * sin(f / 30), 400));
    if (remote && f == 900) m.ownerRelease();
    if (f == 3000) {
      w.resting = true;
      m.beginRest();
    }
    w.update(dt);
    m.update(dt);
    for (final b in m.bodies) {
      expect(b.pos.dx.isFinite && b.pos.dy.isFinite, isTrue, reason: '$id frame $f non-finite position');
    }
    if (f % 60 == 0) {
      final rec = ui.PictureRecorder();
      m.paint(Canvas(rec));
      rec.endRecording().dispose();
    }
  }
  m.dispose();
  expect(w.paws, greaterThan(0));
  // ignore: avoid_print
  print('$id remote=$remote: paws=${w.paws} hits=${w.hits} catches=${w.catches} difficulty=${w.difficulty.toStringAsFixed(2)}');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('fallback drawing (no images)', () {
    for (final m in modeCatalog) {
      test(m.id, () => runMode(m.id, ImageBank(), remote: m.supportsRemote));
    }
  });

  testWidgets('with real sprites', (tester) async {
    final bank = ImageBank();
    await tester.runAsync(() => bank.loadAll((_) {}));
    expect(bank.missing, isEmpty, reason: 'missing: ${bank.missing}');
    for (final m in modeCatalog) {
      runMode(m.id, bank, remote: false);
    }
  });

  test('asset manifest files exist', () async {
    for (final p in imageManifest) {
      final data = await rootBundle.load('assets/images/$p');
      expect(data.lengthInBytes, greaterThan(100), reason: p);
    }
  });
}
