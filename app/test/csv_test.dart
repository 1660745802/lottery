import 'dart:convert';

import 'package:fast_gbk/fast_gbk.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piaojia/data/csv.dart';
import 'package:piaojia/data/models.dart';
import 'package:piaojia/data/store.dart';

void main() {
  group('CSV 往返', () {
    test('导出再导入，票完全一致', () {
      final ticket = Ticket(
        id: 't1',
        game: 'ssq',
        issue: '2026140',
        rows: [
          BetRow(front: [1, 5, 9, 12, 20, 30], back: [11]),
          BetRow(front: [2, 8, 15, 16, 23, 32], back: [3]),
        ],
        multiplier: 3,
        buyDate: '2026-12-03',
        note: '和老王合买, 一半',
        createdAt: '2026-12-03T10:00:00',
        updatedAt: '2026-12-03T10:00:00',
      );
      final csv = ticketsToCsv([ticket]);
      final parsed = csvToTickets(csv);
      expect(parsed.errors, isEmpty);
      final back = normalizeTicket(parsed.tickets.single);
      expect(back.rows.length, 2);
      expect(back.multiplier, 3);
      expect(back.note, ticket.note);
      expect(back.signature, ticket.signature);
    });

    test('大乐透追加与兑奖状态保留', () {
      final ticket = Ticket(
        id: 't2',
        game: 'dlt',
        issue: '26140',
        rows: [BetRow(front: [3, 11, 18, 25, 33], back: [4, 9])],
        append: true,
        claimed: true,
        createdAt: '2026-12-03T10:00:00',
        updatedAt: '2026-12-03T10:00:00',
      );
      final back = normalizeTicket(csvToTickets(ticketsToCsv([ticket])).tickets.single);
      expect(back.append, isTrue);
      expect(back.claimed, isTrue);
    });
  });

  group('号码解析容错', () {
    Ticket one(String numbers, {String game = '双色球'}) {
      final csv = '${csvHeader.join(',')}\n$game,2026140,"$numbers",1,否,,,\n';
      final parsed = csvToTickets(csv);
      expect(parsed.errors, isEmpty, reason: parsed.errors.join(';'));
      return normalizeTicket(parsed.tickets.single);
    }

    test('全角数字与全角加号', () {
      final t = one('０１ ０５ ０９ １２ ２０ ３０ ＋ １１');
      expect(t.rows.single.front, [1, 5, 9, 12, 20, 30]);
      expect(t.rows.single.back, [11]);
    });

    test('逗号、顿号、竖线都能当分隔符', () {
      expect(one('1,5,9,12,20,30 + 11').rows.single.front, [1, 5, 9, 12, 20, 30]);
      expect(one('1、5、9、12、20、30 | 11').rows.single.back, [11]);
    });

    test('三位数不会被拆成两个号码', () {
      // 123 不是合法号码，整段解析后应被丢弃，而不是变成 12 和 3。
      final csv = '${csvHeader.join(',')}\n双色球,2026140,"123 5 9 12 20 30 + 11",1,否,,,\n';
      final parsed = csvToTickets(csv);
      // 号码只剩 5 个，校验时必须报错而不是硬凑一张票。
      expect(() => normalizeTicket(parsed.tickets.single), throwsA(isA<Exception>()));
    });

    test('多注用全角分号也能拆开', () {
      final t = one('1 5 9 12 20 30 + 11；2 8 15 16 23 32 + 3');
      expect(t.rows.length, 2);
    });
  });

  group('编码', () {
    test('GBK 导出的 CSV 也能读', () {
      final csv = '${csvHeader.join(',')}\n双色球,2026140,"1 5 9 12 20 30 + 11",1,否,,备注,\n';
      final bytes = gbk.encode(csv);
      // UTF-8 严格解会失败，这正是 pickImportFile 里回落 GBK 的触发条件。
      expect(() => utf8.decode(bytes), throwsFormatException);
      final text = gbk.decode(bytes);
      final parsed = csvToTickets(text);
      expect(parsed.errors, isEmpty);
      final t = normalizeTicket(parsed.tickets.single);
      expect(t.game, 'ssq');
      expect(t.note, '备注');
    });
  });
}
