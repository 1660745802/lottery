import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/apk_installer.dart';
import '../data/updater.dart';
import 'theme.dart';

enum _Phase { downloading, installing, needPermission, failed }

/// 应用内更新：下载 APK（带进度）→ 调起系统安装器。
/// 非 Android 或没有 APK 地址时退回浏览器打开。
Future<void> startInAppUpdate(BuildContext context, UpdateInfo info) async {
  final url = info.apkUrl;
  if (!Platform.isAndroid || url == null || url.isEmpty) {
    await openInBrowser(context, url ?? info.pageUrl);
    return;
  }
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _InstallDialog(info: info, url: url),
  );
}

Future<void> openInBrowser(BuildContext context, String url) async {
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

class _InstallDialog extends StatefulWidget {
  final UpdateInfo info;
  final String url;
  const _InstallDialog({required this.info, required this.url});

  @override
  State<_InstallDialog> createState() => _InstallDialogState();
}

class _InstallDialogState extends State<_InstallDialog> with WidgetsBindingObserver {
  ApkDownloader? _downloader;
  File? _file;
  _Phase _phase = _Phase.downloading;
  String? _error;
  int _received = 0;
  int? _total;
  int _lastPaint = 0;
  bool _settingsOpened = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startDownload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _downloader?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _phase == _Phase.needPermission && _settingsOpened) {
      _settingsOpened = false;
      _continueIfAllowed();
    }
  }

  Future<void> _continueIfAllowed() async {
    final allowed = await ApkInstaller.canInstall();
    if (!mounted) return;
    if (allowed) {
      await _install();
    } else if (_phase == _Phase.needPermission) {
      setState(() {});
    }
  }

  Future<void> _startDownload() async {
    _downloader?.cancel();
    final downloader = ApkDownloader();
    _downloader = downloader;
    setState(() {
      _phase = _Phase.downloading;
      _error = null;
      _received = 0;
      _total = null;
    });
    try {
      final file = await downloader.download(widget.url, widget.info.version, (received, total) {
        final now = DateTime.now().millisecondsSinceEpoch;
        if (!mounted) return;
        if (now - _lastPaint < 80 && received != total) return;
        _lastPaint = now;
        setState(() {
          _received = received;
          _total = total;
        });
      });
      _file = file;
      if (!mounted) return;
      await _install();
    } on ApkDownloadCancelled {
      // 用户取消，弹窗已关闭或即将关闭。
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _error = '$err';
      });
    }
  }

  Future<void> _install() async {
    final file = _file;
    if (file == null) return;
    final allowed = await ApkInstaller.canInstall();
    if (!mounted) return;
    if (!allowed) {
      setState(() => _phase = _Phase.needPermission);
      return;
    }
    setState(() => _phase = _Phase.installing);
    try {
      await ApkInstaller.install(file.path);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _error = '打不开安装器：$err';
      });
    }
  }

  String _mb(num bytes) => '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AlertDialog(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
      contentPadding: const EdgeInsets.fromLTRB(22, 14, 22, 4),
      actionsPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      title: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: c.red.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(11)),
            child: Icon(Icons.system_update_alt_rounded, size: 18, color: c.red),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '更新到 ${widget.info.version}',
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
          children: [..._body(c)],
        ),
      ),
      actions: [..._actions(c)],
    );
  }

  List<Widget> _body(Palette c) {
    switch (_phase) {
      case _Phase.downloading:
        final total = _total;
        final progress = total == null ? null : (_received / total).clamp(0.0, 1.0);
        return [
          Text('正在下载安装包，完成后会调起系统安装…', style: label(12.5, c.muted).copyWith(height: 1.5)),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: c.surfaceHigh,
              valueColor: AlwaysStoppedAnimation(c.red),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                total == null ? _mb(_received) : '${_mb(_received)} / ${_mb(total)}',
                style: label(11.5, c.faint),
              ),
              const Spacer(),
              if (progress != null) Text('${(progress * 100).round()}%', style: money(12, color: c.gold)),
            ],
          ),
        ];
      case _Phase.installing:
        return [
          Row(
            children: [
              SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: c.red)),
              const SizedBox(width: 12),
              Expanded(child: Text('正在打开系统安装器…', style: label(12.5, c.muted))),
            ],
          ),
        ];
      case _Phase.needPermission:
        return [
          Text(
            '系统要求先允许「票夹」安装应用。点「去允许」打开开关，返回后会自动继续安装。',
            style: label(12.5, c.muted).copyWith(height: 1.55),
          ),
          const SizedBox(height: 10),
          Text('安装包已下载完成，不会重复下载。', style: label(11.5, c.faint)),
        ];
      case _Phase.failed:
        return [
          Text('更新没有完成：${_error ?? '未知错误'}', style: label(12.5, c.red).copyWith(height: 1.5)),
          const SizedBox(height: 10),
          Text('也可以改用浏览器下载：', style: label(11.5, c.faint)),
          const SizedBox(height: 4),
          SelectableText(widget.url, style: label(11, c.muted)),
        ];
    }
  }

  List<Widget> _actions(Palette c) {
    switch (_phase) {
      case _Phase.downloading:
        return [
          TextButton(
            onPressed: () {
              _downloader?.cancel();
              Navigator.of(context).pop();
            },
            child: Text('取消', style: label(13, c.muted)),
          ),
        ];
      case _Phase.installing:
        return const [];
      case _Phase.needPermission:
        return [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text('关闭', style: label(13, c.muted))),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              _settingsOpened = true;
              await ApkInstaller.openInstallSettings();
            },
            child: const Text('去允许', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ),
        ];
      case _Phase.failed:
        return [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              openInBrowser(context, widget.url);
            },
            child: Text('浏览器下载', style: label(13, c.muted)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _startDownload,
            child: const Text('重试', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ),
        ];
    }
  }
}
