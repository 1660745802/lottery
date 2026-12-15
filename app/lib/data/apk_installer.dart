import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class ApkDownloadCancelled implements Exception {
  const ApkDownloadCancelled();
  @override
  String toString() => '已取消';
}

/// 下载新版 APK 到应用缓存目录，边下边报进度。
class ApkDownloader {
  final http.Client _client = http.Client();
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    _client.close();
  }

  Future<File> download(
    String url,
    String version,
    void Function(int received, int? total) onProgress,
  ) async {
    final dir = await getTemporaryDirectory();
    final target = File('${dir.path}/piaojia-$version.apk');
    final partial = File('${target.path}.part');
    if (await partial.exists()) await partial.delete();

    final res = await _client
        .send(http.Request('GET', Uri.parse(url)))
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      throw Exception('下载失败 HTTP ${res.statusCode}');
    }
    final total = res.contentLength != null && res.contentLength! > 0 ? res.contentLength : null;
    final sink = partial.openWrite();
    var received = 0;
    try {
      await for (final chunk in res.stream.timeout(const Duration(seconds: 60))) {
        if (_cancelled) throw const ApkDownloadCancelled();
        sink.add(chunk);
        received += chunk.length;
        onProgress(received, total);
      }
      await sink.flush();
    } catch (err) {
      await sink.close();
      if (await partial.exists()) await partial.delete();
      if (_cancelled) throw const ApkDownloadCancelled();
      if (err is Exception) rethrow;
      throw Exception('下载中断：$err');
    }
    await sink.close();

    if (total != null && received != total) {
      if (await partial.exists()) await partial.delete();
      throw Exception('下载不完整（$received/$total）');
    }
    if (received < 1024 * 1024) {
      if (await partial.exists()) await partial.delete();
      throw Exception('安装包大小异常');
    }
    final raf = await partial.open();
    final head = await raf.read(2);
    await raf.close();
    if (head.length < 2 || head[0] != 0x50 || head[1] != 0x4b) {
      if (await partial.exists()) await partial.delete();
      throw Exception('下载的文件不是 APK');
    }
    if (await target.exists()) await target.delete();
    return partial.rename(target.path);
  }
}

/// 调起系统安装器和「允许安装未知应用」设置。
class ApkInstaller {
  static const _channel = MethodChannel('com.piaojia.piaojia/installer');

  /// Android 8+ 需要用户在系统设置里给本应用开「安装未知应用」。
  static Future<bool> canInstall() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('canInstallPackages') ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> openInstallSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openInstallSettings');
    } catch (_) {}
  }

  /// 调起系统安装器，失败时抛 PlatformException。
  static Future<void> install(String path) async {
    if (!Platform.isAndroid) throw Exception('只有 Android 支持应用内安装');
    await _channel.invokeMethod<void>('install', {'path': path});
  }
}
