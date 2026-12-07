import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class DrawSource {
  final String name;
  final Uri uri;
  final String referer;
  final List<Draw> Function(dynamic json) parse;

  const DrawSource(this.name, this.uri, this.referer, this.parse);
}

/// 官方接口都支持分页，pageSize 最大 100。
/// 双色球的 issueCount 必须 >= pageNo * pageSize，否则后面几页是空的。
Uri drawPageUri(String game, {int pageNo = 1, int pageSize = 60}) {
  final size = pageSize.clamp(1, 100);
  final page = pageNo < 1 ? 1 : pageNo;
  if (game == 'ssq') {
    final count = (page * size).clamp(60, 3000);
    return Uri.parse('https://www.cwl.gov.cn/cwl_admin/front/cwlkj/search/kjxx/findDrawNotice'
        '?name=ssq&issueCount=$count&pageNo=$page&pageSize=$size&systemType=PC');
  }
  return Uri.parse('https://webapi.sporttery.cn/gateway/lottery/getHistoryPageListV1.qry'
      '?gameNo=85&provinceId=0&pageSize=$size&isVerify=1&pageNo=$page');
}

class SyncReport {
  final Map<String, String?> errors;
  final Map<String, int> added;
  final Map<String, int> updated;
  final DateTime at;

  const SyncReport({required this.errors, required this.added, required this.updated, required this.at});

  bool get allFailed => errors.length == GameConfig.all.length;

  String get summary => GameConfig.all
      .map((g) {
        final err = errors[g.key];
        if (err != null) return '${g.name} 同步失败';
        return '${g.name} 新增 ${added[g.key] ?? 0} 期';
      })
      .join('，');
}

const _ua =
    'Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0 Mobile Safari/537.36';

final sources = <String, DrawSource>{
  'ssq': DrawSource(
    '中国福利彩票官网',
    Uri.parse(
        'https://www.cwl.gov.cn/cwl_admin/front/cwlkj/search/kjxx/findDrawNotice?name=ssq&issueCount=60&pageNo=1&pageSize=60&systemType=PC'),
    'https://www.cwl.gov.cn/ygkj/wqkjgg/ssq/',
    parseSsq,
  ),
  'dlt': DrawSource(
    '中国体育彩票官网',
    Uri.parse(
        'https://webapi.sporttery.cn/gateway/lottery/getHistoryPageListV1.qry?gameNo=85&provinceId=0&pageSize=60&isVerify=1&pageNo=1'),
    'https://static.sporttery.cn/',
    parseDlt,
  ),
};

/// 解析金额/数量。保留负号——官方用 `-1` 表示「本期无人中」，调用方据此丢弃。
/// 派奖奖金可能出现 7.5 元这样的半元，四舍五入到元。
int? _int(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.round();
  final raw = '$v'.trim();
  final negative = raw.startsWith('-');
  final cleaned = raw.replaceAll(RegExp(r'[^0-9.]'), '');
  if (cleaned.isEmpty) return null;
  final n = double.tryParse(cleaned);
  if (n == null) return null;
  return negative ? -n.round() : n.round();
}

List<int> _nums(String raw) => raw
    .trim()
    .split(RegExp(r'[\s,，]+'))
    .where((s) => s.isNotEmpty)
    .map((s) => int.tryParse(s.trim()) ?? 0)
    .where((v) => v > 0)
    .toList();

List<Draw> parseSsq(dynamic json) {
  if (json is! Map) throw const FormatException('返回格式异常');
  final list = json['result'];
  if (list is! List) throw FormatException('接口返回：${json['message'] ?? '无数据'}');
  final out = <Draw>[];
  for (final item in list) {
    if (item is! Map) continue;
    final prizes = <int, int>{};
    for (final g in (item['prizegrades'] as List? ?? const [])) {
      if (g is! Map) continue;
      final level = _int(g['type']);
      final amount = _int(g['typemoney']);
      if (level != null && level >= 1 && level <= 6 && amount != null && amount >= 0) {
        prizes[level] = (prizes[level] ?? 0) + amount;
      }
    }
    final red = _nums('${item['red'] ?? ''}');
    final blue = _nums('${item['blue'] ?? ''}');
    if (red.length < 6 || blue.isEmpty) continue;
    out.add(Draw(
      game: 'ssq',
      issue: '${item['code']}',
      date: '${item['date']}'.split('(').first.trim().split(' ').first,
      front: red.take(6).toList()..sort(),
      back: blue.take(1).toList(),
      sales: _int(item['sales']),
      pool: _int(item['poolmoney']),
      prizes: prizes,
    ));
  }
  return out;
}

const _cnDigits = {
  '一': 1,
  '二': 2,
  '三': 3,
  '四': 4,
  '五': 5,
  '六': 6,
  '七': 7,
  '八': 8,
  '九': 9,
};

int? _levelFromName(String name) {
  for (final entry in _cnDigits.entries) {
    if (name.contains(entry.key)) return entry.value;
  }
  final ascii = RegExp(r'(\d)等奖').firstMatch(name);
  if (ascii != null) return int.parse(ascii.group(1)!);
  return null;
}

List<Draw> parseDlt(dynamic json) {
  if (json is! Map) throw const FormatException('返回格式异常');
  final value = json['value'];
  final list = value is Map ? value['list'] : null;
  if (list is! List) throw FormatException('接口返回：${json['errorMessage'] ?? '无数据'}');
  final out = <Draw>[];
  for (final item in list) {
    if (item is! Map) continue;
    final numbers = _nums('${item['lotteryDrawResult'] ?? ''}');
    if (numbers.length < 7) continue; // 5 前区 + 2 后区，缺号的数据直接丢弃
    final front = numbers.take(5).toList()..sort();
    final back = numbers.skip(5).take(2).toList()..sort();

    final prizes = <int, int>{};
    final append = <int, int>{};
    for (final p in (item['prizeLevelList'] as List? ?? const [])) {
      if (p is! Map) continue;
      final name = '${p['prizeLevel'] ?? ''}'.replaceAll(' ', '');
      final level = _levelFromName(name);
      final amount = _int(p['stakeAmountFormat']);
      if (level == null || amount == null || amount <= 0) continue; // -1 = 本期无人中
      // 「X等奖(追加)」「X等奖追加派奖」只给追加投注；
      // 「X等奖基本派奖」「X等奖派奖」人人有份，并进基本奖金。
      final isAppend = name.contains('追加') && !name.contains('基本');
      final target = isAppend ? append : prizes;
      target[level] = (target[level] ?? 0) + amount;
    }

    out.add(Draw(
      game: 'dlt',
      issue: '${item['lotteryDrawNum']}',
      date: '${item['lotteryDrawTime']}'.split(' ').first,
      front: front,
      back: back,
      sales: _int(item['totalSaleAmount']),
      pool: _int(item['poolBalanceAfterdraw']),
      prizes: prizes,
      appendPrizes: append,
    ));
  }
  return out;
}

class LotteryApi {
  final http.Client _client;

  LotteryApi([http.Client? client]) : _client = client ?? http.Client();

  /// [pages] > 1 时连续翻页拉历史，遇到空页或不满页就停。
  Future<List<Draw>> fetch(
    String game, {
    int pageSize = 60,
    int pages = 1,
    void Function(int done, int total)? onProgress,
  }) async {
    final out = <String, Draw>{};
    for (var page = 1; page <= pages; page++) {
      List<Draw> batch;
      try {
        batch = await _fetchPage(game, pageNo: page, pageSize: pageSize);
      } catch (_) {
        if (page == 1) rethrow;
        break; // 历史页拉失败不影响已拿到的部分
      }
      for (final d in batch) {
        out[d.issue] = d;
      }
      onProgress?.call(out.length, pages * pageSize);
      if (batch.length < pageSize) break;
    }
    if (out.isEmpty) throw Exception('${sources[game]!.name} 未返回开奖数据');
    final list = out.values.toList()..sort((a, b) => b.issue.compareTo(a.issue));
    return list;
  }

  Future<List<Draw>> _fetchPage(String game, {required int pageNo, required int pageSize}) async {
    final source = sources[game]!;
    final res = await _client.get(
      drawPageUri(game, pageNo: pageNo, pageSize: pageSize),
      headers: {
        'User-Agent': _ua,
        'Accept': 'application/json, text/plain, */*',
        'Referer': source.referer,
      },
    ).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw Exception('${source.name} HTTP ${res.statusCode}');
    }
    final text = utf8.decode(res.bodyBytes);
    dynamic decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw Exception('${source.name} 返回内容无法解析');
    }
    return source.parse(decoded);
  }

  void close() => _client.close();
}
