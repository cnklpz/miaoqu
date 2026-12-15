import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaoqu/core/services.dart';
import 'package:miaoqu/core/stats.dart';
import 'package:miaoqu/main.dart';
import 'package:miaoqu/ui/home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 用系统中文字体渲染主人界面截图到 ../out/ui/，检查平板/手机布局。
Future<void> loadFont(String family, String path) async {
  final f = File(path);
  if (!f.existsSync()) return;
  final loader = FontLoader(family)..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
  await loader.load();
}

final _shotKey = GlobalKey();

Future<void> shot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  final boundary = _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final img = await boundary.toImage(pixelRatio: tester.view.devicePixelRatio);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory('../out/ui').createSync(recursive: true);
    File('../out/ui/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    await loadFont('Roboto', 'C:/Windows/Fonts/simhei.ttf');
    await loadFont('FlutterTest', 'C:/Windows/Fonts/Deng.ttf');
    await loadFont('MaterialIcons', 'D:/FlutterSDK/bin/cache/artifacts/material_fonts/materialicons-regular.otf');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({'settings_v1': '{"showTips": false}'});
    services.audioEnabled = false;
  });

  Future<void> boot(WidgetTester tester, Size size, double dpr) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(key: _shotKey, child: const MiaoquApp()));
    for (var i = 0; i < 60 && find.byType(HomeScreen).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    // 预置几条记录让统计页有内容
    if (services.stats.records.isEmpty) {
      final now = DateTime.now();
      final modes = ['mouse', 'laser', 'fish', 'feather', 'random', 'mouse', 'bird'];
      for (var d = 0; d < 7; d++) {
        services.stats.addRecord(SessionRecord(
          catId: services.stats.currentCatId,
          mode: modes[d],
          start: now.subtract(Duration(days: d, hours: 1)),
          seconds: 300 + d * 70,
          paws: 80 + d * 9,
          hits: 30 + d * 3,
          catches: 8 + d,
          modeSeconds: {modes[d] == 'random' ? 'yarn' : modes[d]: 300 + d * 70},
        ));
      }
    }
    // 卡片封面图需要真实异步解码
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('tablet', (tester) async {
    await boot(tester, const Size(2560, 1600), 2);
    await shot(tester, 'tablet_home');
    await tester.tap(find.widgetWithText(Card, '老鼠'));
    await tester.pumpAndSettle();
    await shot(tester, 'tablet_start_sheet');
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('统计'));
    await shot(tester, 'tablet_stats');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('设置'));
    await shot(tester, 'tablet_settings');
  });

  testWidgets('phone', (tester) async {
    await boot(tester, const Size(1080, 2340), 2.75);
    await shot(tester, 'phone_home');
  });

  // 回归：小米手机竖屏 + 系统字体放大，卡片介绍文字曾被截掉半行
  testWidgets('phone large font', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await boot(tester, const Size(1220, 2712), 2.75);
    await shot(tester, 'phone_home_large_font');
    expect(tester.takeException(), isNull);
    // 每张可见卡片里的介绍文字都必须完整落在卡片内
    for (final e in find.byType(Card).evaluate()) {
      final card = tester.getRect(find.byWidget(e.widget));
      final texts = find.descendant(of: find.byWidget(e.widget), matching: find.byType(Text));
      for (final t in texts.evaluate()) {
        final r = tester.getRect(find.byWidget(t.widget));
        expect(r.bottom <= card.bottom + 0.5, isTrue, reason: '文字超出卡片底部');
      }
    }
  });
}
