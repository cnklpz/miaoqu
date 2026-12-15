import 'package:flutter/material.dart';

import '../core/stats.dart';

/// 按下时缩小的可点击容器。
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  const Pressable({super.key, required this.child, this.onTap, this.scale = 0.97});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: _down ? 0.85 : 1,
          duration: const Duration(milliseconds: 110),
          child: widget.child,
        ),
      ),
    );
  }
}

class CatAvatar extends StatelessWidget {
  final CatProfile cat;
  final double size;
  const CatAvatar({super.key, required this.cat, this.size = 32});

  @override
  Widget build(BuildContext context) {
    final bg = Color(StatsStore.catColors[cat.colorIndex % StatsStore.catColors.length]);
    final fg = bg.computeLuminance() > 0.5 ? Colors.black : Colors.white;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle, border: Border.all(color: const Color(0xFFD6D6D6))),
      child: Text(
        cat.name.isEmpty ? '猫' : cat.name.characters.first,
        style: TextStyle(color: fg, fontSize: size * 0.45, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
        child: Row(children: [
          Expanded(child: Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF111111)))),
          ?trailing,
        ]),
      );
}

/// 数字带过渡动画的统计块。
class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final String? sub;
  const StatTile({super.key, required this.label, required this.value, this.sub});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        transitionBuilder: (c, a) => FadeTransition(
            opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, 0.3), end: Offset.zero).animate(a), child: c)),
        child: FittedBox(
          key: ValueKey(value),
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value,
              maxLines: 1,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
        ),
      ),
      const SizedBox(height: 2),
      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Color(0xFF777777))),
      if (sub != null) Text(sub!, style: const TextStyle(fontSize: 11, color: Color(0xFF999999))),
    ]);
  }
}

String fmtDuration(int seconds) {
  if (seconds < 60) return '$seconds 秒';
  final m = seconds ~/ 60;
  if (m < 60) return '$m 分';
  return '${m ~/ 60} 时 ${m % 60} 分';
}

Future<bool> confirmDialog(BuildContext context, String title, String body, {String ok = '确定', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('取消', style: TextStyle(color: Color(0xFF666666)))),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: const Color(0xFFB00020), minimumSize: const Size(0, 40)) : FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () => Navigator.pop(c, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return r ?? false;
}

Future<String?> textInputDialog(BuildContext context, String title, {String initial = '', String hint = ''}) async {
  final ctrl = TextEditingController(text: initial);
  try {
    return await _textInput(context, title, ctrl, hint);
  } finally {
    // 等对话框退场动画结束再释放，避免动画期间 TextField 访问已释放的控制器
    Future.delayed(const Duration(milliseconds: 400), ctrl.dispose);
  }
}

Future<String?> _textInput(BuildContext context, String title, TextEditingController ctrl, String hint) {
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLength: 12,
        decoration: InputDecoration(hintText: hint, border: const OutlineInputBorder()),
        onSubmitted: (v) => Navigator.pop(c, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('取消', style: TextStyle(color: Color(0xFF666666)))),
        FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: () => Navigator.pop(c, ctrl.text),
            child: const Text('保存')),
      ],
    ),
  );
}
