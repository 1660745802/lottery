import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:piaojia/data/updater.dart';
import 'package:piaojia/data/version.dart';

void main() {
  group('版本号', () {
    test('去掉 v 前缀与 build 后缀', () {
      expect(normalizeVersion('v0.4.0'), '0.4.0');
      expect(normalizeVersion('0.4.0+4'), '0.4.0');
      expect(normalizeVersion(' V1.2.3 '), '1.2.3');
      expect(normalizeVersion('0.4.0-beta.1'), '0.4.0');
    });

    test('逐段比较，不是字符串比较', () {
      expect(compareVersions('0.10.0', '0.9.9'), greaterThan(0));
      expect(compareVersions('1.0.0', '0.99.99'), greaterThan(0));
      expect(compareVersions('0.4.0', 'v0.4.0+9'), 0);
      expect(compareVersions('0.3.0', '0.3.1'), lessThan(0));
      expect(compareVersions('0.4', '0.4.0'), 0);
    });

    test('兜底版本号与 pubspec 一致', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final line = pubspec
          .split('\n')
          .firstWhere((l) => l.startsWith('version:'))
          .replaceFirst('version:', '')
          .trim();
      expect(normalizeVersion(line), kAppVersionFallback);
    });
  });

  group('发布信息解析', () {
    test('GitHub releases/latest', () {
      final info = UpdateInfo.fromJson({
        'tag_name': 'v0.5.0',
        'body': '更新内容\n- 修了点东西',
        'html_url': 'https://github.com/x/y/releases/tag/v0.5.0',
        'published_at': '2026-12-07T10:00:00Z',
      })!;
      expect(info.version, '0.5.0');
      expect(info.notes, contains('修了点东西'));
      expect(info.pageUrl, contains('releases/tag/v0.5.0'));
      expect(info.publishedAt, '2026-12-07T10:00:00Z');
    });

    test('latest.json 清单', () {
      final info = UpdateInfo.fromJson({
        'version': '0.5.0',
        'notes': '说明',
        'pageUrl': 'https://example.com/release',
        'apkUrl': 'https://example.com/app.apk',
      })!;
      expect(info.version, '0.5.0');
      expect(info.apkUrl, 'https://example.com/app.apk');
    });

    test('没有版本号就当作无效', () {
      expect(UpdateInfo.fromJson({'body': 'x'}), isNull);
      expect(UpdateInfo.fromJson('not a map'), isNull);
    });
  });

  group('拉取最新版本', () {
    http.Client mock(Future<http.Response> Function(http.Request) fn) => MockClient(fn);

    test('优先 GitHub，并挑 arm64 安装包', () async {
      final client = mock((req) async {
        expect(req.url.host, 'api.github.com');
        return http.Response(
          jsonEncode({
            'tag_name': 'v0.5.0',
            'body': 'notes',
            'assets': [
              {'name': 'piaojia-universal.apk', 'browser_download_url': 'https://d/universal.apk'},
              {'name': 'piaojia-arm64.apk', 'browser_download_url': 'https://d/arm64.apk'},
              {'name': '源码.zip', 'browser_download_url': 'https://d/src.zip'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final res = await fetchLatestRelease(client: client);
      expect(res.ok, isTrue);
      expect(res.latest!.version, '0.5.0');
      expect(res.latest!.apkUrl, 'https://d/arm64.apk');
    });

    test('没有 arm64 时退回 universal', () async {
      final client = mock((req) async => http.Response(
            jsonEncode({
              'tag_name': 'v0.5.0',
              'assets': [
                {'name': 'piaojia-universal.apk', 'browser_download_url': 'https://d/u.apk'},
              ],
            }),
            200,
          ));
      final res = await fetchLatestRelease(client: client);
      expect(res.latest!.apkUrl, 'https://d/u.apk');
    });

    test('GitHub 挂了就走 CDN 备用源', () async {
      final client = mock((req) async {
        if (req.url.host == 'api.github.com') throw const SocketException('blocked');
        expect(req.url.host, 'cdn.jsdelivr.net');
        return http.Response(
          jsonEncode({'version': '0.6.0', 'notes': '备用'}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final res = await fetchLatestRelease(client: client);
      expect(res.latest!.version, '0.6.0');
      expect(res.source, 'jsDelivr');
    });

    test('CDN 走 @latest（tag）而不是会缓存的 @main', () async {
      final client = mock((req) async {
        if (req.url.host == 'api.github.com') throw const SocketException('blocked');
        expect(req.url.path, contains('@latest/'));
        expect(req.url.path, isNot(contains('@main/')));
        return http.Response(
          jsonEncode({'version': '0.6.0'}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      expect((await fetchLatestRelease(client: client)).ok, isTrue);
    });

    test('主 CDN 挂了继续试 Fastly / Gcore 镜像', () async {
      final hosts = <String>[];
      final client = mock((req) async {
        hosts.add(req.url.host);
        if (req.url.host != 'gcore.jsdelivr.net') throw const SocketException('blocked');
        return http.Response(
          jsonEncode({'version': '0.7.0'}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final res = await fetchLatestRelease(client: client);
      expect(res.latest!.version, '0.7.0');
      expect(res.source, 'jsDelivr Gcore');
      expect(hosts, ['api.github.com', 'cdn.jsdelivr.net', 'fastly.jsdelivr.net', 'gcore.jsdelivr.net']);
    });

    test('所有源都失败时给出可读原因，不抛异常', () async {
      final client = mock((req) async => http.Response('nope', 503));
      final res = await fetchLatestRelease(client: client);
      expect(res.ok, isFalse);
      expect(res.error, contains('503'));
    });

    test('仓库还没有 Release 时不崩', () async {
      final client = mock((req) async => http.Response('{}', req.url.host == 'api.github.com' ? 404 : 404));
      final res = await fetchLatestRelease(client: client);
      expect(res.ok, isFalse);
      expect(res.error, contains('还没有发布'));
    });
  });
}
