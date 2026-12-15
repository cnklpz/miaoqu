import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

List<String> _seq(String base, int n) => [for (var i = 0; i < n; i++) '${base}_$i.png'];

/// 全部图片素材（相对 assets/images/）。缺失的文件会被跳过，游戏用矢量后备绘制。
final List<String> imageManifest = [
  ..._seq('mouse/mouse_run', 4),
  'mouse/mouse_idle.png',
  'mouse/mouse_hole.png',
  ..._seq('fish/fish_gold', 4),
  ..._seq('fish/fish_koi', 4),
  ..._seq('fish/fish_blue', 4),
  ..._seq('bug/ladybug', 2),
  'bug/ladybug_fly.png',
  ..._seq('bug/beetle', 2),
  ..._seq('butterfly/butterfly', 4),
  ..._seq('bird/bird_fly', 4),
  'bird/bird_stand.png',
  'bird/bird_peck.png',
  'feather/feather.png',
  'toys/yarn_ball.png',
  'toys/treat.png',
  'fx/paw_print.png',
  'fx/sparkle.png',
  'fx/ripple.png',
  'fx/splash.png',
  'bg/bg_wood.png',
  'bg/bg_grass.png',
  'bg/bg_pond.png',
  'bg/bg_carpet.png',
];

class ImageBank {
  final Map<String, ui.Image> _images = {};
  final List<String> missing = [];

  ui.Image? operator [](String key) => _images[key];

  /// 取一组帧，例如 frames('mouse/mouse_run', 4)。缺任何一帧时返回已有帧；全缺返回空列表。
  final Map<String, List<ui.Image>> _framesCache = {};

  List<ui.Image> frames(String base, int n) => _framesCache['$base#$n'] ??= _frames(base, n);

  List<ui.Image> _frames(String base, int n) {
    final out = <ui.Image>[];
    for (var i = 0; i < n; i++) {
      final img = _images['${base}_$i.png'];
      if (img != null) out.add(img);
    }
    return out;
  }

  /// 当前已加载的素材根目录，例如 assets/images_sketch。
  String root = 'assets/images';

  /// 换画风：重新加载整套图片。旧图只解除引用，不立即 dispose（背景着色器可能还在用）。
  Future<void> reload(String newRoot, void Function(double progress) onProgress) async {
    _images.clear();
    _framesCache.clear();
    missing.clear();
    await loadAll(onProgress, root: newRoot);
  }

  Future<void> loadAll(void Function(double progress) onProgress, {String root = 'assets/images'}) async {
    this.root = root;
    var done = 0;
    // 分批并发加载，避免一次性解码太多大图占内存峰值。
    const batch = 6;
    for (var i = 0; i < imageManifest.length; i += batch) {
      final part = imageManifest.sublist(i, (i + batch).clamp(0, imageManifest.length));
      await Future.wait(part.map((p) async {
        try {
          ByteData data;
          try {
            data = await rootBundle.load('$root/$p');
          } catch (_) {
            // 手绘版缺某张图时退回写实版，而不是退到矢量后备
            if (root == 'assets/images') rethrow;
            data = await rootBundle.load('assets/images/$p');
          }
          final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
          final frame = await codec.getNextFrame();
          codec.dispose();
          _images[p] = frame.image;
        } catch (_) {
          missing.add(p);
        }
        done++;
        onProgress(done / imageManifest.length);
      }));
    }
    if (missing.isNotEmpty) debugPrint('missing images: $missing');
  }
}
