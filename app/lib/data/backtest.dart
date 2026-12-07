import 'dart:math';

import 'models.dart';
import 'strategies.dart';

/// 回测：拿真实历史开奖，按「只用当期之前的数据」重放各种选号策略。
/// 结论通常是：各策略回报率互相接近，也接近随机——这正是彩票独立随机的证据。
class BacktestConfig {
  final String game;
  final int periods;
  final int betsPerPeriod;
  final int window;
  final int seed;
  final List<PickStrategy> strategies;

  const BacktestConfig({
    required this.game,
    this.periods = 100,
    this.betsPerPeriod = 5,
    this.window = 30,
    this.seed = 20260101,
    this.strategies = PickStrategy.values,
  });

  GameConfig get config => GameConfig.of(game);
}

class BacktestPeriod {
  final String issue;
  final String date;
  final int cost;
  final int prize;
  final int bestLevel;
  final int hitBets;

  const BacktestPeriod({
    required this.issue,
    required this.date,
    required this.cost,
    required this.prize,
    required this.bestLevel,
    required this.hitBets,
  });

  int get net => prize - cost;
}

class StrategyReport {
  final PickStrategy strategy;
  final int cost;
  final int prize;
  final int bets;
  final int winBets;
  final int hitPeriods;
  final Map<int, int> levelCounts;
  final List<BacktestPeriod> timeline;

  const StrategyReport({
    required this.strategy,
    required this.cost,
    required this.prize,
    required this.bets,
    required this.winBets,
    required this.hitPeriods,
    required this.levelCounts,
    required this.timeline,
  });

  int get net => prize - cost;
  double get roi => cost == 0 ? 0 : prize / cost;
  double get betHitRate => bets == 0 ? 0 : winBets / bets;
  double get periodHitRate => timeline.isEmpty ? 0 : hitPeriods / timeline.length;

  int get bestLevel =>
      levelCounts.keys.isEmpty ? 0 : levelCounts.keys.reduce((a, b) => a < b ? a : b);

  BacktestPeriod? get bestPeriod {
    if (timeline.isEmpty) return null;
    return timeline.reduce((a, b) => a.prize >= b.prize ? a : b);
  }

  /// 累计净收益曲线（按时间正序）。
  List<int> get curve {
    var sum = 0;
    return [for (final p in timeline.reversed) sum += p.net];
  }

  int get maxDrawdown {
    var peak = 0;
    var worst = 0;
    for (final v in curve) {
      if (v > peak) peak = v;
      final drop = peak - v;
      if (drop > worst) worst = drop;
    }
    return worst;
  }
}

class BacktestReport {
  final BacktestConfig config;
  final int sample;
  final String fromIssue;
  final String toIssue;
  final String fromDate;
  final String toDate;
  final List<StrategyReport> reports;
  final double fixedExpectation;

  const BacktestReport({
    required this.config,
    required this.sample,
    required this.fromIssue,
    required this.toIssue,
    required this.fromDate,
    required this.toDate,
    required this.reports,
    required this.fixedExpectation,
  });

  StrategyReport? get baseline {
    for (final r in reports) {
      if (r.strategy == PickStrategy.random) return r;
    }
    return null;
  }

  StrategyReport get best => reports.reduce((a, b) => a.prize >= b.prize ? a : b);

  StrategyReport get worst => reports.reduce((a, b) => a.prize <= b.prize ? a : b);

  /// 各策略回报率的极差，用来直观说明「差别很小」。
  double get roiSpread {
    if (reports.isEmpty) return 0;
    final values = reports.map((r) => r.roi).toList()..sort();
    return values.last - values.first;
  }
}

/// 固定奖（不含一、二等奖浮动部分）的理论期望，单位：元/注。
/// 用超几何分布精确算，不抽样。
double fixedPrizeExpectation(GameConfig game, Map<int, int> prizes, {bool legacy = false}) {
  final defaults = legacy ? legacyDltPrizes : defaultPrizes[game.kind]!;
  final frontTotal = binom(game.frontMax, game.frontPick);
  if (frontTotal <= 0) return 0;
  final backTotal = binom(game.backMax, game.backPick);
  var expected = 0.0;
  for (var fh = 0; fh <= game.frontPick; fh++) {
    final frontWays = binom(game.frontPick, fh) * binom(game.frontMax - game.frontPick, game.frontPick - fh);
    if (frontWays <= 0) continue;
    for (var bh = 0; bh <= game.backPick; bh++) {
      final backWays = binom(game.backPick, bh) * binom(game.backMax - game.backPick, game.backPick - bh);
      if (backWays <= 0) continue;
      final level = prizeLevel(game, fh, bh, legacy: legacy);
      if (level <= 2) continue; // 一二等奖浮动，单独说明
      final amount = prizes[level] ?? defaults[level] ?? 0;
      if (amount <= 0) continue;
      final p = (frontWays / frontTotal) * (backWays / backTotal);
      expected += p * amount;
    }
  }
  return expected;
}

/// 在 isolate 里跑，避免卡 UI。draws 需按新→旧排序。
BacktestReport _run(BacktestConfig args, GameConfig game, List<Draw> draws) {
  final usable = draws.length - args.window;
  final sample = usable <= 0 ? 0 : min(args.periods, usable);
  final reports = <StrategyReport>[];
  final unitCost = game.price * args.betsPerPeriod;

  for (final strategy in args.strategies) {
    var cost = 0;
    var prize = 0;
    var bets = 0;
    var winBets = 0;
    var hitPeriods = 0;
    final levels = <int, int>{};
    final timeline = <BacktestPeriod>[];

    for (var i = 0; i < sample; i++) {
      final target = draws[i];
      final history = draws.sublist(i + 1, i + 1 + args.window);
      final stats = DrawStats.of(game, history, window: args.window);
      final picks = localPicks(game, stats, strategy, count: args.betsPerPeriod, seed: args.seed + i * 31);
      if (picks.isEmpty) continue;

      final ticket = Ticket(
        id: 'bt-$i',
        game: game.key,
        issue: target.issue,
        rows: [for (final p in picks) p.row],
        createdAt: target.date,
        updatedAt: target.date,
      );
      final result = evaluate(ticket, target);
      var periodHits = 0;
      for (final row in result.rows) {
        bets++;
        if (row.level > 0) {
          winBets++;
          periodHits++;
          levels[row.level] = (levels[row.level] ?? 0) + 1;
        }
      }
      cost += unitCost;
      prize += result.totalAmount;
      if (periodHits > 0) hitPeriods++;
      timeline.add(BacktestPeriod(
        issue: target.issue,
        date: target.date,
        cost: unitCost,
        prize: result.totalAmount,
        bestLevel: result.bestLevel,
        hitBets: periodHits,
      ));
    }

    reports.add(StrategyReport(
      strategy: strategy,
      cost: cost,
      prize: prize,
      bets: bets,
      winBets: winBets,
      hitPeriods: hitPeriods,
      levelCounts: levels,
      timeline: timeline,
    ));
  }

  // 逐期算期望再平均：旧规期（九奖级）和新规期的奖级定义不同，不能把奖金混在一起。
  var expSum = 0.0;
  final counted = draws.take(max(sample, 0)).toList();
  for (final d in counted) {
    expSum += fixedPrizeExpectation(game, d.prizes, legacy: d.legacyRules);
  }
  final expectation = counted.isEmpty ? 0.0 : expSum / counted.length;

  return BacktestReport(
    config: args,
    sample: sample,
    fromIssue: sample == 0 ? '' : draws[sample - 1].issue,
    toIssue: sample == 0 ? '' : draws.first.issue,
    fromDate: sample == 0 ? '' : draws[sample - 1].date,
    toDate: sample == 0 ? '' : draws.first.date,
    reports: reports,
    fixedExpectation: expectation,
  );
}

/// 供 `compute()` 使用：入参必须可跨 isolate 传递。
class BacktestJob {
  final BacktestConfig config;
  final List<Draw> draws;
  const BacktestJob(this.config, this.draws);
}

BacktestReport backtestEntry(BacktestJob job) => _run(job.config, job.config.config, job.draws);
