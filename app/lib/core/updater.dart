import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:ota_update/ota_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// GitHub Releases 上的一个版本。
class ReleaseInfo {
  final String version; // 不带 v
  final String notes;
  final String pageUrl;
  final String? apkUrl;
  final String? apkName;
  final int apkSize;
  final String? sha256;
  final DateTime? published;

  ReleaseInfo({
    required this.version,
    required this.notes,
    required this.pageUrl,
    this.apkUrl,
    this.apkName,
    this.apkSize = 0,
    this.sha256,
    this.published,
  });
}

enum UpdateState { idle, checking, downloading, installing, failed }

/// 从 GitHub Releases 检查并安装新版本。
/// 构建渠道：--dart-define=CHANNEL=store 时关闭应用内更新（交给应用商店）。
const buildChannel = String.fromEnvironment('CHANNEL', defaultValue: 'github');

class Updater extends ChangeNotifier {
  static const enabled = buildChannel != 'store';
  static const repo = 'cnklpz/miaoqu';
  static const _lastCheckKey = 'update_last_check';
  static const _skipKey = 'update_skip_version';
  static const autoInterval = Duration(hours: 12);

  String currentVersion = '';
  ReleaseInfo? latest;
  UpdateState state = UpdateState.idle;
  double progress = 0;
  String? error;
  List<String> _abis = const [];
  StreamSubscription<OtaEvent>? _sub;

  String get releasesPage => 'https://github.com/$repo/releases';

  bool get hasUpdate => latest != null && compareVersions(latest!.version, currentVersion) > 0;

  Future<void> init() async {
    try {
      currentVersion = (await PackageInfo.fromPlatform()).version;
    } catch (_) {
      currentVersion = '0.0.0';
    }
    if (!kIsWeb && Platform.isAndroid) {
      try {
        _abis = (await DeviceInfoPlugin().androidInfo).supportedAbis;
      } catch (_) {}
    }
  }

  /// [auto] 为启动时自动检查：12 小时内只查一次，并忽略被跳过的版本。
  /// 返回需要提示的新版本，没有则为 null。
  Future<ReleaseInfo?> check({bool auto = false}) async {
    if (!enabled) return null;
    if (state == UpdateState.checking || state == UpdateState.downloading) return null;
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    if (auto && now - (prefs.getInt(_lastCheckKey) ?? 0) < autoInterval.inMilliseconds) return null;

    state = UpdateState.checking;
    error = null;
    notifyListeners();
    try {
      final res = await http.get(
        Uri.parse('https://api.github.com/repos/$repo/releases/latest'),
        headers: {'Accept': 'application/vnd.github+json', 'User-Agent': 'miaoqu-app'},
      ).timeout(const Duration(seconds: 12));
      if (res.statusCode == 404) {
        latest = null;
      } else if (res.statusCode != 200) {
        throw HttpException('GitHub 返回 ${res.statusCode}');
      } else {
        latest = _parse(jsonDecode(res.body) as Map<String, dynamic>);
      }
      await prefs.setInt(_lastCheckKey, now);
      state = UpdateState.idle;
      notifyListeners();
      if (!hasUpdate) return null;
      if (auto && prefs.getString(_skipKey) == latest!.version) return null;
      return latest;
    } catch (e) {
      state = UpdateState.failed;
      error = e is TimeoutException ? '连接 GitHub 超时' : '检查失败：$e';
      notifyListeners();
      return null;
    }
  }

  ReleaseInfo _parse(Map<String, dynamic> j) {
    final tag = (j['tag_name'] as String? ?? '').trim();
    final assets = ((j['assets'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final apks = assets.where((a) => (a['name'] as String).toLowerCase().endsWith('.apk')).toList();
    Map<String, dynamic>? pick;
    // 优先匹配本机 CPU 架构的拆分包，找不到再用通用包
    String? abiTag(String abi) => switch (abi) {
          'arm64-v8a' => 'arm64',
          'armeabi-v7a' => 'armv7',
          'x86_64' => 'x86_64',
          _ => null,
        };
    for (final abi in _abis) {
      final t = abiTag(abi);
      if (t == null) continue;
      pick = apks.where((a) => (a['name'] as String).contains('-$t')).firstOrNull;
      if (pick != null) break;
    }
    pick ??= apks.where((a) => (a['name'] as String).contains('universal')).firstOrNull ?? apks.firstOrNull;
    final digest = pick?['digest'] as String?;
    return ReleaseInfo(
      version: tag.startsWith('v') || tag.startsWith('V') ? tag.substring(1) : tag,
      notes: (j['body'] as String? ?? '').trim(),
      pageUrl: j['html_url'] as String? ?? releasesPage,
      apkUrl: pick?['browser_download_url'] as String?,
      apkName: pick?['name'] as String?,
      apkSize: (pick?['size'] as num?)?.toInt() ?? 0,
      sha256: digest != null && digest.startsWith('sha256:') ? digest.substring(7) : null,
      published: DateTime.tryParse(j['published_at'] as String? ?? ''),
    );
  }

  Future<void> skip(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_skipKey, version);
  }

  /// 下载并调起系统安装。
  void downloadAndInstall() {
    final r = latest;
    if (r == null || r.apkUrl == null) return;
    _sub?.cancel();
    state = UpdateState.downloading;
    progress = 0;
    error = null;
    notifyListeners();
    try {
      _sub = OtaUpdate()
          .execute(
            r.apkUrl!,
            destinationFilename: 'miaoqu-${r.version}.apk',
            sha256checksum: r.sha256,
          )
          .listen(_onEvent, onError: (e) => _fail('下载失败：$e'));
    } catch (e) {
      _fail('下载失败：$e');
    }
  }

  void _onEvent(OtaEvent e) {
    switch (e.status) {
      case OtaStatus.DOWNLOADING:
        progress = (double.tryParse(e.value ?? '') ?? 0) / 100;
        state = UpdateState.downloading;
      case OtaStatus.INSTALLING:
      case OtaStatus.INSTALLATION_DONE:
        progress = 1;
        state = UpdateState.installing;
      case OtaStatus.ALREADY_RUNNING_ERROR:
        return; // 已经在下载，保持当前进度
      case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
        _fail('没有安装权限：请在系统设置里允许「逗猫神器」安装未知应用');
        return;
      case OtaStatus.CHECKSUM_ERROR:
        _fail('安装包校验失败，请重试');
        return;
      default:
        _fail('更新失败：${e.value ?? e.status.name}');
        return;
    }
    notifyListeners();
  }

  void _fail(String msg) {
    state = UpdateState.failed;
    error = msg;
    notifyListeners();
  }

  void reset() {
    if (state == UpdateState.failed) {
      state = UpdateState.idle;
      error = null;
      notifyListeners();
    }
  }
}

/// 比较 1.2.10 与 1.2.9 这类版本号，忽略 +build 和 -pre 后缀。
int compareVersions(String a, String b) {
  List<int> parts(String v) => v.split(RegExp(r'[+\-]')).first.split('.').map((x) => int.tryParse(x) ?? 0).toList();
  final pa = parts(a), pb = parts(b);
  for (var i = 0; i < 3; i++) {
    final x = i < pa.length ? pa[i] : 0, y = i < pb.length ? pb[i] : 0;
    if (x != y) return x.compareTo(y);
  }
  return 0;
}

String fmtBytes(int b) => b >= 1 << 20 ? '${(b / (1 << 20)).toStringAsFixed(1)} MB' : '${(b / 1024).round()} KB';
