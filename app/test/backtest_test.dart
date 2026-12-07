import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:piaojia/data/backtest.dart';
import 'package:piaojia/data/models.dart';
import 'package:piaojia/data/strategies.dart';

List<Draw> fakeHistory(GameConfig game, int count, {int seed = 5}) {
  final rng = Random(seed);
  List<int> pick(int max, int need) {
    final pool = [for (var i = 1; i <= max; i++) i]..shuffle(rng);
    return pool.take(need).toList()..sort();
  }

  return [
    for (var i = 0; i < count; i++)
      Draw(
        game: game.key,
        issue: '${2026000 + count - i}',
        date: '2026-01-${two((i % 28) + 1)}',
        front: pick(game.frontMax, game.frontPick),
        back: pick(game.backMax, game.backPick),
        prizes: defaultPrizes[game.kind]!,
      ),
  ];
}

void main() {
  group('理论期望', () {
    test('双色球固定奖期望落在合理区间', () {
      final e = fixedPrizeExpectation(GameConfig.ssq, defaultPrizes[GameKind.ssq]!);
      // 三~六等奖合计约 0.5 元/注，一二等奖另计
      expect(e, greaterThan(0.3));
      expect(e, lessThan(1.0));
    });

    test('大乐透固定奖期望为正', () {
      final e = fixedPrizeExpectation(GameConfig.dlt, defaultPrizes[GameKind.dlt]!);
      expect(e, greaterThan(0.3));
      expect(e, lessThan(1.5));
    });

    test('奖金翻倍期望也翻倍', () {
      final base = defaultPrizes[GameKind.ssq]!;
      final doubled = base.map((k, v) => MapEntry(k, v * 2));
      expect(
        fixedPrizeExpectation(GameConfig.ssq, doubled),
        closeTo(fixedPrizeExpectation(GameConfig.ssq, base) * 2, 1e-9),
      );
    });
  });

  group('回测引擎', () {
    final draws = fakeHistory(GameConfig.ssq, 140);

    BacktestReport run({int periods = 100, int bets = 5, int window = 30}) => backtestEntry(
          BacktestJob(
            BacktestConfig(game: 'ssq', periods: periods, betsPerPeriod: bets, window: window),
            draws,
          ),
        );

    test('样本数受历史长度限制', () {
      expect(run(periods: 100).sample, 100);
      expect(run(periods: 500).sample, 110); // 140 - 30
      expect(run(periods: 100, window: 200).sample, 0);
    });

    test('投入 = 期数 × 注数 × 单价', () {
      final r = run(periods: 60, bets: 3);
      for (final s in r.reports) {
        expect(s.cost, 60 * 3 * 2);
        expect(s.bets, 180);
        expect(s.timeline.length, 60);
        expect(s.curve.length, 60);
        expect(s.curve.last, s.net);
      }
    });

    test('五种策略都跑到，含随机基线', () {
      final r = run(periods: 40);
      expect(r.reports.length, PickStrategy.values.length);
      expect(r.baseline, isNotNull);
      expect(r.baseline!.strategy, PickStrategy.random);
      expect(r.fixedExpectation, greaterThan(0));
    });

    test('相同种子结果完全一致', () {
      final a = run(periods: 30);
      final b = run(periods: 30);
      expect(a.reports.map((e) => e.prize).toList(), b.reports.map((e) => e.prize).toList());
    });

    test('中奖统计自洽', () {
      final r = run(periods: 80);
      for (final s in r.reports) {
        final levelSum = s.levelCounts.values.fold<int>(0, (a, b) => a + b);
        expect(levelSum, s.winBets);
        expect(s.hitPeriods, lessThanOrEqualTo(s.timeline.length));
        expect(s.winBets, lessThanOrEqualTo(s.bets));
        expect(s.roi, greaterThanOrEqualTo(0));
        expect(s.maxDrawdown, greaterThanOrEqualTo(0));
        final best = s.bestPeriod;
        if (best != null) {
          expect(best.prize, s.timeline.map((p) => p.prize).reduce(max));
        }
      }
    });

    test('期号区间正确', () {
      final r = run(periods: 50);
      expect(r.toIssue, draws.first.issue);
      expect(r.fromIssue, draws[49].issue);
    });

    test('大乐透也能回测', () {
      final dlt = fakeHistory(GameConfig.dlt, 90, seed: 9);
      final r = backtestEntry(
        BacktestJob(const BacktestConfig(game: 'dlt', periods: 50, betsPerPeriod: 2), dlt),
      );
      expect(r.sample, 50);
      expect(r.reports.first.cost, 50 * 2 * 2);
    });

    test('历史不足时不崩', () {
      final r = backtestEntry(
        BacktestJob(const BacktestConfig(game: 'ssq', periods: 100), fakeHistory(GameConfig.ssq, 10)),
      );
      expect(r.sample, 0);
      expect(r.reports.every((s) => s.cost == 0 && s.timeline.isEmpty), isTrue);
      expect(r.fromIssue, '');
    });

    test('各策略回报率差异有限（随机性验证）', () {
      final r = run(periods: 110, bets: 5);
      // 没有任何策略能稳定碾压随机：极差应当远小于本金量级
      expect(r.roiSpread, lessThan(1.5));
    });
  });
}
