import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miaoqu/core/services.dart';
import 'package:miaoqu/game/game_screen.dart';
import 'package:miaoqu/main.dart';
import 'package:miaoqu/ui/home_screen.dart';
import 'package:miaoqu/ui/settings_screen.dart';
import 'package:miaoqu/ui/stats_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> boot(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MiaoquApp());
  // 素材解码需要真实异步
  for (var i = 0; i < 60 && find.byType(HomeScreen).evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
  expect(find.byType(HomeScreen), findsOneWidget);
}

Future<void> dismissTips(WidgetTester tester) async {
  if (find.text('知道了').evaluate().isNotEmpty) {
    await tester.tap(find.text('不再显示'));
    await tester.pumpAndSettle();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    services.audioEnabled = false; // 测试环境没有原生音频插件
  });

  testWidgets('tablet landscape: play a session, record stats, open settings/stats', (tester) async {
    await boot(tester, const Size(2560, 1600)); // 1280x800 dp 平板
    await dismissTips(tester);

    expect(find.text('老鼠'), findsWidgets);
    expect(find.text('最爱玩法'), findsOneWidget); // 宽屏侧栏

    await tester.tap(find.widgetWithText(Card, '老鼠'));
    await tester.pumpAndSettle();
    expect(find.byType(StartSheet), findsOneWidget);
    await tester.tap(find.text('3 分钟'));
    await tester.pump();
    await tester.tap(find.text('开始'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(GameScreen), findsOneWidget);

    // 模拟猫拍屏幕
    for (var i = 0; i < 40; i++) {
      await tester.tapAt(Offset(100.0 + i * 25, 300.0 + (i % 5) * 60));
      await tester.pump(const Duration(milliseconds: 250));
    }
    // 返回键不应退出
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    await nav.maybePop();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(GameScreen), findsOneWidget);
    expect(find.text('长按左上角的锁 2 秒退出'), findsOneWidget);

    // 时间到 → 休息面板
    for (var i = 0; i < 190; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('本局结束'), findsOneWidget);

    // 长按「退出」1 秒
    final g = await tester.startGesture(tester.getCenter(find.text('退出')));
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(find.byType(GameScreen), findsNothing);

    final recs = services.stats.recordsOf(services.stats.currentCatId).toList();
    expect(recs, isNotEmpty);
    expect(recs.last.paws, greaterThan(0));
    expect(recs.last.seconds, greaterThanOrEqualTo(180));

    await tester.tap(find.byTooltip('统计'));
    await tester.pumpAndSettle();
    expect(find.byType(StatsScreen), findsOneWidget);
    expect(find.text('最近 20 局'), findsOneWidget);
    await tester.tap(find.text('30 天'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    await tester.tap(find.text('声音与反馈'));
    await tester.pumpAndSettle();
    expect(find.text('音量'), findsOneWidget);
  });

  testWidgets('phone portrait: random mode and lock exit', (tester) async {
    await boot(tester, const Size(1080, 2340));
    await dismissTips(tester);
    expect(find.text('最爱玩法'), findsNothing); // 窄屏无侧栏
    await tester.tap(find.text('随机轮播'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始'));
    await tester.pump(const Duration(milliseconds: 500));
    for (var i = 0; i < 20; i++) {
      await tester.tapAt(Offset(200, 400.0 + i * 20));
      await tester.pump(const Duration(milliseconds: 200));
    }
    // 短按锁不退出
    await tester.tap(find.byIcon(Icons.lock_outline));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(GameScreen), findsOneWidget);
    // 长按 2 秒退出
    final g = await tester.startGesture(tester.getCenter(find.byIcon(Icons.lock_outline)));
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(find.byType(GameScreen), findsNothing);
  });
}
