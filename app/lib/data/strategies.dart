import 'dart:math';

import 'models.dart';

/// 号码统计：出现次数 + 当前遗漏（多少期没出现）。
class NumberStats {
  final int number;
  final int hits;
  final int omission;
  const NumberStats(this.number, this.hits, this.omission);
}

class DrawStats {
  final GameConfig game;
  final int sample;
  final List<NumberStats> front;
  final List<NumberStats> back;
  final double avgSum;
  final double oddRatio;

  const DrawStats({
    required this.game,
    required this.sample,
    required this.front,
    required this.back,
    required this.avgSum,
    required this.oddRatio,
  });

  List<NumberStats> get hotFront => [...front]..sort((a, b) => b.hits.compareTo(a.hits));
  List<NumberStats> get coldFront => [...front]..sort((a, b) => a.hits.compareTo(b.hits));
  List<NumberStats> get dueFront => [...front]..sort((a, b) => b.omission.compareTo(a.omission));

  static DrawStats of(GameConfig game, List<Draw> draws, {int window = 30}) {
    final sample = draws.take(window).toList();
    List<NumberStats> tally(int max, List<int> Function(Draw) pick) {
      final hits = List<int>.filled(max + 1, 0);
      final lastSeen = List<int>.filled(max + 1, sample.length);
      for (var i = 0; i < sample.length; i++) {
        for (final n in pick(sample[i])) {
          if (n < 1 || n > max) continue;
          hits[n]++;
          if (lastSeen[n] == sample.length) lastSeen[n] = i;
        }
      }
      return [for (var n = 1; n <= max; n++) NumberStats(n, hits[n], lastSeen[n])];
    }

    final front = tally(game.frontMax, (d) => d.front);
    final back = tally(game.backMax, (d) => d.back);
    final sums = sample.map((d) => d.front.fold<int>(0, (a, b) => a + b)).toList();
    final avgSum = sums.isEmpty ? 0 : sums.reduce((a, b) => a + b) / sums.length;
    final allFront = sample.expand((d) => d.front).toList();
    final oddRatio = allFront.isEmpty ? 0.5 : allFront.where((n) => n.isOdd).length / allFront.length;

    return DrawStats(
      game: game,
      sample: sample.length,
      front: front,
      back: back,
      avgSum: avgSum.toDouble(),
      oddRatio: oddRatio,
    );
  }
}

/// 五种选号风格，仅在回测里作为互相对照的样本。
enum PickStrategy {
  balanced('均衡分布', '和值、奇偶、区间都贴近历史常态，最耐看的一组'),
  hot('热号跟随', '近期出现最多的号码优先'),
  cold('冷号回补', '近期最少出现的号码优先'),
  due('长期遗漏', '最久没露面的号码优先'),
  random('纯机选', '完全随机，中奖概率和上面几种一模一样');

  final String title;
  final String subtitle;
  const PickStrategy(this.title, this.subtitle);
}

class PickSuggestion {
  final BetRow row;
  final String reason;
  const PickSuggestion(this.row, this.reason);
}

/// 回测用的选号策略：只作为对照组，不对外提供「预测」。
List<PickSuggestion> localPicks(
  GameConfig game,
  DrawStats stats,
  PickStrategy strategy, {
  int count = 5,
  int? seed,
}) {
  final rng = Random(seed ?? DateTime.now().microsecondsSinceEpoch);
  final out = <PickSuggestion>[];
  final used = <String>{};

  List<int> weighted(List<NumberStats> pool, int need, double Function(NumberStats) weight) {
    final candidates = [...pool];
    final chosen = <int>[];
    while (chosen.length < need && candidates.isNotEmpty) {
      final weights = candidates.map((s) => max(weight(s), 0.01)).toList();
      final total = weights.reduce((a, b) => a + b);
      var roll = rng.nextDouble() * total;
      var idx = 0;
      for (; idx < weights.length; idx++) {
        roll -= weights[idx];
        if (roll <= 0) break;
      }
      if (idx >= candidates.length) idx = candidates.length - 1;
      chosen.add(candidates[idx].number);
      candidates.removeAt(idx);
    }
    chosen.sort();
    return chosen;
  }

  double frontWeight(NumberStats s) {
    final avg = stats.sample == 0 ? 1 : stats.sample * game.frontPick / game.frontMax;
    switch (strategy) {
      case PickStrategy.hot:
        return 1 + s.hits * 1.6;
      case PickStrategy.cold:
        return 1 + max(0, avg - s.hits) * 2.2;
      case PickStrategy.due:
        return 1 + s.omission * 1.1;
      case PickStrategy.balanced:
        return 1 + s.hits * 0.35 + s.omission * 0.12;
      case PickStrategy.random:
        return 1;
    }
  }

  double backWeight(NumberStats s) => frontWeight(s);

  var guard = 0;
  while (out.length < count && guard < count * 40) {
    guard++;
    var front = weighted(stats.front, game.frontPick, frontWeight);
    final back = weighted(stats.back, game.backPick, backWeight);

    if (strategy == PickStrategy.balanced) {
      // 和值落在历史均值 ±20% 内、奇偶不极端，最多重摇 12 次。
      for (var tries = 0; tries < 12; tries++) {
        final sum = front.fold<int>(0, (a, b) => a + b);
        final odd = front.where((n) => n.isOdd).length;
        final target = stats.avgSum == 0 ? game.frontPick * (game.frontMax + 1) / 2 : stats.avgSum;
        final okSum = (sum - target).abs() <= target * 0.2;
        final okOdd = odd >= 1 && odd <= game.frontPick - 1;
        if (okSum && okOdd) break;
        front = weighted(stats.front, game.frontPick, frontWeight);
      }
    }

    final row = BetRow(front: front, back: back);
    final key = row.display;
    if (used.contains(key)) continue;
    used.add(key);
    out.add(PickSuggestion(row, _reasonFor(strategy, stats, row)));
  }
  return out;
}

String _reasonFor(PickStrategy strategy, DrawStats stats, BetRow row) {
  NumberStats stat(int n) => stats.front.firstWhere((s) => s.number == n);
  switch (strategy) {
    case PickStrategy.hot:
      final avgHits = (row.front.map((n) => stat(n).hits).reduce((a, b) => a + b) / row.front.length);
      return '前区近 ${stats.sample} 期平均出现 ${avgHits.toStringAsFixed(1)} 次';
    case PickStrategy.cold:
      final avgHits = (row.front.map((n) => stat(n).hits).reduce((a, b) => a + b) / row.front.length);
      return '前区近 ${stats.sample} 期平均只出现 ${avgHits.toStringAsFixed(1)} 次';
    case PickStrategy.due:
      final avgOm = (row.front.map((n) => stat(n).omission).reduce((a, b) => a + b) / row.front.length);
      return '前区平均已遗漏 ${avgOm.toStringAsFixed(1)} 期';
    case PickStrategy.balanced:
      final sum = row.front.fold<int>(0, (a, b) => a + b);
      final odd = row.front.where((n) => n.isOdd).length;
      return '和值 $sum（历史均值 ${stats.avgSum.round()}），奇偶 $odd:${row.front.length - odd}';
    case PickStrategy.random:
      return '完全随机生成';
  }
}
