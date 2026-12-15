import 'dart:typed_data';

import 'ai_client.dart';
import 'models.dart';

class ScanResult {
  final Ticket draft;
  final List<String> warnings;
  final double confidence;
  final String raw;

  const ScanResult({
    required this.draft,
    this.warnings = const [],
    this.confidence = 0,
    this.raw = '',
  });
}

const String _scanSystem = '''
你是彩票票据识别助手，专门读中国福利彩票「双色球」和中国体育彩票「超级大乐透」的实体票照片。
只输出一个 JSON 对象，不要解释、不要 markdown 围栏。字段：
{
  "game": "ssq" 或 "dlt",
  "issue": "期号数字字符串，双色球7位如2026140，大乐透5位如26140，读不到就空字符串",
  "rows": [{"front": [红球或前区号码], "back": [蓝球或后区号码]}],
  "multiplier": 倍数整数,
  "append": 大乐透是否追加(true/false),
  "buyDate": "yyyy-MM-dd 或空字符串",
  "note": "站点名等简短备注，没有就空字符串",
  "confidence": 0到1的识别置信度,
  "warnings": ["需要人工核对的地方"]
}
规则：
1. 双色球每注 6 个红球(1-33) + 1 个蓝球(1-16)；大乐透每注 5 个前区(1-35) + 2 个后区(1-12)。
2. 票上通常有多注（A/B/C/D/E 或 第1注…），每一注单独作为 rows 的一项，按票面顺序。
3. 复式票（红球多于6个 / 前区多于5个 / 蓝球或后区多于标准个数）原样保留全部号码，不要拆分。
4. 号码一律输出整数，不要补零字符串；看不清的号码不要瞎猜，写进 warnings。
5. 「倍」「x2」「2倍」是 multiplier；大乐透票面出现「追加」则 append=true。
6. 如果照片不是这两种彩票，返回 {"game":"","rows":[],"warnings":["照片里不是双色球或大乐透彩票"]}。
7. JSON 必须严格合法：字符串里不要有裸换行，不要留尾逗号。
''';

/// 用视觉模型把彩票照片读成一张待确认的票。
Future<ScanResult> scanTicketPhoto({
  required AiClient client,
  required Uint8List image,
  required String fallbackIssue,
  String hint = '',
}) async {
  final user = StringBuffer('识别这张彩票照片，按系统要求输出 JSON。');
  if (hint.trim().isNotEmpty) user.write('\n补充信息：${hint.trim()}');
  final reply = await client.complete(
    system: _scanSystem,
    user: user.toString(),
    images: [image],
    maxTokens: 3000,
    temperature: 0.1,
    timeout: const Duration(seconds: 120),
  );

  final json = AiClient.extractJson(reply);
  if (json is! Map) {
    final flat = reply.replaceAll(RegExp(r'\s+'), ' ').trim();
    final snippet = flat.length > 80 ? '${flat.substring(0, 80)}…' : flat;
    throw AiException(
      '没读懂模型的回复，换一张更清晰的照片或换个视觉模型试试\n模型原话：$snippet',
      transient: true,
    );
  }

  final warnings = <String>[
    for (final w in (json['warnings'] as List? ?? const []))
      if ('$w'.trim().isNotEmpty) '$w'.trim(),
  ];

  final gameKey = '${json['game'] ?? ''}'.trim();
  if (gameKey != 'ssq' && gameKey != 'dlt') {
    throw AiException(warnings.isNotEmpty ? warnings.first : '这张照片不像双色球或大乐透彩票');
  }
  final game = GameConfig.of(gameKey);

  final rawRows = json['rows'];
  if (rawRows is! List || rawRows.isEmpty) {
    throw AiException('没有识别到号码，试试把票拍平、光线亮一点');
  }

  final rows = <BetRow>[];
  for (var i = 0; i < rawRows.length && rows.length < 20; i++) {
    final r = rawRows[i];
    if (r is! Map) continue;
    final front = _cleanNums(r['front'], game.frontMax);
    final back = _cleanNums(r['back'], game.backMax);
    if (front.length < game.frontPick || back.length < game.backPick) {
      warnings.add('第 ${i + 1} 注号码不全（${front.length}+${back.length}），请手动补齐');
      continue;
    }
    rows.add(BetRow(front: front, back: back));
  }
  if (rows.isEmpty) {
    throw AiException('识别到的号码都不完整，请手动选号或重拍');
  }

  var issue = '${json['issue'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), '');
  if (!RegExp(r'^\d{5,7}$').hasMatch(issue)) {
    issue = fallbackIssue;
    if (issue.isNotEmpty) warnings.add('期号没读清，已填下一期 $issue，请核对');
  }
  if (issue.isEmpty) {
    throw AiException('期号没读到，而且本地还没有开奖数据，请先在开奖页刷新一次');
  }

  var multiplier = _intOf(json['multiplier'], 1);
  if (multiplier < 1 || multiplier > 99) {
    warnings.add('倍数 $multiplier 不合理，已按 1 倍处理');
    multiplier = 1;
  }

  var append = json['append'] == true || '${json['append']}' == 'true';
  if (append && !game.hasAppend) {
    append = false;
    warnings.add('双色球没有追加玩法，已忽略');
  }

  var buyDate = '${json['buyDate'] ?? ''}'.trim();
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(buyDate)) {
    if (buyDate.isNotEmpty) warnings.add('购买日期没读清，已用今天');
    final now = DateTime.now();
    buyDate = '${now.year}-${two(now.month)}-${two(now.day)}';
  }

  final confidence = (json['confidence'] is num)
      ? (json['confidence'] as num).toDouble().clamp(0.0, 1.0)
      : 0.0;
  if (confidence > 0 && confidence < 0.7) {
    warnings.add('模型自评置信度只有 ${(confidence * 100).round()}%，务必逐个号码核对');
  }

  final now = DateTime.now().toIso8601String();
  final draft = Ticket(
    id: 'scan-${DateTime.now().microsecondsSinceEpoch}',
    game: game.key,
    issue: issue,
    rows: rows,
    multiplier: multiplier,
    append: append,
    buyDate: buyDate,
    note: '${json['note'] ?? ''}'.trim(),
    createdAt: now,
    updatedAt: now,
  );

  return ScanResult(
    draft: draft,
    warnings: warnings.toSet().toList(),
    confidence: confidence,
    raw: reply,
  );
}

List<int> _cleanNums(dynamic raw, int max) {
  if (raw is! List) return [];
  final out = <int>{};
  for (final v in raw) {
    final n = _intOf(v, -1);
    if (n >= 1 && n <= max) out.add(n);
  }
  final list = out.toList()..sort();
  return list;
}

int _intOf(dynamic v, int fallback) {
  if (v is int) return v;
  if (v is num) return v.round();
  // 只取开头的数字（含小数），避免把 "1.5" 读成 15。
  final m = RegExp(r'-?\d+(?:\.\d+)?').firstMatch('$v');
  if (m == null) return fallback;
  return num.tryParse(m.group(0)!)?.round() ?? fallback;
}
