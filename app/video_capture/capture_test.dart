// ignore_for_file: invalid_use_of_visible_for_testing_member
// 宣传视频录制：用测试框架驱动真实 App（真实界面、真实游戏循环），逐帧导出给 ffmpeg。
// 运行：flutter test video_capture/capture_test.dart
// 输出：../video/clips/<段落>.mp4
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaoqu/core/services.dart';
import 'package:miaoqu/core/settings.dart';
import 'package:miaoqu/core/stats.dart';
import 'package:miaoqu/game/game_screen.dart';
import 'package:miaoqu/main.dart';
import 'package:miaoqu/ui/home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const fps = 30;
final _key = GlobalKey();
final _rng = Random(7);
final clipsDir = Directory('../video/clips');

Future<void> loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    loader.addFont(Future.value(ByteData.sublistView(File(p).readAsBytesSync())));
  }
  await loader.load();
}

class Rec {
  final WidgetTester t;
  Process? _p;
  int frames = 0;
  Rec(this.t);

  Future<void> start(String name) async {
    final size = t.view.physicalSize;
    await t.runAsync(() async {
      _p = await Process.start('ffmpeg', [
        '-y', '-loglevel', 'error',
        '-f', 'rawvideo', '-pix_fmt', 'rgba', '-s', '${size.width.toInt()}x${size.height.toInt()}', '-r', '$fps', '-i', '-',
        '-c:v', 'libx264', '-preset', 'medium', '-crf', '16', '-pix_fmt', 'yuv420p',
        '${clipsDir.path}/$name.mp4',
      ]);
      _p!.stderr.listen((d) => stderr.add(d));
    });
    frames = 0;
  }

  Future<void> capture() async {
    final b = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await t.runAsync(() async {
      final img = await b.toImage(pixelRatio: t.view.devicePixelRatio);
      final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      img.dispose();
      _p!.stdin.add(bd!.buffer.asUint8List());
      await _p!.stdin.flush();
    });
    frames++;
  }

  Future<void> stop() async {
    await t.runAsync(() async {
      await _p!.stdin.close();
      await _p!.exitCode;
    });
    _p = null;
  }
}

Rec? rec;

/// 推进 [seconds] 秒；录制中则每帧截图。[each] 在每帧之前调用（帧号）。
Future<void> run(WidgetTester t, double seconds, {Future<void> Function(int f)? each}) async {
  final n = (seconds * fps).round();
  for (var i = 0; i < n; i++) {
    if (each != null) await each(i);
    await t.pump(const Duration(microseconds: 1000000 ~/ fps));
    if (rec != null) await rec!.capture();
  }
}

Future<void> clip(WidgetTester t, String name, Future<void> Function() body) async {
  rec = Rec(t);
  await rec!.start(name);
  await body();
  await rec!.stop();
  // ignore: avoid_print
  print('clip $name: ${rec!.frames} frames');
  rec = null;
}

/// 模拟猫拍击：多数拍向某只猎物附近，少数拍空。
Future<void> paw(WidgetTester t, {double spread = 30, double missRate = 0.25}) async {
  final m = GameScreen.debugMode;
  final size = t.view.physicalSize / t.view.devicePixelRatio;
  Offset p;
  final bodies = m?.bodies
          .where((b) => b.pos.dx > 20 && b.pos.dy > 80 && b.pos.dx < size.width - 20 && b.pos.dy < size.height - 20)
          .toList() ??
      [];
  if (bodies.isEmpty || _rng.nextDouble() < missRate) {
    p = Offset(60 + _rng.nextDouble() * (size.width - 120), 120 + _rng.nextDouble() * (size.height - 180));
  } else {
    final b = bodies[_rng.nextInt(bodies.length)];
    p = b.pos + Offset((_rng.nextDouble() - 0.5) * 2 * spread, (_rng.nextDouble() - 0.5) * 2 * spread);
  }
  await t.tapAt(p);
}

Future<void> openMode(WidgetTester t, String name, {String minutes = '10 分钟', bool remote = false, bool recordNav = false}) async {
  await t.tap(find.widgetWithText(Card, name).last);
  await run(t, recordNav ? 1.0 : 0.6);
  await t.tap(find.text(minutes));
  await run(t, 0.3);
  if (remote) {
    await t.tap(find.byType(Switch).last);
    await run(t, 0.3);
  }
  await t.tap(find.text('开始'));
}

Future<void> holdLock(WidgetTester t, {double seconds = 2.3}) async {
  final g = await t.startGesture(t.getCenter(find.byIcon(Icons.lock_outline)));
  await run(t, seconds);
  await g.up();
}

Future<void> settleHome(WidgetTester t) async {
  await run(t, 0.6);
  expect(find.byType(GameScreen), findsNothing);
}

Future<void> boot(WidgetTester t) async {
  await t.pumpWidget(RepaintBoundary(key: _key, child: const MiaoquApp()));
  for (var i = 0; i < 80 && find.byType(HomeScreen).evaluate().isEmpty; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
    await t.pump(const Duration(milliseconds: 100));
  }
  // 封面图解码需要真实异步时间
  for (var i = 0; i < 8; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 120)));
    await t.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  setUpAll(() async {
    clipsDir.createSync(recursive: true);
    const deng = ['C:/Windows/Fonts/Deng.ttf', 'C:/Windows/Fonts/Dengb.ttf'];
    await loadFont('Roboto', deng);
    await loadFont('FlutterTest', deng);
    await loadFont('MaterialIcons', ['D:/FlutterSDK/bin/cache/artifacts/material_fonts/materialicons-regular.otf']);
    SharedPreferences.setMockInitialValues({
      'settings_v1': '{"showTips": false, "preyCount": 3}',
      'cats_v1': '[{"id":"c1","name":"团子","c":1}]',
      'current_cat_v1': 'c1',
    });
    services.audioEnabled = false;
  });

  testWidgets('tablet', (t) async {
    t.view.physicalSize = const Size(1536, 960); // 1280x800 dp 平板
    t.view.devicePixelRatio = 1.2;
    addTearDown(t.view.reset);
    await boot(t);

    // 过去 6 天的演示记录，让统计页有趋势
    final now = DateTime.now();
    const modes = ['mouse', 'laser', 'feather', 'fish', 'random', 'mouse'];
    for (var d = 1; d <= 6; d++) {
      services.stats.addRecord(SessionRecord(
        catId: 'c1',
        mode: modes[d - 1],
        start: now.subtract(Duration(days: d, hours: 2)),
        seconds: 420 + (d * 97) % 300,
        paws: 120 + (d * 37) % 90,
        hits: 45 + (d * 13) % 30,
        catches: 12 + d % 5,
        modeSeconds: {modes[d - 1] == 'random' ? 'yarn' : modes[d - 1]: 420 + (d * 97) % 300},
      ));
    }

    // 首页 → 选老鼠 → 开始
    await clip(t, 's02_home', () async {
      await run(t, 2.6);
      await openMode(t, '老鼠', minutes: '5 分钟', recordNav: true);
      await run(t, 0.5);
    });

    await clip(t, 's03_mouse', () async {
      await run(t, 7.0, each: (f) async {
        if (f > 30 && f % 9 == 0) await paw(t, spread: 20);
      });
    });
    await holdLock(t);
    await settleHome(t);

    await openMode(t, '游鱼');
    await run(t, 0.8);
    await clip(t, 's04_fish', () async {
      await run(t, 5.0, each: (f) async {
        if (f % 11 == 0) await paw(t, spread: 40, missRate: 0.3);
      });
    });
    await holdLock(t);
    await settleHome(t);

    await openMode(t, '激光点');
    await run(t, 1.0);
    await clip(t, 's05_laser', () async {
      await run(t, 7.5, each: (f) async {
        if (f % 7 == 0) await paw(t, spread: 18, missRate: 0.1);
      });
    });
    await holdLock(t);
    await settleHome(t);

    for (final (name, id, pre, len) in [('虫子', 's06_bug', 0.8, 3.0), ('蝴蝶', 's07_butterfly', 1.0, 3.0), ('小鸟', 's08_bird', 3.5, 4.5)]) {
      await openMode(t, name);
      await run(t, pre);
      await clip(t, id, () async {
        await run(t, len, each: (f) async {
          if (f % 13 == 0) await paw(t, spread: 35, missRate: 0.2);
        });
      });
      await holdLock(t);
      await settleHome(t);
    }

    // 逗猫棒：先自动甩，再由主人按住拖动
    await openMode(t, '逗猫棒', remote: true);
    await run(t, 1.0);
    await clip(t, 's09_feather', () async {
      await run(t, 2.0, each: (f) async {
        if (f % 15 == 0) await paw(t, spread: 25, missRate: 0.1);
      });
      final c = Offset(640, 260);
      final g = await t.startGesture(c);
      await run(t, 0.35);
      await run(t, 3.0, each: (f) async {
        final a = f / 30 * 2.4;
        await g.moveTo(c + Offset(cos(a) * 380, sin(a * 1.7) * 120));
      });
      await g.up();
    });
    await holdLock(t);
    await settleHome(t);

    await openMode(t, '毛线球');
    await run(t, 0.8);
    await clip(t, 's10_yarn', () async {
      await run(t, 5.0, each: (f) async {
        if (f % 10 == 0) await paw(t, spread: 25, missRate: 0.05);
      });
    });
    // 长按锁退出（录下进度圈）
    await clip(t, 's11_lock', () async {
      await run(t, 0.6, each: (f) async {
        if (f % 6 == 0) await paw(t, missRate: 0.6);
      });
      await holdLock(t, seconds: 2.4);
      await run(t, 1.2);
    });
    expect(find.byType(GameScreen), findsNothing);

    // 时间到 → 休息面板
    await openMode(t, '老鼠', minutes: '3 分钟');
    for (var i = 0; i < 176; i++) {
      if (i % 3 == 0) await paw(t, spread: 20);
      await t.pump(const Duration(seconds: 1));
    }
    await clip(t, 's12_rest', () async {
      await run(t, 6.5);
    });
    expect(find.text('本局结束'), findsOneWidget);
    final g = await t.startGesture(t.getCenter(find.text('退出')));
    await run(t, 1.3);
    await g.up();
    await settleHome(t);

    await clip(t, 's13_stats', () async {
      await run(t, 0.5);
      await t.tap(find.byTooltip('统计'));
      await run(t, 2.4);
      await t.tap(find.widgetWithText(ChoiceChip, '抓到'));
      await run(t, 2.0);
    });
    await t.pageBack();
    await run(t, 0.6);

    await clip(t, 's14_settings', () async {
      await t.tap(find.byTooltip('设置'));
      await run(t, 2.2);
      await t.tap(find.text('自适应'));
      await run(t, 0.8);
      await t.tap(find.text('声音与反馈'));
      await run(t, 2.0);
    });

    // 手绘画风：设置里切换 → 回首页看封面 → 进游戏
    await clip(t, 's14b_sketch', () async {
      await t.tap(find.text('猎物'));
      await run(t, 0.8);
      await t.tap(find.text('手绘'));
      // 图片解码需要真实异步时间；边等边录进度条
      for (var i = 0; i < 100 && services.images.root != ArtStyle.sketch.root; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
        await t.pump(const Duration(milliseconds: 33));
        if (rec != null) await rec!.capture();
      }
      for (var i = 0; i < 6; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
        await t.pump(const Duration(milliseconds: 16));
      }
      await run(t, 0.8);
      await t.pageBack();
      for (var i = 0; i < 8; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 80)));
        await t.pump(const Duration(milliseconds: 16));
      }
      await run(t, 1.2);
      await openMode(t, '游鱼', recordNav: true);
      await run(t, 3.5, each: (f) async {
        if (f % 11 == 0) await paw(t, spread: 40, missRate: 0.3);
      });
    });
    await holdLock(t);
    await settleHome(t);
  });

  testWidgets('phone', (t) async {
    t.view.physicalSize = const Size(500, 1080); // 400x864 dp 手机
    t.view.devicePixelRatio = 1.25;
    addTearDown(t.view.reset);
    await boot(t);
    await clip(t, 's15_phone', () async {
      await run(t, 1.6);
      await openMode(t, '老鼠', recordNav: true);
      await run(t, 3.0, each: (f) async {
        if (f > 20 && f % 10 == 0) await paw(t, spread: 20);
      });
    });
    await holdLock(t);
    await run(t, 5.0); // 让游戏页的提示计时器走完，避免 pending timer
  });
}
