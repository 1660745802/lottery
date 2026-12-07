import 'package:flutter_test/flutter_test.dart';
import 'package:piaojia/data/csv.dart';
import 'package:piaojia/data/models.dart';
import 'package:piaojia/data/store.dart';

Ticket ticket(List<int> front, List<int> back, {String game = 'ssq', int multiplier = 1, bool append = false}) => Ticket(
      id: 'x',
      game: game,
      issue: '2026139',
      rows: [BetRow(front: front, back: back)],
      multiplier: multiplier,
      append: append,
      createdAt: DateTime.now().toIso8601String(),
      updatedAt: DateTime.now().toIso8601String(),
    );

void main() {
  final ssqDraw = Draw(
    game: 'ssq',
    issue: '2026139',
    date: '2026-12-03',
    front: [1, 2, 3, 4, 5, 6],
    back: [7],
    prizes: const {1: 5000000, 2: 200000, 3: 3000, 4: 200, 5: 10, 6: 5},
  );

  final dltDraw = Draw(
    game: 'dlt',
    issue: '26139',
    date: '2026-12-02',
    front: [1, 2, 3, 4, 5],
    back: [6, 7],
    prizes: const {1: 10000000, 2: 200000, 3: 5000, 4: 300, 5: 150, 6: 15, 7: 5},
    appendPrizes: const {1: 8000000, 2: 160000},
  );

  group('双色球奖级', () {
    test('6+1 一等奖', () {
      expect(prizeLevel(GameConfig.ssq, 6, 1), 1);
      final r = evaluate(ticket([1, 2, 3, 4, 5, 6], [7]), ssqDraw);
      expect(r.totalAmount, 5000000);
      expect(r.bestLevel, 1);
    });
    test('6+0 二等奖', () => expect(prizeLevel(GameConfig.ssq, 6, 0), 2));
    test('5+1 三等奖', () => expect(prizeLevel(GameConfig.ssq, 5, 1), 3));
    test('5+0 / 4+1 四等奖', () {
      expect(prizeLevel(GameConfig.ssq, 5, 0), 4);
      expect(prizeLevel(GameConfig.ssq, 4, 1), 4);
    });
    test('4+0 / 3+1 五等奖', () {
      expect(prizeLevel(GameConfig.ssq, 4, 0), 5);
      expect(prizeLevel(GameConfig.ssq, 3, 1), 5);
    });
    test('仅中蓝球为六等奖', () => expect(prizeLevel(GameConfig.ssq, 2, 1), 6));
    test('未中奖', () => expect(prizeLevel(GameConfig.ssq, 3, 0), 0));
  });

  group('大乐透奖级（2026 七级）', () {
    test('5+2 / 5+1', () {
      expect(prizeLevel(GameConfig.dlt, 5, 2), 1);
      expect(prizeLevel(GameConfig.dlt, 5, 1), 2);
    });
    test('5+0 / 4+2 三等奖', () {
      expect(prizeLevel(GameConfig.dlt, 5, 0), 3);
      expect(prizeLevel(GameConfig.dlt, 4, 2), 3);
    });
    test('4+1 四等奖', () => expect(prizeLevel(GameConfig.dlt, 4, 1), 4));
    test('4+0 / 3+2 五等奖', () {
      expect(prizeLevel(GameConfig.dlt, 4, 0), 5);
      expect(prizeLevel(GameConfig.dlt, 3, 2), 5);
    });
    test('3+1 / 2+2 六等奖', () {
      expect(prizeLevel(GameConfig.dlt, 3, 1), 6);
      expect(prizeLevel(GameConfig.dlt, 2, 2), 6);
    });
    test('3+0 / 2+1 / 1+2 / 0+2 七等奖', () {
      expect(prizeLevel(GameConfig.dlt, 3, 0), 7);
      expect(prizeLevel(GameConfig.dlt, 2, 1), 7);
      expect(prizeLevel(GameConfig.dlt, 1, 2), 7);
      expect(prizeLevel(GameConfig.dlt, 0, 2), 7);
    });
    test('2+0 未中奖', () => expect(prizeLevel(GameConfig.dlt, 2, 0), 0));
  });

  test('复式按组合数计价', () {
    final t = Ticket(
      id: 'y',
      game: 'ssq',
      issue: '2026139',
      rows: [BetRow(front: [1, 2, 3, 4, 5, 6, 7], back: [8])],
      createdAt: '',
      updatedAt: '',
    );
    expect(t.betCount, 7);
    expect(t.cost, 14);
    final d = ticket([1, 2, 3, 4, 5, 6], [7], multiplier: 2);
    expect(d.cost, 4);
  });

  test('大乐透追加：一等奖追加奖金叠加', () {
    final t = ticket([1, 2, 3, 4, 5], [6, 7], game: 'dlt', append: true);
    expect(t.cost, 3);
    final r = evaluate(t, dltDraw);
    expect(r.totalAmount, 18000000);
  });

  test('倍数放大奖金', () {
    final t = ticket([1, 2, 3, 4, 5, 6], [7], multiplier: 3);
    expect(evaluate(t, ssqDraw).totalAmount, 15000000);
  });

  test('未开奖时 pending', () {
    expect(evaluate(ticket([1], [1]), null).pending, true);
  });

  test('下一期期号', () {
    expect(nextIssue(GameConfig.ssq, '2026139'), '2026140');
    expect(nextIssue(GameConfig.dlt, '26139'), '26140');
  });

  test('CSV 往返', () {
    final original = [
      ticket([1, 2, 3, 4, 5, 6], [7]),
      Ticket(
        id: 'z',
        game: 'dlt',
        issue: '26140',
        rows: [BetRow(front: [3, 5, 9, 11, 33], back: [2, 12]), BetRow(front: [1, 2, 3, 4, 5], back: [6, 7])],
        multiplier: 2,
        append: true,
        note: '机选, 带引号"测试"',
        createdAt: '2026-12-01T10:00:00.000',
        updatedAt: '2026-12-01T10:00:00.000',
      ),
    ];
    final parsed = csvToTickets(ticketsToCsv(original));
    expect(parsed.tickets.length, 2);
    final back = normalizeTicket(parsed.tickets[1]);
    expect(back.rows.length, 2);
    expect(back.rows.first.back, [2, 12]);
    expect(back.multiplier, 2);
    expect(back.append, true);
    expect(back.note, '机选, 带引号"测试"');
  });

  test('校验非法票据', () {
    expect(() => normalizeTicket({'issue': 'abc', 'rows': []}), throwsException);
    expect(
      () => normalizeTicket({
        'issue': '2026139',
        'rows': [
          {'front': [1, 2, 3], 'back': [1]}
        ]
      }),
      throwsException,
    );
  });
  compoundTests();

}

void compoundTests() {
  final ssqDraw = Draw(
    game: 'ssq',
    issue: '2026139',
    date: '2026-12-03',
    front: [1, 2, 3, 4, 5, 6],
    back: [7],
    prizes: const {1: 5000000, 2: 200000, 3: 3000, 4: 200, 5: 10, 6: 5},
  );
  final dltDraw = Draw(
    game: 'dlt',
    issue: '26139',
    date: '2026-12-02',
    front: [1, 2, 3, 4, 5],
    back: [6, 7],
    prizes: const {1: 10000000, 2: 200000, 3: 5000, 4: 300, 5: 150, 6: 15, 7: 5},
    appendPrizes: const {1: 8000000, 2: 160000},
  );

  group('复式展开对奖', () {
    test('双色球 7 红全中：1 注一等 + 6 注三等', () {
      final t = ticket([1, 2, 3, 4, 5, 6, 7], [7]);
      expect(t.betCount, 7);
      expect(t.cost, 14);
      final r = evaluate(t, ssqDraw);
      expect(r.rows.single.bets, 7);
      expect(r.rows.single.levelCounts, {1: 1, 3: 6});
      expect(r.totalAmount, 5000000 + 6 * 3000);
      expect(r.bestLevel, 1);
    });

    test('双色球 7 红中 4 + 蓝：3 注四等 + 4 注五等', () {
      final t = ticket([1, 2, 3, 4, 20, 21, 22], [7]);
      final r = evaluate(t, ssqDraw);
      expect(r.rows.single.levelCounts, {4: 3, 5: 4});
      expect(r.totalAmount, 3 * 200 + 4 * 10);
    });

    test('双色球复式倍数叠加', () {
      final t = ticket([1, 2, 3, 4, 20, 21, 22], [7], multiplier: 3);
      expect(evaluate(t, ssqDraw).totalAmount, (3 * 200 + 4 * 10) * 3);
    });

    test('大乐透 6+3 全中：注数与奖级分布正确', () {
      final t = ticket([1, 2, 3, 4, 5, 9], [6, 7, 11], game: 'dlt');
      expect(t.betCount, 18);
      final r = evaluate(t, dltDraw);
      expect(r.rows.single.bets, 18);
      expect(r.rows.single.levelCounts, {1: 1, 2: 2, 3: 5, 4: 10});
      expect(r.totalAmount, 10000000 + 2 * 200000 + 5 * 5000 + 10 * 300);
    });

    test('大乐透复式追加：一二等奖按官方追加奖金累加', () {
      final t = ticket([1, 2, 3, 4, 5, 9], [6, 7, 11], game: 'dlt', append: true);
      final r = evaluate(t, dltDraw);
      expect(r.totalAmount,
          (10000000 + 8000000) + 2 * (200000 + 160000) + 5 * 5000 + 10 * 300);
    });

    test('单式结果与展开前一致', () {
      final r = evaluate(ticket([1, 2, 3, 4, 5, 6], [7]), ssqDraw);
      expect(r.rows.single.bets, 1);
      expect(r.rows.single.levelCounts, {1: 1});
      expect(r.totalAmount, 5000000);
    });

    test('复式未中奖时注数仍然正确', () {
      final t = ticket([20, 21, 22, 23, 24, 25, 26], [9]);
      final r = evaluate(t, ssqDraw);
      expect(r.rows.single.bets, 7);
      expect(r.rows.single.levelCounts, isEmpty);
      expect(r.totalAmount, 0);
    });
  });

  group('期号与解析健壮性', () {
    test('跨年进位', () {
      expect(nextIssue(GameConfig.ssq, '2026153'), '2026154');
      expect(nextIssue(GameConfig.ssq, '2026999'), '2027001');
      expect(nextIssue(GameConfig.dlt, '26999'), '27001');
      expect(nextIssue(GameConfig.ssq, 'x').length, 7);
    });

    test('外来备份里的字符串/小数号码能读', () {
      final d = Draw.fromJson({
        'game': 'ssq',
        'issue': '2026139',
        'date': '2026-12-03',
        'front': ['01', 2.0, 3, 4, 5, 6],
        'back': ['07'],
        'prizes': {'3': '3000'},
      });
      expect(d.front, [1, 2, 3, 4, 5, 6]);
      expect(d.back, [7]);
      expect(d.prizes[3], 3000);
    });
  });
}
