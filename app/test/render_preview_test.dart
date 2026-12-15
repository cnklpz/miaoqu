import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaoqu/core/assets.dart';
import 'package:miaoqu/core/audio.dart';
import 'package:miaoqu/core/catalog.dart';
import 'package:miaoqu/core/settings.dart';
import 'package:miaoqu/game/modes/modes.dart';
import 'package:miaoqu/game/world.dart';

/// 把每个玩法跑几秒后渲染成 PNG，输出到 ../out/preview/，用于人工检查画面。
void main() {
  for (final style in ArtStyle.values) {
    testWidgets(
      'render previews ${style.name}',
      (tester) => _render(tester, style),
    );
  }
}

Future<void> _render(WidgetTester tester, ArtStyle style) async {
  final bank = ImageBank();
  await tester.runAsync(() => bank.loadAll((_) {}, root: style.root));
  expect(bank.missing, isEmpty, reason: '${style.label}画风缺图');
  final dir = Directory(
    style == ArtStyle.real ? '../out/preview' : '../out/preview_sketch',
  )..createSync(recursive: true);
  for (final info in modeCatalog) {
    for (final size in const [Size(1280, 800), Size(800, 1280)]) {
      final settings = AppSettings()..preyCount = 4;
      final w = GameWorld(
        size: size,
        images: bank,
        sound: SoundBank(settings),
        settings: settings,
        haptic: (_) {},
      );
      final m = createMode(info.id, w)..start();
      for (var f = 0; f < 60 * 6; f++) {
        if (f % 50 == 0 && f > 0) {
          final p = m.bodies.isEmpty
              ? size.center(Offset.zero)
              : m.bodies.first.pos + const Offset(60, 40);
          w.notePaw();
          w.fx.paw(p, 2.8 * cm);
          m.paw(p, 35);
        }
        w.update(1 / 60);
        m.update(1 / 60);
      }
      final rec = ui.PictureRecorder();
      m.paint(Canvas(rec));
      final pic = rec.endRecording();
      await tester.runAsync(() async {
        final img = await pic.toImage(size.width.toInt(), size.height.toInt());
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        File(
          '${dir.path}/${info.id}_${size.width > size.height ? 'land' : 'port'}.png',
        ).writeAsBytesSync(bytes!.buffer.asUint8List());
      });
      m.dispose();
    }
  }
}
