import 'package:flutter_test/flutter_test.dart';
import 'package:piaojia/data/models.dart';
import 'package:piaojia/data/strategies.dart';

Draw draw(String issue, List<int> front, List<int> back) => Draw(
      game: 'ssq',
      issue: issue,
      date: '2026-12-01',
      front: front,
      back: back,
    );

void main() {
  group('号码统计与回测策略', () {
    final draws = [
      draw('2026139', [2, 8, 15, 16, 23, 32], [3]),
      draw('2026138', [2, 14, 19, 21, 24, 27], [10]),
      draw('2026137', [2, 7, 9, 12, 18, 29], [12]),
    ];

    test('出现次数与遗漏', () {
      final stats = DrawStats.of(GameConfig.ssq, draws);
      final n2 = stats.front.firstWhere((s) => s.number == 2);
      expect(n2.hits, 3);
      expect(n2.omission, 0);
      final n1 = stats.front.firstWhere((s) => s.number == 1);
      expect(n1.hits, 0);
      expect(n1.omission, 3);
      final n32 = stats.front.firstWhere((s) => s.number == 32);
      expect(n32.omission, 0);
      final n14 = stats.front.firstWhere((s) => s.number == 14);
      expect(n14.omission, 1);
      expect(stats.sample, 3);
    });

    test('每种策略都产出合法且不重复的号码', () {
      final stats = DrawStats.of(GameConfig.ssq, draws);
      for (final strategy in PickStrategy.values) {
        final picks = localPicks(GameConfig.ssq, stats, strategy, count: 5, seed: 7);
        expect(picks.length, 5, reason: strategy.title);
        expect(picks.map((p) => p.row.display).toSet().length, 5);
        for (final p in picks) {
          expect(p.row.front.length, 6);
          expect(p.row.back.length, 1);
          expect(p.row.front.every((n) => n >= 1 && n <= 33), isTrue);
          expect(p.row.back.every((n) => n >= 1 && n <= 16), isTrue);
          expect(p.reason, isNotEmpty);
        }
      }
    });

    test('大乐透本地选号规则正确', () {
      final dltDraws = [
        Draw(game: 'dlt', issue: '26139', date: '2026-12-02', front: [5, 6, 8, 17, 19], back: [6, 8]),
      ];
      final stats = DrawStats.of(GameConfig.dlt, dltDraws);
      final picks = localPicks(GameConfig.dlt, stats, PickStrategy.balanced, count: 3, seed: 1);
      expect(picks.length, 3);
      for (final p in picks) {
        expect(p.row.front.length, 5);
        expect(p.row.back.length, 2);
        expect(p.row.front.every((n) => n <= 35), isTrue);
        expect(p.row.back.every((n) => n <= 12), isTrue);
      }
    });

    test('热号策略偏爱高频号', () {
      final stats = DrawStats.of(GameConfig.ssq, draws);
      final hot = localPicks(GameConfig.ssq, stats, PickStrategy.hot, count: 8, seed: 3);
      final cold = localPicks(GameConfig.ssq, stats, PickStrategy.cold, count: 8, seed: 3);
      double avg(List<PickSuggestion> picks) {
        final all = picks.expand((p) => p.row.front).toList();
        final hits = all.map((n) => stats.front.firstWhere((s) => s.number == n).hits).toList();
        return hits.reduce((a, b) => a + b) / hits.length;
      }

      expect(avg(hot), greaterThan(avg(cold)));
    });

    test('没有历史数据也能机选', () {
      final stats = DrawStats.of(GameConfig.ssq, const []);
      final picks = localPicks(GameConfig.ssq, stats, PickStrategy.random, count: 4, seed: 11);
      expect(picks.length, 4);
      expect(stats.avgSum, 0);
    });
  });
}
