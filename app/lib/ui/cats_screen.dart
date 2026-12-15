import 'package:flutter/material.dart';

import '../core/services.dart';
import '../core/stats.dart';
import 'widgets.dart';

class CatsScreen extends StatelessWidget {
  const CatsScreen({super.key});

  Future<void> _add(BuildContext context) async {
    final name = await textInputDialog(context, '添加猫咪', hint: '名字');
    if (name == null) return;
    final c = services.stats.addCat(name);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已添加「${c.name}」并切换')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: services.stats,
      builder: (context, _) {
        final st = services.stats;
        return Scaffold(
          appBar: AppBar(title: const Text('猫咪档案')),
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: const Color(0xFF111111),
            foregroundColor: Colors.white,
            onPressed: () => _add(context),
            icon: const Icon(Icons.add),
            label: const Text('添加猫咪'),
          ),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
                    child: Text('选中的猫会记录游戏数据。', style: TextStyle(color: Color(0xFF888888))),
                  ),
                  for (final c in st.cats)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _CatCard(cat: c, selected: c.id == st.currentCatId),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CatCard extends StatelessWidget {
  final CatProfile cat;
  final bool selected;
  const _CatCard({required this.cat, required this.selected});

  @override
  Widget build(BuildContext context) {
    final st = services.stats;
    final week = st.lastDays(cat.id, 7).fold<int>(0, (a, d) => a + d.seconds);
    final count = st.recordsOf(cat.id).length;
    return Pressable(
      onTap: () => st.selectCat(cat.id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? const Color(0xFF111111) : const Color(0xFFE6E6E6), width: selected ? 2 : 1),
        ),
        child: Row(children: [
          CatAvatar(cat: cat, size: 48),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(cat.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                if (selected) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(6)),
                    child: const Text('当前', style: TextStyle(color: Colors.white, fontSize: 11)),
                  ),
                ],
              ]),
              const SizedBox(height: 4),
              Text('近 7 天 ${fmtDuration(week)} · 共 $count 局', style: const TextStyle(color: Color(0xFF888888), fontSize: 13)),
              const SizedBox(height: 10),
              Row(children: [
                for (var i = 0; i < StatsStore.catColors.length; i++)
                  GestureDetector(
                    onTap: () => st.setCatColor(cat.id, i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      margin: const EdgeInsets.only(right: 8),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: Color(StatsStore.catColors[i]),
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: cat.colorIndex == i ? const Color(0xFF111111) : const Color(0xFFDDDDDD),
                            width: cat.colorIndex == i ? 2.5 : 1),
                      ),
                    ),
                  ),
              ]),
            ]),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            color: Colors.white,
            onSelected: (v) async {
              if (v == 'rename') {
                final n = await textInputDialog(context, '改名', initial: cat.name);
                if (n != null) st.renameCat(cat.id, n);
              } else if (v == 'delete') {
                if (st.cats.length <= 1) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('至少保留一只猫')));
                  return;
                }
                if (await confirmDialog(context, '删除「${cat.name}」', '该猫的全部游戏记录会一起删除，无法恢复。', ok: '删除', danger: true)) {
                  st.deleteCat(cat.id);
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('改名')),
              PopupMenuItem(value: 'delete', child: Text('删除', style: TextStyle(color: Color(0xFFB00020)))),
            ],
          ),
        ]),
      ),
    );
  }
}
