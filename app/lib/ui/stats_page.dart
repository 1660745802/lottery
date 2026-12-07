import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import 'components.dart';
import 'theme.dart';

class StatsPage extends StatelessWidget {
  final AppState state;
  final bool embedded;

  const StatsPage({super.key, required this.state, this.embedded = false});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final summary = state.summary;
        final tickets = state.tickets;
        final byGame = <GameConfig, ({int count, int cost, int win})>{};
        for (final game in GameConfig.all) {
          final list = tickets.where((t) => t.game == game.key);
          byGame[game] = (
            count: list.length,
            cost: list.fold(0, (s, t) => s + t.cost),
            win: list.fold(0, (s, t) => s + state.resultOf(t).totalAmount),
          );
        }
        final months = _months(tickets);

        return Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            bottom: false,
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, embedded ? 4 : 14, 20, 110),
              children: [
                if (!embedded) ...[
                  const Text('统计',
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
                  const SizedBox(height: 20),
                ],
                _Hero(summary: summary),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _Tile(title: '中奖率', value: '${(summary.hitRate * 100).toStringAsFixed(summary.wonCount == 0 ? 0 : 1)}%', hint: '${summary.wonCount} / ${summary.drawnCount} 张已开奖')),
                    const SizedBox(width: 10),
                    Expanded(child: _Tile(title: '待开奖', value: '${summary.pendingCount}', hint: '¥${formatMoney(summary.pendingCost)} 待揭晓')),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final game in GameConfig.all) ...[
                      Expanded(child: _GameCard(game: game, data: byGame[game]!)),
                      if (game != GameConfig.all.last) const SizedBox(width: 10),
                    ],
                  ],
                ),
                const SizedBox(height: 26),
                Row(
                  children: [
                    const Text('近半年', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0.4)),
                    const Spacer(),
                    _Legend(color: context.c.surfaceHigh, label: '投入'),
                    const SizedBox(width: 10),
                    _Legend(color: context.c.gold, label: '奖金'),
                  ],
                ),
                const SizedBox(height: 14),
                _MonthlyChart(months: months),
                const SizedBox(height: 26),
                const Text('奖级分布', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0.4)),
                const SizedBox(height: 12),
                if (summary.levelCounts.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
                    decoration: BoxDecoration(
                      color: context.c.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: context.c.line),
                    ),
                    child: Text(
                      summary.pendingCount > 0 ? '开奖之后，这里会记录每一次中奖。' : '还没有中奖记录。',
                      style: label(12.5, context.c.faint),
                    ),
                  )
                else
                  _LevelBars(counts: summary.levelCounts),
                const SizedBox(height: 26),
                Text(
                  '数据只存在这台手机上，导出的备份也不会经过任何服务器。',
                  style: label(11, context.c.faint).copyWith(height: 1.6),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<_Month> _months(List<Ticket> tickets) {
    final now = DateTime.now();
    final result = <_Month>[];
    for (var i = 5; i >= 0; i--) {
      final start = DateTime(now.year, now.month - i, 1);
      final end = DateTime(start.year, start.month + 1, 1);
      var cost = 0;
      var win = 0;
      for (final t in tickets) {
        final raw = t.buyDate ?? t.createdAt;
        final date = DateTime.tryParse(raw);
        if (date == null) continue;
        if (!date.isBefore(start) && date.isBefore(end)) {
          cost += t.cost;
          win += state.resultOf(t).totalAmount;
        }
      }
      result.add(_Month(label: '${start.month}', cost: cost, win: win));
    }
    return result;
  }
}

class _Month {
  final String label;
  final int cost;
  final int win;

  const _Month({required this.label, required this.cost, required this.win});
}

class _Hero extends StatelessWidget {
  final Summary summary;

  const _Hero({required this.summary});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.c.line),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [context.c.surfaceHigh, context.c.surface],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('净收益', style: label(11.5, context.c.muted)),
              const Spacer(),
              Text(
                summary.roi > 0
                    ? '回本 ×${summary.roi.toStringAsFixed(summary.roi >= 10 ? 0 : 2)}'
                    : '还没回本',
                style: label(11, summary.roi >= 1 ? context.c.gold : context.c.faint),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '¥${formatMoney(summary.net)}',
            style: money(42, color: summary.net > 0 ? context.c.gold : context.c.ink),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 4,
              child: Row(
                children: [
                  Expanded(
                    flex: (summary.winnings * 1000 / (summary.invested == 0 ? 1 : summary.invested)).clamp(0, 1000).round().clamp(1, 1000),
                    child: ColoredBox(color: context.c.gold),
                  ),
                  Expanded(
                    flex: (1000 - (summary.winnings * 1000 / (summary.invested == 0 ? 1 : summary.invested)).clamp(0, 1000).round().clamp(1, 1000)),
                    child: ColoredBox(color: context.c.surfaceHigh),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('奖金 ¥${formatMoney(summary.winnings)}', style: label(11, context.c.faint)),
              const Spacer(),
              Text('投入 ¥${formatMoney(summary.invested)}', style: label(11, context.c.faint)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final String title;
  final String value;
  final String hint;

  const _Tile({required this.title, required this.value, required this.hint});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      decoration: BoxDecoration(
        color: context.c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: label(10.5, context.c.faint)),
          const SizedBox(height: 6),
          Text(value, style: money(22)),
          const SizedBox(height: 4),
          Text(hint, style: label(10.5, context.c.faint)),
        ],
      ),
    );
  }
}

class _GameCard extends StatelessWidget {
  final GameConfig game;
  final ({int count, int cost, int win}) data;

  const _GameCard({required this.game, required this.data});

  @override
  Widget build(BuildContext context) {
    final color = gameColor(context, game);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      decoration: BoxDecoration(
        color: context.c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Text(game.name, style: label(11.5, context.c.muted)),
              const Spacer(),
              Text('${data.count} 张', style: label(10.5, context.c.faint)),
            ],
          ),
          const SizedBox(height: 8),
          Text('¥${formatMoney(data.cost)}', style: money(18, color: context.c.ink)),
          const SizedBox(height: 3),
          Text('奖金 ¥${formatMoney(data.win)}', style: label(10.5, data.win > 0 ? context.c.gold : context.c.faint)),
        ],
      ),
    );
  }
}

class _MonthlyChart extends StatelessWidget {
  final List<_Month> months;

  const _MonthlyChart({required this.months});

  @override
  Widget build(BuildContext context) {
    final maxValue = months.fold<int>(1, (m, e) => [m, e.cost, e.win].reduce((a, b) => a > b ? a : b));
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
      decoration: BoxDecoration(
        color: context.c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.c.line),
      ),
      child: SizedBox(
        height: 128,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final m in months)
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _bar(m.cost, maxValue, context.c.surfaceHigh),
                        const SizedBox(width: 3),
                        _bar(m.win, maxValue, context.c.gold),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('${m.label}月', style: label(10, context.c.faint)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _bar(int value, int maxValue, Color color) {
    final height = value == 0 ? 2.0 : (value / maxValue * 82).clamp(4.0, 82.0);
    return Container(
      width: 9,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;

  const _Legend({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 10.5, color: context.c.faint)),
      ],
    );
  }
}

class _LevelBars extends StatelessWidget {
  final Map<int, int> counts;

  const _LevelBars({required this.counts});

  @override
  Widget build(BuildContext context) {
    final entries = counts.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    final maxCount = entries.fold<int>(1, (m, e) => e.value > m ? e.value : m);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
      decoration: BoxDecoration(
        color: context.c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.c.line),
      ),
      child: Column(
        children: [
          for (final entry in entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  SizedBox(
                    width: 52,
                    child: Text(
                      const {
                        1: '一等奖',
                        2: '二等奖',
                        3: '三等奖',
                        4: '四等奖',
                        5: '五等奖',
                        6: '六等奖',
                        7: '七等奖',
                      }[entry.key] ??
                          '${entry.key} 等奖',
                      style: TextStyle(fontSize: 12, color: entry.key <= 2 ? context.c.gold : context.c.muted),
                    ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: entry.value / maxCount,
                        minHeight: 6,
                        backgroundColor: context.c.surfaceHigh,
                        valueColor: AlwaysStoppedAnimation(entry.key <= 2 ? context.c.gold : context.c.redSoft),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 26,
                    child: Text(
                      '${entry.value}',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 11.5, color: context.c.muted, fontFeatures: tabular),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
