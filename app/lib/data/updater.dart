import 'dart:convert';

import 'package:http/http.dart' as http;

/// GitHub 仓库（发布页与 Releases API 都指向这里）。
const kRepoOwner = '1660745802';
const kRepoName = 'lottery';
const kRepoUrl = 'https://github.com/$kRepoOwner/$kRepoName';
const kReleasePage = '$kRepoUrl/releases/latest';

class UpdateInfo {
  final String version; // 不带 v 前缀，如 0.4.0
  final String notes;
  final String pageUrl;
  final String? apkUrl; // 优先 arm64 直链
  final String? publishedAt;

  const UpdateInfo({
    required this.version,
    this.notes = '',
    required this.pageUrl,
    this.apkUrl,
    this.publishedAt,
  });

  Map<String, dynamic> toJson() => {
        'version': version,
        'notes': notes,
        'pageUrl': pageUrl,
        'apkUrl': apkUrl,
        'publishedAt': publishedAt,
      };

  static UpdateInfo? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final v = normalizeVersion('${raw['version'] ?? raw['tag_name'] ?? ''}');
    if (v.isEmpty) return null;
    return UpdateInfo(
      version: v,
      notes: '${raw['notes'] ?? raw['body'] ?? ''}'.trim(),
      pageUrl: '${raw['pageUrl'] ?? raw['html_url'] ?? kReleasePage}',
      apkUrl: raw['apkUrl'] is String && '${raw['apkUrl']}'.isNotEmpty
          ? '${raw['apkUrl']}'
          : null,
      publishedAt: raw['publishedAt'] is String
          ? '${raw['publishedAt']}'
          : (raw['published_at'] is String ? '${raw['published_at']}' : null),
    );
  }
}

/// 去掉 v 前缀与 +build 后缀，只留 x.y.z。
String normalizeVersion(String raw) {
  var v = raw.trim();
  if (v.startsWith('v') || v.startsWith('V')) v = v.substring(1);
  final plus = v.indexOf('+');
  if (plus >= 0) v = v.substring(0, plus);
  final dash = v.indexOf('-');
  if (dash >= 0) v = v.substring(0, dash);
  return v.trim();
}

/// 返回 >0 表示 a 比 b 新。非数字段按 0 处理。
int compareVersions(String a, String b) {
  final pa = normalizeVersion(a).split('.');
  final pb = normalizeVersion(b).split('.');
  for (var i = 0; i < 3; i++) {
    final va = i < pa.length ? int.tryParse(pa[i]) ?? 0 : 0;
    final vb = i < pb.length ? int.tryParse(pb[i]) ?? 0 : 0;
    if (va != vb) return va.compareTo(vb);
  }
  return 0;
}

class UpdateCheck {
  final UpdateInfo? latest;
  final String? error;
  final String? source; // 命中的源，便于排查
  const UpdateCheck({this.latest, this.error, this.source});
  bool get ok => latest != null;
}

const _ua = 'piaojia-app';
const _timeout = Duration(seconds: 12);

/// 版本源，按顺序试。
///
/// jsDelivr 的 `@main` 会缓存分支内容（加 query 也刷不掉），发新版后可能长时间
/// 停在旧版本；`@latest` 解析的是最新 release 的 tag，跟着发布走，所以优先用它。
const _cdnSources = <(String, String)>[
  ('jsDelivr', 'https://cdn.jsdelivr.net/gh/$kRepoOwner/$kRepoName@latest/latest.json'),
  ('jsDelivr Fastly', 'https://fastly.jsdelivr.net/gh/$kRepoOwner/$kRepoName@latest/latest.json'),
  ('jsDelivr Gcore', 'https://gcore.jsdelivr.net/gh/$kRepoOwner/$kRepoName@latest/latest.json'),
];

/// 先问 GitHub Releases API；连不上时依次退回国内可直连的 CDN 版本清单。
Future<UpdateCheck> fetchLatestRelease({http.Client? client}) async {
  final http.Client c = client ?? http.Client();
  final errors = <String>[];
  try {
    try {
      final res = await c.get(
        Uri.parse('https://api.github.com/repos/$kRepoOwner/$kRepoName/releases/latest'),
        headers: const {'User-Agent': _ua, 'Accept': 'application/vnd.github+json'},
      ).timeout(_timeout);
      if (res.statusCode == 200) {
        final raw = jsonDecode(utf8.decode(res.bodyBytes));
        if (raw is Map) {
          final info = UpdateInfo.fromJson({
            ...Map<String, dynamic>.from(raw),
            'apkUrl': _pickApk(raw['assets']),
          });
          if (info != null) return UpdateCheck(latest: info, source: 'GitHub');
          errors.add('发布信息格式不正确');
        }
      } else if (res.statusCode == 404) {
        errors.add('仓库还没有发布任何版本');
      } else {
        errors.add('GitHub 返回 ${res.statusCode}');
      }
    } catch (err) {
      errors.add('GitHub 连接失败');
    }

    for (final (name, url) in _cdnSources) {
      try {
        final res = await c.get(Uri.parse(url), headers: const {'User-Agent': _ua}).timeout(_timeout);
        if (res.statusCode == 200) {
          final info = UpdateInfo.fromJson(jsonDecode(utf8.decode(res.bodyBytes)));
          if (info != null) return UpdateCheck(latest: info, source: name);
          errors.add('$name 版本清单格式不正确');
        } else {
          errors.add('$name 返回 ${res.statusCode}');
        }
      } catch (err) {
        errors.add('$name 连接失败');
      }
    }
    return UpdateCheck(error: errors.join('；'));
  } finally {
    if (client == null) c.close();
  }
}

/// 优先 arm64 包，其次 universal，最后任意 apk。
String? _pickApk(dynamic assets) {
  if (assets is! List) return null;
  final urls = <String>[
    for (final a in assets)
      if (a is Map && '${a['name']}'.toLowerCase().endsWith('.apk'))
        '${a['browser_download_url'] ?? ''}',
  ].where((u) => u.isNotEmpty).toList();
  if (urls.isEmpty) return null;
  String? match(String key) {
    for (final u in urls) {
      if (u.toLowerCase().contains(key)) return u;
    }
    return null;
  }
  return match('arm64') ?? match('universal') ?? urls.first;
}
