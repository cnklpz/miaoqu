import 'package:flutter/foundation.dart';

import 'assets.dart';
import 'audio.dart';
import 'settings.dart';
import 'stats.dart';
import 'updater.dart';

/// 全局服务（单进程单实例）。
class Services {
  final settings = AppSettings();
  final stats = StatsStore();
  final images = ImageBank();
  late final SoundBank sound = SoundBank(settings);
  final updater = Updater();
  bool loaded = false;

  /// 测试环境没有原生音频插件时关闭。
  bool audioEnabled = true;

  Future<void> load(void Function(double progress, String label) onProgress) async {
    if (loaded) return;
    onProgress(0, '读取设置');
    await settings.load();
    await stats.load();
    await updater.init();
    await images.loadAll((p) => onProgress(0.05 + p * 0.75, '加载图片'), root: settings.artStyle.root);
    if (audioEnabled) await sound.load((p) => onProgress(0.8 + p * 0.2, '加载音效'));
    onProgress(1, '完成');
    loaded = true;
  }
}

extension ServicesArt on Services {
  /// 首页封面等 Image.asset 用的根目录
  String get imageRoot => images.root;

  /// 切换画风并重新加载图片；进度 0–1 写入 [progress]。
  Future<void> switchArt(ArtStyle style, {ValueNotifier<double>? progress}) async {
    settings.update((s) => s.artStyle = style);
    await images.reload(style.root, (p) => progress?.value = p);
    settings.update((_) {}); // 通知首页刷新封面
  }
}

final services = Services();
