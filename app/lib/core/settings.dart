import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum SpeedLevel { slow, medium, fast, adaptive }

extension SpeedLevelX on SpeedLevel {
  String get label => switch (this) {
        SpeedLevel.slow => '慢',
        SpeedLevel.medium => '中',
        SpeedLevel.fast => '快',
        SpeedLevel.adaptive => '自适应',
      };

  double get base => switch (this) {
        SpeedLevel.slow => 0.65,
        SpeedLevel.medium => 1.0,
        SpeedLevel.fast => 1.45,
        SpeedLevel.adaptive => 1.0,
      };
}

/// 画风：写实 / 手绘。两套素材文件名、尺寸、锚点完全一致，只换根目录。
enum ArtStyle { real, sketch }

extension ArtStyleX on ArtStyle {
  String get label => switch (this) { ArtStyle.real => '写实', ArtStyle.sketch => '手绘' };
  String get root => switch (this) { ArtStyle.real => 'assets/images', ArtStyle.sketch => 'assets/images_sketch' };
}

enum LaserColor { red, blue, green }

extension LaserColorX on LaserColor {
  String get label => switch (this) {
        LaserColor.red => '红',
        LaserColor.blue => '蓝',
        LaserColor.green => '绿',
      };
  int get argb => switch (this) {
        LaserColor.red => 0xFFFF2A2A,
        LaserColor.blue => 0xFF2F6BFF,
        LaserColor.green => 0xFF39FF5A,
      };
}

/// 单局时长，0 表示不限。
const sessionMinuteOptions = [3, 5, 10, 15, 0];

String sessionLabel(int m) => m == 0 ? '不限' : '$m 分钟';

class AppSettings extends ChangeNotifier {
  static const _key = 'settings_v1';

  SpeedLevel speed = SpeedLevel.adaptive;
  int preyCount = 3; // 1–6
  double preyScale = 1.0; // 0.6–1.6
  bool sound = true;
  double volume = 0.8;
  bool vibration = true;
  bool pawPrints = true;
  bool trails = true;
  LaserColor laserColor = LaserColor.blue;
  int sessionMinutes = 10;
  int rotateSeconds = 90; // 随机轮播切换间隔
  bool showTips = true;
  bool exitNeedsHold = true;
  ArtStyle artStyle = ArtStyle.real;

  SharedPreferences? _prefs;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs!.getString(_key);
    if (raw == null) return;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      speed = SpeedLevel.values[(m['speed'] as int?) ?? speed.index];
      preyCount = ((m['preyCount'] as int?) ?? preyCount).clamp(1, 6);
      preyScale = ((m['preyScale'] as num?) ?? preyScale).toDouble().clamp(0.6, 1.6);
      sound = (m['sound'] as bool?) ?? sound;
      volume = ((m['volume'] as num?) ?? volume).toDouble().clamp(0.0, 1.0);
      vibration = (m['vibration'] as bool?) ?? vibration;
      pawPrints = (m['pawPrints'] as bool?) ?? pawPrints;
      trails = (m['trails'] as bool?) ?? trails;
      laserColor = LaserColor.values[(m['laserColor'] as int?) ?? laserColor.index];
      sessionMinutes = (m['sessionMinutes'] as int?) ?? sessionMinutes;
      if (!sessionMinuteOptions.contains(sessionMinutes)) sessionMinutes = 10;
      rotateSeconds = ((m['rotateSeconds'] as int?) ?? rotateSeconds).clamp(30, 300);
      showTips = (m['showTips'] as bool?) ?? showTips;
      exitNeedsHold = (m['exitNeedsHold'] as bool?) ?? exitNeedsHold;
      final art = (m['artStyle'] as int?) ?? artStyle.index;
      artStyle = ArtStyle.values[art.clamp(0, ArtStyle.values.length - 1)];
    } catch (e) {
      debugPrint('settings load failed: $e');
    }
  }

  Map<String, dynamic> toJson() => {
        'speed': speed.index,
        'preyCount': preyCount,
        'preyScale': preyScale,
        'sound': sound,
        'volume': volume,
        'vibration': vibration,
        'pawPrints': pawPrints,
        'trails': trails,
        'laserColor': laserColor.index,
        'sessionMinutes': sessionMinutes,
        'rotateSeconds': rotateSeconds,
        'showTips': showTips,
        'exitNeedsHold': exitNeedsHold,
        'artStyle': artStyle.index,
      };

  void update(void Function(AppSettings s) change) {
    change(this);
    notifyListeners();
    _prefs?.setString(_key, jsonEncode(toJson()));
  }

  void resetDefaults() {
    update((s) {
      s.speed = SpeedLevel.adaptive;
      s.preyCount = 3;
      s.preyScale = 1.0;
      s.sound = true;
      s.volume = 0.8;
      s.vibration = true;
      s.pawPrints = true;
      s.trails = true;
      s.laserColor = LaserColor.blue;
      s.sessionMinutes = 10;
      s.rotateSeconds = 90;
      s.exitNeedsHold = true;
    });
  }
}
