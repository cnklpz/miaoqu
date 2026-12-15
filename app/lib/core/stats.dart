import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CatProfile {
  final String id;
  String name;
  int colorIndex;

  CatProfile({required this.id, required this.name, this.colorIndex = 0});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'c': colorIndex};

  factory CatProfile.fromJson(Map<String, dynamic> m) =>
      CatProfile(id: m['id'] as String, name: m['name'] as String, colorIndex: (m['c'] as int?) ?? 0);
}

class SessionRecord {
  final String catId;
  final String mode; // 玩法 id；随机轮播记录为 random
  final DateTime start;
  final int seconds;
  final int paws; // 拍击次数
  final int hits; // 命中
  final int catches; // 抓到
  final Map<String, int> modeSeconds; // 每个玩法实际时长

  SessionRecord({
    required this.catId,
    required this.mode,
    required this.start,
    required this.seconds,
    required this.paws,
    required this.hits,
    required this.catches,
    required this.modeSeconds,
  });

  Map<String, dynamic> toJson() => {
        'cat': catId,
        'mode': mode,
        'start': start.millisecondsSinceEpoch,
        'sec': seconds,
        'paws': paws,
        'hits': hits,
        'catches': catches,
        'ms': modeSeconds,
      };

  factory SessionRecord.fromJson(Map<String, dynamic> m) => SessionRecord(
        catId: m['cat'] as String,
        mode: m['mode'] as String,
        start: DateTime.fromMillisecondsSinceEpoch(m['start'] as int),
        seconds: m['sec'] as int,
        paws: m['paws'] as int,
        hits: m['hits'] as int,
        catches: m['catches'] as int,
        modeSeconds: ((m['ms'] as Map?) ?? const {}).map((k, v) => MapEntry(k as String, (v as num).toInt())),
      );
}

class DaySummary {
  final DateTime day;
  int seconds = 0;
  int paws = 0;
  int hits = 0;
  int catches = 0;
  int sessions = 0;
  DaySummary(this.day);

  void add(SessionRecord r) {
    seconds += r.seconds;
    paws += r.paws;
    hits += r.hits;
    catches += r.catches;
    sessions++;
  }

  double get hitRate => paws == 0 ? 0 : hits / paws;
}

/// 猫咪档案 + 游戏记录，全部存在本地。
class StatsStore extends ChangeNotifier {
  static const _catsKey = 'cats_v1';
  static const _currentKey = 'current_cat_v1';
  static const _recordsKey = 'records_v1';
  static const maxRecords = 600;

  static const catColors = [0xFF1F1F1F, 0xFF8A8A8A, 0xFFC9C9C9, 0xFF4A4A4A, 0xFFE0E0E0, 0xFF666666];

  final List<CatProfile> cats = [];
  final List<SessionRecord> records = [];
  String currentCatId = '';
  SharedPreferences? _prefs;

  CatProfile get currentCat => cats.firstWhere((c) => c.id == currentCatId, orElse: () => cats.first);

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    cats.clear(); // 加载失败后重试时不重复叠加
    records.clear();
    try {
      final rawCats = _prefs!.getString(_catsKey);
      if (rawCats != null) {
        cats.addAll((jsonDecode(rawCats) as List).map((e) => CatProfile.fromJson(e as Map<String, dynamic>)));
      }
      final rawRec = _prefs!.getString(_recordsKey);
      if (rawRec != null) {
        records.addAll((jsonDecode(rawRec) as List).map((e) => SessionRecord.fromJson(e as Map<String, dynamic>)));
      }
    } catch (e) {
      debugPrint('stats load failed: $e');
    }
    if (cats.isEmpty) cats.add(CatProfile(id: _newId(), name: '我的猫'));
    currentCatId = _prefs!.getString(_currentKey) ?? cats.first.id;
    if (!cats.any((c) => c.id == currentCatId)) currentCatId = cats.first.id;
  }

  String _newId() => '${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(999)}';

  void _saveCats() {
    _prefs?.setString(_catsKey, jsonEncode(cats.map((c) => c.toJson()).toList()));
    _prefs?.setString(_currentKey, currentCatId);
  }

  void _saveRecords() {
    _prefs?.setString(_recordsKey, jsonEncode(records.map((r) => r.toJson()).toList()));
  }

  CatProfile addCat(String name) {
    final c = CatProfile(id: _newId(), name: name.trim().isEmpty ? '新猫咪' : name.trim(), colorIndex: cats.length % catColors.length);
    cats.add(c);
    currentCatId = c.id;
    _saveCats();
    notifyListeners();
    return c;
  }

  void renameCat(String id, String name) {
    final c = cats.firstWhere((c) => c.id == id);
    c.name = name.trim().isEmpty ? c.name : name.trim();
    _saveCats();
    notifyListeners();
  }

  void setCatColor(String id, int idx) {
    cats.firstWhere((c) => c.id == id).colorIndex = idx;
    _saveCats();
    notifyListeners();
  }

  /// 删除猫咪档案及其记录。至少保留一只。
  bool deleteCat(String id) {
    if (cats.length <= 1) return false;
    cats.removeWhere((c) => c.id == id);
    records.removeWhere((r) => r.catId == id);
    if (currentCatId == id) currentCatId = cats.first.id;
    _saveCats();
    _saveRecords();
    notifyListeners();
    return true;
  }

  void selectCat(String id) {
    currentCatId = id;
    _saveCats();
    notifyListeners();
  }

  void addRecord(SessionRecord r) {
    if (r.seconds < 5) return; // 太短的不记录
    records.add(r);
    _trimAndSave();
  }

  /// 按（猫, 开始时间）覆盖同一局的记录；不存在则新增。
  void upsertRecord(SessionRecord r) {
    final i = records.indexWhere((x) => x.catId == r.catId && x.start == r.start);
    if (i >= 0) {
      records[i] = r;
      _trimAndSave();
    } else {
      addRecord(r);
    }
  }

  void _trimAndSave() {
    if (records.length > maxRecords) records.removeRange(0, records.length - maxRecords);
    _saveRecords();
    // 记录可能在 GameScreen.dispose 里写入，此时组件树已锁定；推迟到微任务再通知界面
    scheduleMicrotask(notifyListeners);
  }

  void clearRecords(String catId) {
    records.removeWhere((r) => r.catId == catId);
    _saveRecords();
    notifyListeners();
  }

  Iterable<SessionRecord> recordsOf(String catId) => records.where((r) => r.catId == catId);

  static DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

  /// 最近 [days] 天，每天一条（含今天，旧→新）。
  List<DaySummary> lastDays(String catId, int days) {
    final today = dayOf(DateTime.now());
    final list = List.generate(days, (i) => DaySummary(today.subtract(Duration(days: days - 1 - i))));
    for (final r in recordsOf(catId)) {
      final d = dayOf(r.start);
      final idx = days - 1 - today.difference(d).inDays;
      if (idx >= 0 && idx < days) list[idx].add(r);
    }
    return list;
  }

  DaySummary today(String catId) => lastDays(catId, 1).first;

  /// 玩法偏好：按命中次数/时长综合排序。返回 (modeId, seconds, hits)
  List<(String, int, int)> modePreference(String catId) {
    final sec = <String, int>{};
    final hits = <String, int>{};
    for (final r in recordsOf(catId)) {
      r.modeSeconds.forEach((k, v) => sec[k] = (sec[k] ?? 0) + v);
      if (r.mode != 'random') hits[r.mode] = (hits[r.mode] ?? 0) + r.hits;
    }
    final out = sec.entries.map((e) => (e.key, e.value, hits[e.key] ?? 0)).toList();
    out.sort((a, b) => b.$2.compareTo(a.$2));
    return out;
  }

  List<SessionRecord> recent(String catId, int n) {
    final l = recordsOf(catId).toList()..sort((a, b) => b.start.compareTo(a.start));
    return l.take(n).toList();
  }
}
