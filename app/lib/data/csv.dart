import 'dart:convert';
import 'dart:io';

import 'package:fast_gbk/fast_gbk.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

import 'models.dart';

const csvHeader = ['游戏', '期号', '号码', '倍数', '追加', '购买日期', '备注', '已兑奖'];

String _csvCell(String value, {bool forceQuote = false}) {
  final needsQuote = forceQuote || value.contains(RegExp(r'[",\n\r]'));
  final escaped = value.replaceAll('"', '""');
  return needsQuote ? '"$escaped"' : escaped;
}

String ticketsToCsv(List<Ticket> tickets) {
  final buffer = StringBuffer('\uFEFF');
  buffer.writeln(csvHeader.join(','));
  for (final t in tickets) {
    final bets = t.rows.map((r) => r.display).join('; ');
    buffer.writeln([
      _csvCell(t.game == GameConfig.ssq.key ? '双色球' : '大乐透'),
      _csvCell(t.issue),
      _csvCell(bets, forceQuote: true),
      _csvCell('${t.multiplier}'),
      _csvCell(t.append ? '是' : '否'),
      _csvCell(t.buyDate ?? ''),
      _csvCell(t.note),
      _csvCell(t.claimed ? '是' : '否'),
    ].join(','));
  }
  return buffer.toString();
}

List<List<String>> parseCsv(String input) {
  final text = input.startsWith('\uFEFF') ? input.substring(1) : input;
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var inQuotes = false;

  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(ch);
      }
      continue;
    }
    if (ch == '"') {
      inQuotes = true;
    } else if (ch == ',') {
      row.add(field.toString());
      field.clear();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(field.toString());
      field.clear();
      if (row.any((c) => c.trim().isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      field.write(ch);
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString());
    if (row.any((c) => c.trim().isNotEmpty)) rows.add(row);
  }
  return rows;
}

int _headerIndex(List<String> header, List<String> candidates) {
  for (var i = 0; i < header.length; i++) {
    final h = header[i].trim().replaceAll(RegExp(r'[\s_*]'), '');
    for (final c in candidates) {
      if (h.contains(c)) return i;
    }
  }
  return -1;
}

/// 按分隔符切词，整段解析：避免把 "123" 误拆成 12 和 3，
/// 同时兼容全角数字、逗号、顿号等写法。
List<int> _parseNumbers(String raw) {
  final normalized = raw.replaceAllMapped(
    RegExp(r'[\uFF10-\uFF19]'),
    (m) => String.fromCharCode(m.group(0)!.codeUnitAt(0) - 0xFEE0),
  );
  return normalized
      .split(RegExp(r'[^0-9]+'))
      .where((s) => s.isNotEmpty)
      .map(int.parse)
      .where((v) => v > 0 && v <= 99)
      .toList();
}

({List<dynamic> tickets, List<String> errors}) csvToTickets(String input) {
  final rows = parseCsv(input);
  final errors = <String>[];
  final tickets = <dynamic>[];
  if (rows.isEmpty) return (tickets: tickets, errors: ['文件为空']);

  var start = 0;
  var header = rows.first.map((c) => c.trim()).toList();
  if (!header.any((h) => h.contains('期号'))) {
    header = csvHeader;
  } else {
    start = 1;
  }

  final gameIdx = _headerIndex(header, ['游戏', '彩种']);
  final issueIdx = _headerIndex(header, ['期号']);
  final betIdx = _headerIndex(header, ['号码', '投注内容']);
  final frontIdx = _headerIndex(header, ['红球', '前区']);
  final backIdx = _headerIndex(header, ['蓝球', '后区']);
  final multiIdx = _headerIndex(header, ['倍数']);
  final appendIdx = _headerIndex(header, ['追加']);
  final dateIdx = _headerIndex(header, ['购买日期', '日期']);
  final noteIdx = _headerIndex(header, ['备注']);
  final claimedIdx = _headerIndex(header, ['已兑奖', '兑奖']);

  String cell(List<String> row, int idx) => idx >= 0 && idx < row.length ? row[idx].trim() : '';

  for (var i = start; i < rows.length; i++) {
    final row = rows[i];
    final gameRaw = cell(row, gameIdx);
    final game = gameRaw.contains('大乐透') || gameRaw.toLowerCase() == 'dlt'
        ? GameConfig.dlt
        : gameRaw.contains('双色球') || gameRaw.isEmpty || gameRaw.toLowerCase() == 'ssq'
            ? GameConfig.ssq
            : null;
    if (game == null) {
      errors.add('第 ${i + 1} 行：未知彩种「$gameRaw」');
      continue;
    }
    final issue = cell(row, issueIdx);
    final rawBets = <String>[];
    if (betIdx >= 0) {
      rawBets.addAll(cell(row, betIdx).split(RegExp(r'[;；]')).where((s) => s.trim().isNotEmpty));
    } else {
      final fronts = cell(row, frontIdx).split(RegExp(r'[;；]'));
      final backs = cell(row, backIdx).split(RegExp(r'[;；]'));
      for (var b = 0; b < fronts.length; b++) {
        final back = b < backs.length ? backs[b] : '';
        if (fronts[b].trim().isEmpty) continue;
        rawBets.add('${fronts[b]} + $back');
      }
    }
    if (rawBets.isEmpty) {
      errors.add('第 ${i + 1} 行：缺少号码');
      continue;
    }
    final bets = <Map<String, dynamic>>[];
    for (final bet in rawBets) {
      final parts = bet.split(RegExp(r'[+＋|]'));
      final front = _parseNumbers(parts.first);
      final back = parts.length > 1 ? _parseNumbers(parts.sublist(1).join(' ')) : <int>[];
      if (front.isEmpty) {
        errors.add('第 ${i + 1} 行：号码无法识别「$bet」');
        continue;
      }
      bets.add({'front': front, 'back': back});
    }
    if (bets.isEmpty) continue;
    final multiplier = int.tryParse(cell(row, multiIdx).replaceAll(RegExp(r'[^0-9]'), '')) ?? 1;
    final appendRaw = cell(row, appendIdx);
    final claimedRaw = cell(row, claimedIdx);
    tickets.add({
      'game': game.key,
      'issue': issue,
      'rows': bets,
      'multiplier': multiplier,
      'append': appendRaw == '是' || appendRaw.toLowerCase() == 'true' || appendRaw == '1',
      'buyDate': cell(row, dateIdx),
      'note': cell(row, noteIdx),
      'claimed': claimedRaw == '是' || claimedRaw.toLowerCase() == 'true' || claimedRaw == '1',
      'createdAt': DateTime.now().toIso8601String(),
    });
  }
  return (tickets: tickets, errors: errors);
}

/// 从 JSON 备份 / 数组 / 单个对象中提取票据列表。
List<dynamic> extractTicketsFromJson(dynamic data) {
  if (data is List) return data;
  if (data is Map) {
    final tickets = data['tickets'];
    if (tickets is List) return tickets;
    if (data.containsKey('rows')) return [data];
  }
  return const [];
}

Future<String> exportCsvToTemp(List<Ticket> tickets) async {
  final text = ticketsToCsv(tickets);
  final file = File('${Directory.systemTemp.path}/票夹-${_stamp()}.csv');
  await file.writeAsString(text, flush: true);
  return file.path;
}

Future<String> exportJsonToTemp(List<Ticket> tickets) async {
  final text = const JsonEncoder.withIndent('  ').convert({
    'app': 'piaojia',
    'version': 1,
    'exportedAt': DateTime.now().toIso8601String(),
    'tickets': tickets.map((t) => t.toJson()).toList(),
  });
  final file = File('${Directory.systemTemp.path}/票夹备份-${_stamp()}.json');
  await file.writeAsString(text, flush: true);
  return file.path;
}

String _stamp() {
  final now = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${now.year}${two(now.month)}${two(now.day)}-${two(now.hour)}${two(now.minute)}';
}

Future<void> shareFile(String path, {String? subject}) async {
  await SharePlus.instance.share(ShareParams(files: [XFile(path)], subject: subject));
}

Future<PickedFile?> pickImportFile() async {
  final files = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['csv', 'json', 'txt'],
  );
  if (files.isEmpty) return null;
  final file = files.first;
  final bytes = await file.readAsBytes();
  // Excel 在中文 Windows 上导出的 CSV 常是 GBK：先按 UTF-8 严格解，失败再按 GBK。
  String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    text = gbk.decode(bytes, allowMalformed: true);
  }
  return PickedFile(name: file.name, content: text.startsWith('\uFEFF') ? text.substring(1) : text);
}

class PickedFile {
  final String name;
  final String content;
  const PickedFile({required this.name, required this.content});

  bool get isJson => name.toLowerCase().endsWith('.json');
}
