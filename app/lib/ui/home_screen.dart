import 'package:flutter/material.dart';

import '../core/catalog.dart';
import '../core/services.dart';
import '../core/settings.dart';
import '../game/game_screen.dart';
import 'cats_screen.dart';
import 'settings_screen.dart';
import 'stats_screen.dart';
import 'theme.dart';
import 'update_dialog.dart';
import 'widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (services.settings.showTips) await _showTips();
      if (!services.audioEnabled) return; // 测试/录制环境不联网
      final r = await services.updater.check(auto: true);
      if (r != null && mounted) await showUpdateDialog(context, r);
    });
  }

  Future<void> _showTips() async {
    await showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('开始前'),
        content: const SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          _TipRow(Icons.tablet_android, '平板平放在地上或桌上，屏幕朝上。'),
          _TipRow(Icons.brightness_6_outlined, '把亮度调高，猫更容易注意到。'),
          _TipRow(Icons.shield_outlined, '建议贴钢化膜，猫爪会划屏幕。'),
          _TipRow(Icons.lock_outline, '游戏中长按左上角的锁 2 秒退出。'),
          _TipRow(Icons.timer_outlined, '每局建议 5–10 分钟，结束后给猫一点零食。'),
          _TipRow(Icons.push_pin_outlined, '可在系统设置里开启「屏幕固定」，防止猫爪划出应用。'),
        ])),
        actions: [
          TextButton(
            onPressed: () {
              services.settings.update((s) => s.showTips = false);
              Navigator.pop(c);
            },
            child: const Text('不再显示', style: TextStyle(color: Color(0xFF666666))),
          ),
          FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
              onPressed: () => Navigator.pop(c),
              child: const Text('知道了')),
        ],
      ),
    );
  }

  void _openStart(String modeId) {
    services.sound.play('ui_tap', gain: 0.4);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => StartSheet(modeId: modeId, onStart: _startGame),
    );
  }

  Future<void> _startGame(GameArgs args) async {
    Navigator.of(context).pop(); // 关闭面板
    await Navigator.of(context).push(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 400),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (_, _, _) => GameScreen(args: args),
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    ));
    if (mounted) setState(() {});
  }

  void _push(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([services.stats, services.settings, services.updater]),
      builder: (context, _) {
        final wide = isWide(context);
        return Scaffold(
          appBar: AppBar(
            title: const Text('逗猫神器'),
            actions: [
              _CatChip(onTap: () => _push(const CatsScreen())),
              IconButton(tooltip: '统计', onPressed: () => _push(const StatsScreen()), icon: const Icon(Icons.bar_chart_rounded)),
              IconButton(
                tooltip: '设置',
                onPressed: () => _push(const SettingsScreen()),
                icon: Badge(
                  isLabelVisible: services.updater.hasUpdate,
                  backgroundColor: const Color(0xFFB00020),
                  smallSize: 8,
                  child: const Icon(Icons.tune_rounded),
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            top: false,
            child: wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(
                      width: 320,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 8, 8, 24),
                        child: _SidePanel(onRandom: () => _openStart(randomModeId)),
                      ),
                    ),
                    Expanded(child: _ModeGrid(onTap: _openStart, padding: const EdgeInsets.fromLTRB(12, 8, 20, 24))),
                  ])
                : CustomScrollView(slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      sliver: SliverToBoxAdapter(child: _SidePanel(onRandom: () => _openStart(randomModeId), compact: true)),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      sliver: _ModeGrid.sliver(context, _openStart),
                    ),
                  ]),
          ),
        );
      },
    );
  }
}

class _TipRow extends StatelessWidget {
  final IconData icon;
  final String text;
  const _TipRow(this.icon, this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(height: 1.4))),
        ]),
      );
}

class _CatChip extends StatelessWidget {
  final VoidCallback onTap;
  const _CatChip({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cat = services.stats.currentCat;
    return Pressable(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 4),
        padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE0E0E0))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          CatAvatar(cat: cat, size: 28),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 110),
            child: Text(cat.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          const Icon(Icons.expand_more, size: 18),
        ]),
      ),
    );
  }
}

class _SidePanel extends StatelessWidget {
  final VoidCallback onRandom;
  final bool compact;
  const _SidePanel({required this.onRandom, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final st = services.stats;
    final today = st.today(st.currentCatId);
    final week = st.lastDays(st.currentCatId, 7);
    final weekSec = week.fold<int>(0, (a, d) => a + d.seconds);
    final rate = (today.hitRate * 100).round();

    final summary = Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text('今天 · ${st.currentCat.name}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 8),
            Text('近 7 天 ${fmtDuration(weekSec)}', style: const TextStyle(color: Color(0xFF888888), fontSize: 12)),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: StatTile(label: '游戏时长', value: fmtDuration(today.seconds))),
            Expanded(child: StatTile(label: '拍击', value: '${today.paws}')),
            Expanded(child: StatTile(label: '抓到', value: '${today.catches}')),
            if (!compact || MediaQuery.sizeOf(context).width > 420) Expanded(child: StatTile(label: '命中率', value: '$rate%')),
          ]),
        ]),
      ),
    );

    final random = Pressable(
      onTap: onRandom,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          const Icon(Icons.shuffle_rounded, color: Colors.white, size: 26),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('随机轮播', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text('每 ${services.settings.rotateSeconds} 秒换一种玩法',
                  style: const TextStyle(color: Color(0xFFBBBBBB), fontSize: 13)),
            ]),
          ),
          const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 30),
        ]),
      ),
    );

    if (compact) {
      return Column(children: [summary, const SizedBox(height: 12), random]);
    }

    final pref = st.modePreference(st.currentCatId).take(3).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      summary,
      const SizedBox(height: 12),
      random,
      const SizedBox(height: 20),
      const SectionTitle('最爱玩法'),
      if (pref.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Text('玩过几局后显示', style: TextStyle(color: Color(0xFF999999))),
        )
      else
        ...pref.indexed.map((e) {
          final (i, (id, sec, _)) = e;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
            child: Row(children: [
              SizedBox(width: 22, child: Text('${i + 1}', style: const TextStyle(fontWeight: FontWeight.w700))),
              Expanded(child: Text(modeById(id)?.name ?? id)),
              Text(fmtDuration(sec), style: const TextStyle(color: Color(0xFF888888))),
            ]),
          );
        }),
      const SizedBox(height: 20),
      const SectionTitle('当前参数'),
      _ParamLine('速度', services.settings.speed.label),
      _ParamLine('猎物数量', '${services.settings.preyCount}'),
      _ParamLine('猎物大小', '${(services.settings.preyScale * 100).round()}%'),
      _ParamLine('音效', services.settings.sound ? '开 · ${(services.settings.volume * 100).round()}%' : '关'),
    ]);
  }
}

class _ParamLine extends StatelessWidget {
  final String k, v;
  const _ParamLine(this.k, this.v);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        child: Row(children: [
          Expanded(child: Text(k, style: const TextStyle(color: Color(0xFF666666)))),
          Text(v, style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      );
}

class _ModeGrid extends StatelessWidget {
  final void Function(String) onTap;
  final EdgeInsets padding;
  const _ModeGrid({required this.onTap, required this.padding});

  static int columnsFor(double width) => width < 600 ? 2 : (width < 900 ? 3 : 4);

  /// 卡片高度 = 4:3 封面 + 文字区。文字区按系统字号缩放计算，
  /// 用户调大字体时卡片跟着变高，介绍文字不会被截掉半行。
  static double cardExtent(BuildContext context, double gridWidth, int cols, double spacing) {
    final cardW = (gridWidth - spacing * (cols - 1)) / cols;
    final ts = MediaQuery.textScalerOf(context);
    final text = ts.scale(16) * 1.45 + 4 + ts.scale(12.5) * 1.35 * 2;
    return cardW * 3 / 4 + 10 + text + 14;
  }

  static Widget sliver(BuildContext context, void Function(String) onTap) {
    final cols = columnsFor(MediaQuery.sizeOf(context).width);
    return SliverLayoutBuilder(builder: (context, c) {
      return SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            mainAxisExtent: cardExtent(context, c.crossAxisExtent, cols, 12)),
        delegate: SliverChildBuilderDelegate(
          (c, i) => _ModeCard(info: modeCatalog[i], onTap: () => onTap(modeCatalog[i].id), index: i),
          childCount: modeCatalog.length,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth < 560 ? 2 : (c.maxWidth < 860 ? 3 : 4);
      return GridView.builder(
        padding: padding,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            mainAxisExtent: cardExtent(context, c.maxWidth - padding.horizontal, cols, 14)),
        itemCount: modeCatalog.length,
        itemBuilder: (c, i) => _ModeCard(info: modeCatalog[i], onTap: () => onTap(modeCatalog[i].id), index: i),
      );
    });
  }
}

class _ModeCard extends StatelessWidget {
  final ModeInfo info;
  final VoidCallback onTap;
  final int index;
  const _ModeCard({required this.info, required this.onTap, required this.index});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 300 + index * 50),
      curve: Curves.easeOutCubic,
      builder: (c, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 16 * (1 - v)), child: child)),
      child: Pressable(
        onTap: onTap,
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AspectRatio(
              aspectRatio: 4 / 3,
              child: Image.asset(
                '${services.imageRoot}/${info.cover}',
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: const Color(0xFFF2F2F2),
                  child: const Icon(Icons.pets, size: 40, color: Color(0xFFBBBBBB)),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                        child: Text(info.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.45))),
                    if (info.supportsRemote)
                      const Tooltip(message: '支持主人遥控', child: Icon(Icons.open_with_rounded, size: 16, color: Color(0xFF888888))),
                  ]),
                  const SizedBox(height: 4),
                  Text(info.desc,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF777777), height: 1.35)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// 开局面板：时长、遥控。
class StartSheet extends StatefulWidget {
  final String modeId;
  final void Function(GameArgs) onStart;
  const StartSheet({super.key, required this.modeId, required this.onStart});

  @override
  State<StartSheet> createState() => _StartSheetState();
}

class _StartSheetState extends State<StartSheet> {
  late int _minutes = services.settings.sessionMinutes;
  bool _remote = false;
  bool _starting = false;

  @override
  Widget build(BuildContext context) {
    final info = modeById(widget.modeId);
    final title = info?.name ?? '随机轮播';
    final desc = info?.desc ?? '8 种玩法自动切换，每 ${services.settings.rotateSeconds} 秒一次';
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            if (info != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset('${services.imageRoot}/${info.cover}', width: 72, height: 54, fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox(width: 72, height: 54)),
              )
            else
              Container(
                width: 72,
                height: 54,
                decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.shuffle_rounded, color: Colors.white),
              ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(desc, style: const TextStyle(color: Color(0xFF777777), fontSize: 13)),
              ]),
            ),
          ]),
          const SizedBox(height: 22),
          const Text('时长', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in sessionMinuteOptions)
              ChoiceChip(
                label: Text(sessionLabel(m)),
                selected: _minutes == m,
                labelStyle: TextStyle(color: _minutes == m ? Colors.white : const Color(0xFF111111)),
                onSelected: (_) => setState(() => _minutes = m),
              ),
          ]),
          if (info?.supportsRemote ?? false) ...[
            const SizedBox(height: 14),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('主人遥控', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('按住屏幕 0.25 秒后拖动，猎物跟着手指走；快速点击仍算猫的拍击'),
              value: _remote,
              onChanged: (v) => setState(() => _remote = v),
            ),
          ],
          const SizedBox(height: 8),
          Text('猫：${services.stats.currentCat.name} · 速度 ${services.settings.speed.label} · 数量 ${services.settings.preyCount}',
              style: const TextStyle(color: Color(0xFF999999), fontSize: 12)),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _starting
                ? null
                : () {
                    setState(() => _starting = true);
                    services.settings.update((s) => s.sessionMinutes = _minutes);
                    widget.onStart(GameArgs(modeId: widget.modeId, remote: _remote, minutes: _minutes));
                  },
            icon: _starting
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.play_arrow_rounded),
            label: const Text('开始'),
          ),
        ]),
      ),
    );
  }
}
