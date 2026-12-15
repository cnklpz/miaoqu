import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/services.dart';
import '../core/updater.dart';

/// 显示新版本信息；下载、安装进度都在对话框里。
Future<void> showUpdateDialog(BuildContext context, ReleaseInfo r) {
  return showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UpdateDialog(release: r),
  );
}

/// 手动检查：显示检查中 → 结果。
Future<void> checkForUpdateInteractive(BuildContext context) async {
  final up = services.updater;
  final r = await up.check();
  if (!context.mounted) return;
  if (r != null) {
    await showUpdateDialog(context, r);
  } else {
    final msg = up.error ?? (up.latest == null ? 'GitHub 上还没有发布版本' : '已是最新版本 ${up.currentVersion}');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

class _UpdateDialog extends StatelessWidget {
  final ReleaseInfo release;
  const _UpdateDialog({required this.release});

  Future<void> _openPage() async {
    await launchUrl(Uri.parse(release.pageUrl), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final up = services.updater;
    return ListenableBuilder(
      listenable: up,
      builder: (context, _) {
        final busy = up.state == UpdateState.downloading || up.state == UpdateState.installing;
        return AlertDialog(
          title: Text('新版本 ${release.version}'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480, maxHeight: 360),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                '当前 ${up.currentVersion}${release.apkSize > 0 ? ' · 安装包 ${fmtBytes(release.apkSize)}' : ''}',
                style: const TextStyle(color: Color(0xFF888888), fontSize: 13),
              ),
              const SizedBox(height: 12),
              if (release.notes.isNotEmpty)
                Flexible(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: const Color(0xFFF5F5F5), borderRadius: BorderRadius.circular(10)),
                    child: SingleChildScrollView(child: Text(release.notes, style: const TextStyle(height: 1.5, fontSize: 13.5))),
                  ),
                ),
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (busy) ...[
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: up.state == UpdateState.installing ? null : up.progress,
                        minHeight: 6,
                        color: Colors.black,
                        backgroundColor: const Color(0xFFEAEAEA),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      up.state == UpdateState.installing ? '下载完成，正在打开安装程序' : '正在下载 ${(up.progress * 100).round()}%',
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF666666)),
                    ),
                  ],
                  if (up.state == UpdateState.failed && up.error != null) ...[
                    const SizedBox(height: 14),
                    Text(up.error!, style: const TextStyle(color: Color(0xFFB00020), fontSize: 13)),
                  ],
                ]),
              ),
            ]),
          ),
          actions: [
            if (!busy) ...[
              TextButton(
                onPressed: () async {
                  await up.skip(release.version);
                  up.reset();
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('跳过此版本', style: TextStyle(color: Color(0xFF888888))),
              ),
              TextButton(
                onPressed: () {
                  up.reset();
                  Navigator.pop(context);
                },
                child: const Text('稍后', style: TextStyle(color: Color(0xFF444444))),
              ),
            ],
            if (up.state == UpdateState.failed || release.apkUrl == null)
              OutlinedButton(onPressed: _openPage, child: const Text('用浏览器下载')),
            if (release.apkUrl != null)
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 42)),
                onPressed: busy ? null : up.downloadAndInstall,
                child: Text(up.state == UpdateState.failed ? '重试' : (busy ? '更新中' : '下载并安装')),
              ),
          ],
        );
      },
    );
  }
}
