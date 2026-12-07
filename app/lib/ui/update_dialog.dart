import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/store.dart';
import '../data/updater.dart';
import 'theme.dart';

/// 发现新版本时的提示。手动检查也用它展示结果。
Future<void> showUpdateDialog(
  BuildContext context,
  AppState state,
  UpdateInfo info,
) async {
  final newer = compareVersions(info.version, state.appVersion) > 0;
  await showDialog<void>(
    context: context,
    builder: (ctx) {
      final c = ctx.c;
      return AlertDialog(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titlePadding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
        contentPadding: const EdgeInsets.fromLTRB(22, 12, 22, 4),
        actionsPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: c.red.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(Icons.system_update_alt_rounded, size: 18, color: c.red),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                newer ? '有新版本 ${info.version}' : '已经是最新版本',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '当前 ${state.appVersion} · 最新 ${info.version}'
                '${state.updateSource == null ? '' : ' · ${state.updateSource}'}',
                style: label(11.5, c.faint),
              ),
              if (newer && info.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: SingleChildScrollView(
                    child: Text(
                      info.notes,
                      style: label(12.5, c.muted).copyWith(height: 1.55),
                    ),
                  ),
                ),
              ],
              if (newer) ...[
                const SizedBox(height: 12),
                Text(
                  '下载后直接安装即可，记录都在本机，不会丢。',
                  style: label(11, c.faint).copyWith(height: 1.5),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              if (newer) state.dismissUpdate(info.version);
              Navigator.of(ctx).pop();
            },
            child: Text(newer ? '稍后再说' : '知道了', style: label(13, c.muted)),
          ),
          if (newer)
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: c.red,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () async {
                Navigator.of(ctx).pop();
                await _openDownload(context, info);
              },
              child: const Text('去下载', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            ),
        ],
      );
    },
  );
}

Future<void> _openDownload(BuildContext context, UpdateInfo info) async {
  final url = info.apkUrl ?? info.pageUrl;
  var ok = false;
  try {
    ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (!ok && context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.c.surface,
        surfaceTintColor: Colors.transparent,
        title: const Text('打不开浏览器', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: SelectableText(url, style: label(12, ctx.c.muted)),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('好')),
        ],
      ),
    );
  }
}

/// 启动时若有新版就提示一次（同一版本点过「稍后」就不再弹）。
Future<void> maybePromptUpdate(BuildContext context, AppState state) async {
  final info = state.pendingUpdate;
  if (info == null || !context.mounted) return;
  await showUpdateDialog(context, state, info);
}

/// 设置页「检查更新」一行的副标题。
String updateSubtitle(AppState state) {
  if (state.checkingUpdate) return '正在检查…';
  final u = state.update;
  if (u != null && compareVersions(u.version, state.appVersion) > 0) {
    return '发现新版本 ${u.version}，点这里查看';
  }
  if (state.updateError != null) return '上次检查失败：${state.updateError}';
  if (u != null) {
    final src = state.updateSource;
    return '已是最新版本 ${state.appVersion}${src == null ? '' : '（$src）'}';
  }
  return '当前版本 ${state.appVersion}，点这里检查';
}

/// 手动检查：转圈 → 结果弹窗 / 失败提示。
Future<void> manualCheckUpdate(BuildContext context, AppState state) async {
  if (state.checkingUpdate) return;
  await state.checkUpdate();
  if (!context.mounted) return;
  final u = state.update;
  if (u != null) {
    await showUpdateDialog(context, state, u);
  } else {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(state.updateError ?? '检查失败，稍后再试')),
    );
  }
}
