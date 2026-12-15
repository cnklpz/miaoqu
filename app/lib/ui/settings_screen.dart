import 'package:flutter/material.dart';

import '../core/services.dart';
import '../core/settings.dart';
import '../core/updater.dart';
import 'theme.dart';
import 'update_dialog.dart';
import 'widgets.dart';

class _Group {
  final String title;
  final IconData icon;
  final List<Widget> Function(BuildContext, AppSettings) build;
  const _Group(this.title, this.icon, this.build);
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _selected = 0;

  Future<void> _switchArt(BuildContext context, ArtStyle style) async {
    if (style == services.settings.artStyle) return;
    final progress = ValueNotifier<double>(0);
    final nav = Navigator.of(context);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text('切换到${style.label}画风'),
          content: ValueListenableBuilder<double>(
            valueListenable: progress,
            builder: (_, p, _) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              LinearProgressIndicator(value: p),
              const SizedBox(height: 10),
              Text('加载图片 ${(p * 100).round()}%', style: const TextStyle(color: Color(0xFF777777), fontSize: 13)),
            ]),
          ),
        ),
      ),
    );
    try {
      await services.switchArt(style, progress: progress);
    } finally {
      nav.pop();
      Future.delayed(const Duration(milliseconds: 400), progress.dispose);
    }
  }

  late final List<_Group> _groups = [
    _Group('猎物', Icons.pets, (c, s) => [
          _Row(
            title: '画风',
            sub: '游戏里的猎物、背景和首页封面一起切换',
            child: SegmentedButton<ArtStyle>(
              showSelectedIcon: false,
              segments: [for (final v in ArtStyle.values) ButtonSegment(value: v, label: Text(v.label))],
              selected: {s.artStyle},
              onSelectionChanged: (v) => _switchArt(c, v.first),
            ),
          ),
          _Row(
            title: '速度',
            sub: s.speed == SpeedLevel.adaptive ? '按猫的命中率自动加快或放慢' : null,
            child: SegmentedButton<SpeedLevel>(
              showSelectedIcon: false,
              segments: [for (final v in SpeedLevel.values) ButtonSegment(value: v, label: Text(v.label))],
              selected: {s.speed},
              onSelectionChanged: (v) => s.update((x) => x.speed = v.first),
            ),
          ),
          _SliderRow(
            title: '数量',
            valueLabel: '${s.preyCount}',
            value: s.preyCount.toDouble(),
            min: 1,
            max: 6,
            divisions: 5,
            onChanged: (v) => s.update((x) => x.preyCount = v.round()),
          ),
          _SliderRow(
            title: '大小',
            sub: '按实际厘米换算，手机和平板上一样大',
            valueLabel: '${(s.preyScale * 100).round()}%',
            value: s.preyScale,
            min: 0.6,
            max: 1.6,
            divisions: 10,
            onChanged: (v) => s.update((x) => x.preyScale = v),
          ),
        ]),
    _Group('声音与反馈', Icons.volume_up_outlined, (c, s) => [
          _SwitchRow(title: '音效', value: s.sound, onChanged: (v) => s.update((x) => x.sound = v)),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: s.sound ? 1 : 0.4,
            child: IgnorePointer(
              ignoring: !s.sound,
              child: _SliderRow(
                title: '音量',
                valueLabel: '${(s.volume * 100).round()}%',
                value: s.volume,
                min: 0,
                max: 1,
                divisions: 10,
                onChanged: (v) => s.update((x) => x.volume = v),
                onChangeEnd: (_) => services.sound.play('squeak', gain: 1, minGapMs: 0),
              ),
            ),
          ),
          _SwitchRow(title: '振动', sub: '命中和抓到时振动', value: s.vibration, onChanged: (v) => s.update((x) => x.vibration = v)),
          _SwitchRow(title: '爪印', sub: '每次拍击留下淡出的爪印', value: s.pawPrints, onChanged: (v) => s.update((x) => x.pawPrints = v)),
          _SwitchRow(title: '拖尾', sub: '激光点的拖影、毛线球拖出的线', value: s.trails, onChanged: (v) => s.update((x) => x.trails = v)),
        ]),
    _Group('玩法', Icons.sports_esports_outlined, (c, s) => [
          _Row(
            title: '激光颜色',
            sub: '猫对蓝、绿更敏感，对红色分辨较差',
            child: SegmentedButton<LaserColor>(
              showSelectedIcon: false,
              segments: [
                for (final v in LaserColor.values)
                  ButtonSegment(
                    value: v,
                    label: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 10, height: 10, decoration: BoxDecoration(color: Color(v.argb), shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                      Text(v.label),
                    ]),
                  ),
              ],
              selected: {s.laserColor},
              onSelectionChanged: (v) => s.update((x) => x.laserColor = v.first),
            ),
          ),
          _Row(
            title: '默认时长',
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in sessionMinuteOptions)
                ChoiceChip(
                  label: Text(sessionLabel(m)),
                  selected: s.sessionMinutes == m,
                  labelStyle: TextStyle(color: s.sessionMinutes == m ? Colors.white : const Color(0xFF111111)),
                  onSelected: (_) => s.update((x) => x.sessionMinutes = m),
                ),
            ]),
          ),
          _SliderRow(
            title: '随机轮播间隔',
            valueLabel: '${s.rotateSeconds} 秒',
            value: s.rotateSeconds.toDouble(),
            min: 30,
            max: 300,
            divisions: 9,
            onChanged: (v) => s.update((x) => x.rotateSeconds = v.round()),
          ),
        ]),
    _Group('防误触', Icons.lock_outline, (c, s) => [
          _SwitchRow(
            title: '退出需长按 2 秒',
            sub: '关闭后点一下锁就退出，猫可能误触',
            value: s.exitNeedsHold,
            onChanged: (v) => s.update((x) => x.exitNeedsHold = v),
          ),
          _SwitchRow(title: '首页显示使用提示', value: s.showTips, onChanged: (v) => s.update((x) => x.showTips = v)),
        ]),
    _Group('其他', Icons.info_outline, (c, s) => [
          _Row(
            title: '素材',
            sub: services.images.missing.isEmpty ? '全部图片已加载' : '缺少 ${services.images.missing.length} 张图片，已用矢量图代替',
            child: const SizedBox.shrink(),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.restart_alt),
                label: const Text('恢复默认设置'),
                onPressed: () async {
                  if (await confirmDialog(c, '恢复默认设置', '猫咪档案和游戏记录不受影响。')) {
                    s.resetDefaults();
                    if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('已恢复默认设置')));
                  }
                },
              ),
            ),
          ),
          const _UpdateRow(),
        ]),
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: services.settings,
      builder: (context, _) {
        final s = services.settings;
        final wide = isWide(context);
        return Scaffold(
          appBar: AppBar(title: const Text('设置')),
          body: SafeArea(
            top: false,
            child: wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(
                      width: 240,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
                        children: [
                          for (final (i, g) in _groups.indexed)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Material(
                                color: _selected == i ? const Color(0xFF111111) : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () => setState(() => _selected = i),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                                    child: Row(children: [
                                      Icon(g.icon, size: 20, color: _selected == i ? Colors.white : const Color(0xFF444444)),
                                      const SizedBox(width: 12),
                                      Text(g.title,
                                          style: TextStyle(
                                              color: _selected == i ? Colors.white : const Color(0xFF111111),
                                              fontWeight: FontWeight.w600)),
                                    ]),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        transitionBuilder: (c, a) => FadeTransition(
                            opacity: a,
                            child: SlideTransition(
                                position: Tween(begin: const Offset(0.02, 0), end: Offset.zero).animate(a), child: c)),
                        child: ListView(
                          key: ValueKey(_selected),
                          padding: const EdgeInsets.fromLTRB(8, 8, 24, 24),
                          children: [
                            Align(
                              alignment: Alignment.topLeft,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 720),
                                child: _GroupCard(group: _groups[_selected], s: s),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ])
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: [
                      for (final g in _groups) ...[
                        SectionTitle(g.title),
                        _GroupCard(group: g, s: s),
                        const SizedBox(height: 16),
                      ],
                    ],
                  ),
          ),
        );
      },
    );
  }
}

class _GroupCard extends StatelessWidget {
  final _Group group;
  final AppSettings s;
  const _GroupCard({required this.group, required this.s});

  @override
  Widget build(BuildContext context) {
    final items = group.build(context, s);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, w) in items.indexed) ...[
            if (i > 0) const Divider(),
            w,
          ],
        ]),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String title;
  final String? sub;
  final Widget child;
  const _Row({required this.title, this.sub, required this.child});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(sub!, style: const TextStyle(color: Color(0xFF888888), fontSize: 12.5)),
          ],
          if (child is! SizedBox) ...[const SizedBox(height: 10), child],
        ]),
      );
}

class _SwitchRow extends StatelessWidget {
  final String title;
  final String? sub;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _SwitchRow({required this.title, this.sub, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                if (sub != null) ...[
                  const SizedBox(height: 2),
                  Text(sub!, style: const TextStyle(color: Color(0xFF888888), fontSize: 12.5)),
                ],
              ]),
            ),
            Switch(value: value, onChanged: onChanged),
          ]),
        ),
      );
}

class _SliderRow extends StatelessWidget {
  final String title;
  final String? sub;
  final String valueLabel;
  final double value, min, max;
  final int divisions;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;
  const _SliderRow({
    required this.title,
    this.sub,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
    this.onChangeEnd,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15))),
            Text(valueLabel, style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
          if (sub != null) Text(sub!, style: const TextStyle(color: Color(0xFF888888), fontSize: 12.5)),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            label: valueLabel,
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
        ]),
      );
}

class _UpdateRow extends StatelessWidget {
  const _UpdateRow();

  @override
  Widget build(BuildContext context) {
    final up = services.updater;
    if (!Updater.enabled) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          const Expanded(child: Text('版本', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15))),
          Text(up.currentVersion, style: const TextStyle(color: Color(0xFF888888))),
        ]),
      );
    }
    return ListenableBuilder(
      listenable: up,
      builder: (context, _) {
        final checking = up.state == UpdateState.checking;
        final sub = up.hasUpdate
            ? '当前 ${up.currentVersion}，GitHub 上有新版本 ${up.latest!.version}'
            : '当前 ${up.currentVersion} · 从 GitHub Releases 获取更新';
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('版本与更新', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                const SizedBox(height: 2),
                Text(sub, style: const TextStyle(color: Color(0xFF888888), fontSize: 12.5)),
              ]),
            ),
            const SizedBox(width: 12),
            OutlinedButton(
              onPressed: checking
                  ? null
                  : () => up.hasUpdate ? showUpdateDialog(context, up.latest!) : checkForUpdateInteractive(context),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 150),
                child: checking
                    ? const SizedBox(key: ValueKey(1), width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(up.hasUpdate ? '查看新版本' : '检查更新', key: const ValueKey(2)),
              ),
            ),
          ]),
        );
      },
    );
  }
}
