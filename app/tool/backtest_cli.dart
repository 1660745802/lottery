// 开发用命令行：拉真实历史跑回测，打印对比表。
//   dart run tool/backtest_cli.dart ssq 200
//   dart run tool/backtest_cli.dart dlt 300 5 30
import 'dart:io';

import 'package:piaojia/data/api.dart';
import 'package:piaojia/data/backtest.dart';

Future<void> main(List<String> args) async {
  final game = args.isNotEmpty ? args[0] : 'ssq';
  final periods = args.length > 1 ? int.parse(args[1]) : 200;
  final bets = args.length > 2 ? int.parse(args[2]) : 5;
  final window = args.length > 3 ? int.parse(args[3]) : 30;

  final api = LotteryApi();
  final need = periods + window;
  final draws = await api.fetch(game, pageSize: 100, pages: (need / 100).ceil());
  api.close();
  stdout.writeln('拉到 ${draws.length} 期：${draws.last.issue}(${draws.last.date}) → ${draws.first.issue}(${draws.first.date})');

  final report = backtestEntry(
    BacktestJob(
      BacktestConfig(game: game, periods: periods, betsPerPeriod: bets, window: window),
      draws,
    ),
  );

  stdout.writeln('回测 ${report.sample} 期 · 每期 $bets 注 · 统计窗口 $window 期');
  stdout.writeln('固定奖理论期望 ${report.fixedExpectation.toStringAsFixed(3)} 元/注（不含一二等奖）');
  stdout.writeln('策略        投入      奖金      净收益    回报率   中奖注   中奖期   最佳奖级');
  for (final r in report.reports) {
    String pad(String s, int n) => s.padRight(n);
    stdout.writeln('${pad(r.strategy.title, 10)}'
        '${pad('${r.cost}', 10)}'
        '${pad('${r.prize}', 10)}'
        '${pad('${r.net}', 10)}'
        '${pad('${(r.roi * 100).toStringAsFixed(1)}%', 9)}'
        '${pad('${r.winBets}/${r.bets}', 9)}'
        '${pad('${r.hitPeriods}', 9)}'
        '${r.bestLevel == 0 ? '无' : '${r.bestLevel}等'}');
  }
  final base = report.baseline;
  if (base != null) {
    stdout.writeln('随机基线回报率 ${(base.roi * 100).toStringAsFixed(1)}%，'
        '各策略极差 ${(report.roiSpread * 100).toStringAsFixed(1)} 个百分点');
  }
  exit(0);
}
