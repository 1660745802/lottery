/// 彩种定义与全部玩法/奖级计算。纯 Dart，无外部依赖，便于单独测试。
enum GameKind { ssq, dlt }

class GameConfig {
  final GameKind kind;
  final String name;
  final String shortName;
  final int frontMax;
  final int frontPick;
  final int backMax;
  final int backPick;
  final String frontLabel;
  final String backLabel;
  final List<int> drawWeekdays; // 1=Mon ... 7=Sun
  final String drawTime;
  final int price;
  final int appendPrice;

  const GameConfig({
    required this.kind,
    required this.name,
    required this.shortName,
    required this.frontMax,
    required this.frontPick,
    required this.backMax,
    required this.backPick,
    required this.frontLabel,
    required this.backLabel,
    required this.drawWeekdays,
    required this.drawTime,
    required this.price,
    required this.appendPrice,
  });

  bool get hasAppend => kind == GameKind.dlt;

  String get key => kind.name;

  static const ssq = GameConfig(
    kind: GameKind.ssq,
    name: '双色球',
    shortName: '双色球',
    frontMax: 33,
    frontPick: 6,
    backMax: 16,
    backPick: 1,
    frontLabel: '红球',
    backLabel: '蓝球',
    drawWeekdays: [2, 4, 7],
    drawTime: '21:15',
    price: 2,
    appendPrice: 2,
  );

  static const dlt = GameConfig(
    kind: GameKind.dlt,
    name: '大乐透',
    shortName: '大乐透',
    frontMax: 35,
    frontPick: 5,
    backMax: 12,
    backPick: 2,
    frontLabel: '前区',
    backLabel: '后区',
    drawWeekdays: [1, 3, 6],
    drawTime: '21:25',
    price: 2,
    appendPrice: 3,
  );

  static const all = [ssq, dlt];

  static GameConfig of(String key) =>
      all.firstWhere((g) => g.key == key, orElse: () => ssq);

  static const weekdayNames = ['', '周一', '周二', '周三', '周四', '周五', '周六', '周日'];

  String get drawDayText => drawWeekdays.map((d) => weekdayNames[d]).join(' · ');
}

/// 容忍外来备份里的 "07" / 7.0 这类写法。
List<int> _intList(dynamic raw) => [
      for (final v in (raw is List ? raw : const []))
        if (v is num) v.round() else if (int.tryParse('$v') != null) int.parse('$v'),
    ];

class Draw {
  final String game;
  final String issue;
  final String date; // yyyy-MM-dd
  final List<int> front;
  final List<int> back;
  final int? sales;
  final int? pool;
  /// 奖级 -> 基本单注奖金（元）。大乐透的派奖金额已合并进对应奖级。
  final Map<int, int> prizes;
  /// 奖级 -> 追加单注奖金（元，仅大乐透）
  final Map<int, int> appendPrizes;

  const Draw({
    required this.game,
    required this.issue,
    required this.date,
    required this.front,
    required this.back,
    this.sales,
    this.pool,
    this.prizes = const {},
    this.appendPrizes = const {},
  });

  Map<String, dynamic> toJson() => {
        'game': game,
        'issue': issue,
        'date': date,
        'front': front,
        'back': back,
        if (sales != null) 'sales': sales,
        if (pool != null) 'pool': pool,
        'prizes': prizes.map((k, v) => MapEntry('$k', v)),
        if (appendPrizes.isNotEmpty)
          'append': appendPrizes.map((k, v) => MapEntry('$k', v)),
      };

  static Draw fromJson(Map<String, dynamic> j) {
    Map<int, int> levels(dynamic raw) {
      final out = <int, int>{};
      if (raw is Map) {
        raw.forEach((k, v) {
          final level = int.tryParse('$k');
          final amount = (v is num) ? v.round() : int.tryParse('$v');
          if (level != null && amount != null) out[level] = amount;
        });
      }
      return out;
    }

    return Draw(
      game: '${j['game']}',
      issue: '${j['issue']}',
      date: '${j['date']}',
      front: _intList(j['front']),
      back: _intList(j['back']),
      sales: j['sales'] is num ? (j['sales'] as num).round() : null,
      pool: j['pool'] is num ? (j['pool'] as num).round() : null,
      prizes: levels(j['prizes']),
      appendPrizes: levels(j['append']),
    );
  }

  int get weekday {
    final parsed = DateTime.tryParse(date);
    return parsed?.weekday ?? 0;
  }

  /// 大乐透旧规（九奖级）：官方公告里出现八/九等奖即为旧规期。
  bool get legacyRules =>
      game == 'dlt' && (prizes.containsKey(9) || prizes.containsKey(8));

  String get dateShort {
    final parts = date.split('-');
    if (parts.length == 3) return '${parts[1]}-${parts[2]}';
    return date;
  }
}

class BetRow {
  final List<int> front;
  final List<int> back;

  const BetRow({required this.front, required this.back});

  Map<String, dynamic> toJson() => {'front': front, 'back': back};

  static BetRow fromJson(Map<String, dynamic> j) => BetRow(
        front: [for (final v in (j['front'] as List? ?? [])) v as int]..sort(),
        back: [for (final v in (j['back'] as List? ?? [])) v as int]..sort(),
      );

  String get display {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${front.map(two).join(' ')} + ${back.map(two).join(' ')}';
  }
}

class Ticket {
  final String id;
  final String game;
  final String issue;
  final List<BetRow> rows;
  final int multiplier;
  final bool append;
  final String? buyDate;
  final String note;
  final bool claimed;
  final String createdAt;
  final String updatedAt;

  const Ticket({
    required this.id,
    required this.game,
    required this.issue,
    required this.rows,
    this.multiplier = 1,
    this.append = false,
    this.buyDate,
    this.note = '',
    this.claimed = false,
    required this.createdAt,
    required this.updatedAt,
  });

  GameConfig get config => GameConfig.of(game);

  int get betCount => rows.fold(0, (sum, r) => sum + betCountOf(config, r));

  int get cost {
    final unit = append ? config.appendPrice : config.price;
    return unit * betCount * multiplier;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'game': game,
        'issue': issue,
        'rows': rows.map((r) => r.toJson()).toList(),
        'multiplier': multiplier,
        'append': append,
        'buyDate': buyDate,
        'note': note,
        'claimed': claimed,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  static Ticket fromJson(Map<String, dynamic> j) => Ticket(
        id: '${j['id']}',
        game: '${j['game']}',
        issue: '${j['issue']}',
        rows: [for (final r in (j['rows'] as List? ?? [])) BetRow.fromJson(r as Map<String, dynamic>)],
        multiplier: (j['multiplier'] as num?)?.toInt() ?? 1,
        append: j['append'] == true,
        buyDate: j['buyDate']?.toString(),
        note: '${j['note'] ?? ''}',
        claimed: j['claimed'] == true,
        createdAt: '${j['createdAt']}',
        updatedAt: '${j['updatedAt']}',
      );

  String get signature {
    final rowsKey = (rows.map((r) => '${r.front.join(',')}|${r.back.join(',')}').toList()..sort()).join(';');
    return '$game|$issue|$rowsKey|$multiplier|$append';
  }

  String get titleIssue => issue;
}

int binom(int n, int k) {
  if (k < 0 || k > n) return 0;
  var result = 1;
  for (var i = 1; i <= k; i++) {
    result = result * (n - k + i) ~/ i;
  }
  return result;
}

int betCountOf(GameConfig config, BetRow row) =>
    binom(row.front.length, config.frontPick) * binom(row.back.length, config.backPick);

/// 命中数 -> 奖级，0 表示未中奖。
/// [legacy] 为大乐透 2026 年之前的九奖级旧规。
int prizeLevel(GameConfig config, int frontHits, int backHits, {bool legacy = false}) {
  if (config.kind == GameKind.ssq) {
    if (frontHits == 6 && backHits == 1) return 1;
    if (frontHits == 6) return 2;
    if (frontHits == 5 && backHits == 1) return 3;
    if (frontHits == 5 || (frontHits == 4 && backHits == 1)) return 4;
    if (frontHits == 4 || (frontHits == 3 && backHits == 1)) return 5;
    if (backHits == 1) return 6;
    return 0;
  }
  if (legacy) {
    // 旧规：1=5+2 2=5+1 3=5+0 4=4+2 5=4+1 6=3+2 7=4+0 8=3+1|2+2 9=其余
    if (frontHits == 5 && backHits == 2) return 1;
    if (frontHits == 5 && backHits == 1) return 2;
    if (frontHits == 5) return 3;
    if (frontHits == 4 && backHits == 2) return 4;
    if (frontHits == 4 && backHits == 1) return 5;
    if (frontHits == 3 && backHits == 2) return 6;
    if (frontHits == 4) return 7;
    if ((frontHits == 3 && backHits == 1) || (frontHits == 2 && backHits == 2)) return 8;
    if (frontHits == 3 ||
        (frontHits == 2 && backHits == 1) ||
        (frontHits == 1 && backHits == 2) ||
        backHits == 2) {
      return 9;
    }
    return 0;
  }
  // 大乐透（2026 起 7 个奖级）
  if (frontHits == 5 && backHits == 2) return 1;
  if (frontHits == 5 && backHits == 1) return 2;
  if (frontHits == 5 || (frontHits == 4 && backHits == 2)) return 3;
  if (frontHits == 4 && backHits == 1) return 4;
  if (frontHits == 4 || (frontHits == 3 && backHits == 2)) return 5;
  if ((frontHits == 3 && backHits == 1) || (frontHits == 2 && backHits == 2)) return 6;
  if (frontHits == 3 ||
      (frontHits == 2 && backHits == 1) ||
      (frontHits == 1 && backHits == 2) ||
      backHits == 2) {
    return 7;
  }
  return 0;
}

const ssqLevelNames = {
  1: '一等奖',
  2: '二等奖',
  3: '三等奖',
  4: '四等奖',
  5: '五等奖',
  6: '六等奖',
};

const dltLevelNames = {
  1: '一等奖',
  2: '二等奖',
  3: '三等奖',
  4: '四等奖',
  5: '五等奖',
  6: '六等奖',
  7: '七等奖',
  8: '八等奖',
  9: '九等奖',
};

const ssqLevelOdds = {
  1: '1/17,721,088',
  2: '1/1,181,406',
  3: '1/109,389',
  4: '1/4,380',
  5: '1/260',
  6: '1/14',
};

String levelName(GameConfig config, int level) =>
    config.kind == GameKind.ssq ? (ssqLevelNames[level] ?? '') : (dltLevelNames[level] ?? '');

const defaultPrizes = {
  GameKind.ssq: {1: 0, 2: 0, 3: 3000, 4: 200, 5: 10, 6: 5},
  GameKind.dlt: {1: 0, 2: 0, 3: 5000, 4: 300, 5: 150, 6: 15, 7: 5},
};

/// 大乐透 2026 年之前的固定奖金额。
const legacyDltPrizes = {1: 0, 2: 0, 3: 10000, 4: 3000, 5: 300, 6: 200, 7: 100, 8: 15, 9: 5};

class RowResult {
  final int frontHits;
  final int backHits;

  /// 这一行里最高的奖级（0 = 全未中）。
  final int level;

  /// 这一行展开成单注后的总注数（复式 > 1）。
  final int bets;

  /// 奖级 -> 中奖注数（不含倍数）。
  final Map<int, int> levelCounts;

  /// 这一行的总奖金（已乘倍数）。
  final int amount;
  final int multiplier;

  const RowResult({
    required this.frontHits,
    required this.backHits,
    required this.level,
    required this.bets,
    required this.levelCounts,
    required this.amount,
    required this.multiplier,
  });

  int get winBets => levelCounts.values.fold(0, (a, b) => a + b);
}

class TicketResult {
  final bool pending;
  final int totalAmount;
  final int bestLevel;
  final List<RowResult> rows;

  const TicketResult({
    required this.pending,
    required this.totalAmount,
    required this.bestLevel,
    required this.rows,
  });

  bool get won => !pending && bestLevel > 0;

  static const waiting = TicketResult(pending: true, totalAmount: 0, bestLevel: 0, rows: []);
}

/// 对奖。复式票按超几何分布展开成每一注分别计奖，不枚举组合。
///
/// 一行选 F 个前区 + B 个后区，命中 fh / bh 个，则命中 f 个前区、b 个后区的单注有
/// C(fh,f)·C(F-fh, pickF-f)·C(bh,b)·C(B-bh, pickB-b) 注。
TicketResult evaluate(Ticket ticket, Draw? draw) {
  if (draw == null) return TicketResult.waiting;
  final config = ticket.config;
  final frontSet = draw.front.toSet();
  final backSet = draw.back.toSet();
  final legacy = draw.legacyRules;
  final defaults = legacy ? legacyDltPrizes : defaultPrizes[config.kind]!;
  // 追加比例：2019-04 起 80%，之前 60%。官方给了追加奖金就用官方值。
  final appendRatio = draw.date.compareTo('2019-04-01') >= 0 ? 0.8 : 0.6;
  var total = 0;
  var best = 0;
  final results = <RowResult>[];

  for (final row in ticket.rows) {
    final fh = row.front.where(frontSet.contains).length;
    final bh = row.back.where(backSet.contains).length;
    final counts = <int, int>{};
    var rowAmount = 0;
    var rowBest = 0;
    var bets = 0;

    for (var f = 0; f <= fh; f++) {
      final missF = config.frontPick - f;
      if (missF < 0 || missF > row.front.length - fh) continue;
      final waysF = binom(fh, f) * binom(row.front.length - fh, missF);
      if (waysF == 0) continue;
      for (var b = 0; b <= bh; b++) {
        final missB = config.backPick - b;
        if (missB < 0 || missB > row.back.length - bh) continue;
        final ways = waysF * binom(bh, b) * binom(row.back.length - bh, missB);
        if (ways == 0) continue;
        bets += ways;
        final level = prizeLevel(config, f, b, legacy: legacy);
        if (level == 0) continue;
        // 一、二等奖是浮动奖，官方缺数据时按 0 计，UI 会标注「浮动奖」。
        final base = draw.prizes[level] ?? defaults[level] ?? 0;
        var amount = base;
        if (config.hasAppend && ticket.append && level <= 2) {
          amount += draw.appendPrizes[level] ?? (base * appendRatio).round();
        }
        if (amount <= 0) continue;
        counts[level] = (counts[level] ?? 0) + ways;
        rowAmount += amount * ways;
        if (rowBest == 0 || level < rowBest) rowBest = level;
      }
    }

    total += rowAmount * ticket.multiplier;
    if (rowBest > 0 && (best == 0 || rowBest < best)) best = rowBest;
    results.add(RowResult(
      frontHits: fh,
      backHits: bh,
      level: rowBest,
      bets: bets,
      levelCounts: counts,
      amount: rowAmount * ticket.multiplier,
      multiplier: ticket.multiplier,
    ));
  }

  return TicketResult(pending: false, totalAmount: total, bestLevel: best, rows: results);
}

String two(int v) => v.toString().padLeft(2, '0');

String formatMoney(num value, {bool sign = false}) {
  final v = value.round();
  final neg = v < 0;
  final s = v.abs().toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
  final prefix = neg ? '-' : (sign && v > 0 ? '+' : '');
  return '$prefix$s';
}

String formatCompact(num value) {
  if (value >= 100000000) return '${(value / 100000000).toStringAsFixed(2)}亿';
  if (value >= 10000) return '${(value / 10000).toStringAsFixed(value >= 1000000 ? 0 : 1)}万';
  return formatMoney(value);
}

String nextIssue(GameConfig config, String? latestIssue) {
  final digits = config.kind == GameKind.ssq ? 7 : 5;
  final base = latestIssue ?? '${DateTime.now().year}001';
  if (base.length < 4) return '${DateTime.now().year}001'.substring(0, digits);
  final head = base.substring(0, base.length - 3);
  final tail = int.tryParse(base.substring(base.length - 3)) ?? 0;
  if (tail >= 999) {
    // 跨年：年份 +1，期号回到 001。
    final year = int.tryParse(head);
    if (year != null) return '${year + 1}001';
  }
  return '$head${(tail + 1).toString().padLeft(3, '0')}'.padLeft(digits, '0');
}

DateTime? nextDrawDate(GameConfig config, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final parts = config.drawTime.split(':');
  final hour = int.parse(parts[0]);
  final minute = int.parse(parts[1]);
  for (var i = 0; i <= 8; i++) {
    final day = today.add(Duration(days: i));
    if (!config.drawWeekdays.contains(day.weekday)) continue;
    final at = DateTime(day.year, day.month, day.day, hour, minute);
    if (at.isAfter(now)) return at;
  }
  return null;
}

