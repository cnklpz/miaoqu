import 'dart:math';

import 'package:flutter/material.dart';

import '../core/catalog.dart';
import '../core/services.dart';
import '../core/stats.dart';
import 'theme.dart';
import 'widgets.dart';

enum _Metric { minutes, paws, catches }

extension on _Metric {
  String get label => switch (this) { _Metric.minutes => '时长', _Metric.paws => '拍击', _Metric.catches => '抓到' };
  double of(DaySummary d) => switch (this) {
        _Metric.minutes => d.seconds / 60,
        _Metric.paws => d.paws.toDouble(),
        _Metric.catches => d.catches.toDouble(),
      };
  String fmt(double v) => switch (this) { _Metric.minutes => '${v.round()} 分', _ => '${v.round()}' };
}

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  _Metric _metric = _Metric.minutes;
  int _range = 7;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: services.stats,
      builder: (context, _) {
        final st = services.stats;
        final catId = st.currentCatId;
        final days = st.lastDays(catId, _range);
        final today = days.last;
        final total = DaySummary(today.day);
        for (final d in days) {
          total.seconds += d.seconds;
          total.paws += d.paws;
          total.hits += d.hits;
          total.catches += d.catches;
          total.sessions += d.sessions;
        }
        final wide = isWide(context);

        final summary = Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('今天', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: StatTile(label: '时长', value: fmtDuration(today.seconds))),
                Expanded(child: StatTile(label: '拍击', value: '${today.paws}')),
                Expanded(child: StatTile(label: '抓到', value: '${today.catches}')),
                Expanded(child: StatTile(label: '命中率', value: '${(today.hitRate * 100).round()}%')),
              ]),
              const Divider(height: 32),
              Text('近 $_range 天', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: StatTile(label: '时长', value: fmtDuration(total.seconds))),
                Expanded(child: StatTile(label: '局数', value: '${total.sessions}')),
                Expanded(child: StatTile(label: '抓到', value: '${total.catches}')),
                Expanded(child: StatTile(label: '命中率', value: '${(total.hitRate * 100).round()}%')),
              ]),
            ]),
          ),
        );

        final chart = Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Expanded(child: Text('每日趋势', style: TextStyle(fontWeight: FontWeight.w700))),
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(visualDensity: VisualDensity.compact),
                  segments: const [ButtonSegment(value: 7, label: Text('7 天')), ButtonSegment(value: 30, label: Text('30 天'))],
                  selected: {_range},
                  onSelectionChanged: (v) => setState(() => _range = v.first),
                ),
              ]),
              const SizedBox(height: 10),
              Wrap(spacing: 8, children: [
                for (final m in _Metric.values)
                  ChoiceChip(
                    label: Text(m.label),
                    selected: _metric == m,
                    labelStyle: TextStyle(color: _metric == m ? Colors.white : const Color(0xFF111111)),
                    onSelected: (_) => setState(() => _metric = m),
                  ),
              ]),
              const SizedBox(height: 14),
              SizedBox(height: 200, child: _BarChart(days: days, metric: _metric)),
            ]),
          ),
        );

        final pref = st.modePreference(catId);
        final maxSec = pref.isEmpty ? 1 : pref.map((e) => e.$2).reduce(max);
        final prefCard = Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('玩法偏好', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              const Text('按累计游戏时长排序', style: TextStyle(color: Color(0xFF999999), fontSize: 12)),
              const SizedBox(height: 12),
              if (pref.isEmpty)
                const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('还没有记录', style: TextStyle(color: Color(0xFF999999))))
              else
                for (final (id, sec, _) in pref)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      SizedBox(width: 64, child: Text(modeById(id)?.name ?? id)),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: sec / maxSec),
                            duration: const Duration(milliseconds: 600),
                            curve: Curves.easeOutCubic,
                            builder: (_, v, _) => LinearProgressIndicator(
                                value: v, minHeight: 10, color: const Color(0xFF111111), backgroundColor: const Color(0xFFF0F0F0)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                          width: 64,
                          child: Text(fmtDuration(sec),
                              textAlign: TextAlign.right, style: const TextStyle(color: Color(0xFF666666), fontSize: 12.5))),
                    ]),
                  ),
            ]),
          ),
        );

        final recent = st.recent(catId, 20);
        final recentCard = Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('最近 20 局', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (recent.isEmpty)
                const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('还没有记录', style: TextStyle(color: Color(0xFF999999))))
              else
                for (final (i, r) in recent.indexed) ...[
                  if (i > 0) const Divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(r.mode == randomModeId ? '随机轮播' : (modeById(r.mode)?.name ?? r.mode),
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(_fmtTime(r.start), style: const TextStyle(color: Color(0xFF999999), fontSize: 12)),
                        ]),
                      ),
                      _mini('时长', fmtDuration(r.seconds)),
                      _mini('拍击', '${r.paws}'),
                      _mini('抓到', '${r.catches}'),
                    ]),
                  ),
                ],
            ]),
          ),
        );

        return Scaffold(
          appBar: AppBar(
            title: Text('统计 · ${st.currentCat.name}'),
            actions: [
              IconButton(
                tooltip: '清空记录',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (await confirmDialog(context, '清空记录', '删除「${st.currentCat.name}」的全部游戏记录，无法恢复。', ok: '清空', danger: true)) {
                    st.clearRecords(catId);
                  }
                },
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            top: false,
            child: wide
                ? SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: Column(children: [summary, const SizedBox(height: 16), chart])),
                      const SizedBox(width: 16),
                      Expanded(child: Column(children: [prefCard, const SizedBox(height: 16), recentCard])),
                    ]),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: [summary, const SizedBox(height: 12), chart, const SizedBox(height: 12), prefCard, const SizedBox(height: 12), recentCard],
                  ),
          ),
        );
      },
    );
  }

  static String _fmtTime(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.month}月${t.day}日 ${two(t.hour)}:${two(t.minute)}';
  }

  Widget _mini(String k, String v) => SizedBox(
        width: 62,
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(v, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          Text(k, style: const TextStyle(color: Color(0xFF999999), fontSize: 11)),
        ]),
      );
}

class _BarChart extends StatefulWidget {
  final List<DaySummary> days;
  final _Metric metric;
  const _BarChart({required this.days, required this.metric});

  @override
  State<_BarChart> createState() => _BarChartState();
}

class _BarChartState extends State<_BarChart> {
  int? _hover;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      void pick(Offset p) {
        final i = (p.dx / c.maxWidth * widget.days.length).floor().clamp(0, widget.days.length - 1);
        setState(() => _hover = i);
      }

      return GestureDetector(
        onTapDown: (d) => pick(d.localPosition),
        onHorizontalDragUpdate: (d) => pick(d.localPosition),
        child: TweenAnimationBuilder<double>(
          key: ValueKey('${widget.metric}${widget.days.length}'),
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOutCubic,
          builder: (_, t, _) => CustomPaint(
            size: Size(c.maxWidth, c.maxHeight),
            painter: _BarPainter(widget.days, widget.metric, t, _hover),
          ),
        ),
      );
    });
  }
}

class _BarPainter extends CustomPainter {
  final List<DaySummary> days;
  final _Metric metric;
  final double t;
  final int? hover;
  _BarPainter(this.days, this.metric, this.t, this.hover);

  @override
  void paint(Canvas canvas, Size size) {
    const labelH = 20.0, topPad = 22.0;
    final chartH = size.height - labelH - topPad;
    final values = days.map(metric.of).toList();
    final maxV = max(1.0, values.reduce(max));
    final n = days.length;
    final slot = size.width / n;
    final barW = min(28.0, slot * 0.6);
    final grid = Paint()
      ..color = const Color(0xFFEFEFEF)
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = topPad + chartH * i / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (var i = 0; i < n; i++) {
      final v = values[i] * t;
      final h = chartH * v / maxV;
      final x = slot * i + (slot - barW) / 2;
      final selected = hover == i || (hover == null && i == n - 1);
      final r = RRect.fromRectAndCorners(Rect.fromLTWH(x, topPad + chartH - h, barW, max(h, 1.5)),
          topLeft: const Radius.circular(5), topRight: const Radius.circular(5));
      canvas.drawRRect(r, Paint()..color = selected ? const Color(0xFF111111) : const Color(0xFFBDBDBD));
      final showLabel = n <= 7 || i % 5 == 0 || i == n - 1;
      if (showLabel) {
        final d = days[i].day;
        tp.text = TextSpan(
            text: i == n - 1 ? '今天' : (n <= 7 ? '${d.month}/${d.day}' : '${d.day}'),
            style: const TextStyle(color: Color(0xFF999999), fontSize: 11));
        tp.layout();
        final bx = (slot * i + slot / 2 - tp.width / 2).clamp(0.0, max(0.0, size.width - tp.width)).toDouble();
        tp.paint(canvas, Offset(bx, size.height - labelH + 4));
      }
      if (selected && t > 0.95) {
        tp.text = TextSpan(text: metric.fmt(values[i]), style: const TextStyle(color: Color(0xFF111111), fontSize: 12, fontWeight: FontWeight.w700));
        tp.layout();
        final lx = (slot * i + slot / 2 - tp.width / 2).clamp(0.0, size.width - tp.width);
        tp.paint(canvas, Offset(lx, topPad + chartH - h - 18));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BarPainter o) => o.t != t || o.hover != hover || o.metric != metric || o.days != days;
}
