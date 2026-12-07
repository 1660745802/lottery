import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import 'components.dart';
import 'theme.dart';

class DrawsPage extends StatefulWidget {
  final AppState state;

  const DrawsPage({super.key, required this.state});

  @override
  State<DrawsPage> createState() => _DrawsPageState();
}

class _DrawsPageState extends State<DrawsPage> {
  GameConfig _game = GameConfig.ssq;

  AppState get state => widget.state;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final draws = state.drawsOf(_game.key, limit: 30);
        final latest = draws.isNotEmpty ? draws.first : null;
        final myTickets = state.tickets.where((t) => t.game == _game.key).toList();
        final issueTickets = latest == null
            ? <Ticket>[]
            : myTickets.where((t) => t.issue == latest.issue).toList();
        final issueWinnings = issueTickets.fold<int>(0, (sum, t) => sum + state.resultOf(t).totalAmount);

        return Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            bottom: false,
            child: RefreshIndicator(
              color: context.c.red,
              backgroundColor: context.c.surface,
              onRefresh: () => state.sync(force: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text('开奖', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
                      const Spacer(),
                      Text(
                        state.lastSync == null ? '尚未同步' : '更新于 ${_time(state.lastSync!)}',
                        style: label(11, context.c.faint),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _GameSwitch(
                    game: _game,
                    onChanged: (g) => setState(() => _game = g),
                  ),
                  const SizedBox(height: 18),
                  if (latest == null)
                    _NoDraws(state: state, game: _game)
                  else ...[
                    _LatestDrawCard(
                      draw: latest,
                      game: _game,
                      ticketCount: issueTickets.length,
                      winnings: issueWinnings,
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Text('奖级与奖金', style: _sectionStyle),
                        const Spacer(),
                        Text('单注奖金', style: label(11, context.c.faint)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _PrizeTable(draw: latest, game: _game),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Text('往期开奖', style: _sectionStyle),
                        const SizedBox(width: 8),
                        Text('${draws.length} 期', style: label(11, context.c.faint)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    for (final draw in draws.skip(1))
                      _HistoryRow(draw: draw, game: _game),
                  ],
                  if (state.syncError != null) ...[
                    const SizedBox(height: 18),
                    Text(state.syncError!, style: label(11, context.c.faint)),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  TextStyle get _sectionStyle =>
      const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0.4);

  String _time(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
    if (diff.inHours < 24) return '${diff.inHours} 小时前';
    return '${two(time.month)}-${two(time.day)}';
  }
}

class _GameSwitch extends StatelessWidget {
  final GameConfig game;
  final ValueChanged<GameConfig> onChanged;

  const _GameSwitch({required this.game, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.c.line),
      ),
      child: Row(
        children: [
          for (final g in GameConfig.all)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(g),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: g.kind == game.kind ? gameColor(context, g) : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        g.name,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: g.kind == game.kind ? Colors.white : context.c.muted,
                        ),
                      ),
                      if (g.kind == game.kind) ...[
                        const SizedBox(width: 6),
                        Text(
                          g.drawDayText.replaceAll(' ', ''),
                          style: TextStyle(
                            fontSize: 10.5,
                            color: Colors.white.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LatestDrawCard extends StatelessWidget {
  final Draw draw;
  final GameConfig game;
  final int ticketCount;
  final int winnings;

  const _LatestDrawCard({
    required this.draw,
    required this.game,
    required this.ticketCount,
    required this.winnings,
  });

  @override
  Widget build(BuildContext context) {
    final color = gameColor(context, game);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color.withValues(alpha: 0.22)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withValues(alpha: 0.16), context.c.surface.withValues(alpha: 0.6), context.c.bg],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '第 ${draw.issue} 期',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, fontFeatures: tabular),
              ),
              const SizedBox(width: 10),
              Text('${draw.date} · ${GameConfig.weekdayNames[draw.weekday]}',
                  style: label(11.5, context.c.muted)),
              const Spacer(),
              if (draw.pool != null)
                Text('奖池 ${formatCompact(draw.pool!)}', style: label(11.5, context.c.faint)),
            ],
          ),
          const SizedBox(height: 18),
          BallsRow(
            front: draw.front,
            back: draw.back,
            game: game,
            filled: true,
            size: 36,
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              if (draw.sales != null) ...[
                Text('销量 ${formatCompact(draw.sales!)}', style: label(11, context.c.faint)),
                const SizedBox(width: 14),
              ],
              Text('开奖号', style: label(11, context.c.faint)),
              const Spacer(),
              if (ticketCount > 0)
                Text(
                  winnings > 0 ? '$ticketCount 注中 ¥${formatMoney(winnings)}' : '$ticketCount 注待对奖',
                  style: label(11.5, winnings > 0 ? context.c.gold : context.c.muted).copyWith(fontWeight: FontWeight.w600),
                )
              else
                Text('这一期你没买', style: label(11, context.c.faint)),
            ],
          ),
        ],
      ),
    );
  }
}

class _PrizeTable extends StatelessWidget {
  final Draw draw;
  final GameConfig game;

  const _PrizeTable({required this.draw, required this.game});

  @override
  Widget build(BuildContext context) {
    final levels = draw.prizes.keys.toList()..sort();
    if (levels.isEmpty) {
      return Text('暂无奖级数据', style: label(12, context.c.faint));
    }
    return Container(
      decoration: BoxDecoration(
        color: context.c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.c.line),
      ),
      child: Column(
        children: [
          for (var i = 0; i < levels.length; i++) ...[
            if (i > 0) Divider(color: context.c.line.withValues(alpha: 0.5), height: 1, indent: 14, endIndent: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Text(
                    levelName(game, levels[i]),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: levels[i] <= 2 ? context.c.gold : context.c.ink,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(_condition(levels[i]), style: label(10.5, context.c.faint)),
                  const Spacer(),
                  if (draw.appendPrizes[levels[i]] != null)
                    Text(
                      '追加 ¥${formatMoney(draw.appendPrizes[levels[i]]!)}',
                      style: label(11, context.c.blueSoft),
                    ),
                  const SizedBox(width: 12),
                  Text(
                    draw.prizes[levels[i]]! > 0 ? '¥${formatMoney(draw.prizes[levels[i]]!)}' : '浮动',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: context.c.ink,
                      fontFeatures: tabular,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _condition(int level) {
    if (game.kind == GameKind.ssq) {
      return const {1: '6+1', 2: '6+0', 3: '5+1', 4: '5+0 / 4+1', 5: '4+0 / 3+1', 6: '中蓝球'}[level] ?? '';
    }
    return const {
      1: '5+2',
      2: '5+1',
      3: '5+0 / 4+2',
      4: '4+1',
      5: '4+0 / 3+2',
      6: '3+1 / 2+2',
      7: '3+0 / 2+1 / 1+2 / 0+2',
    }[level] ?? '';
  }
}

class _HistoryRow extends StatelessWidget {
  final Draw draw;
  final GameConfig game;

  const _HistoryRow({required this.draw, required this.game});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          SizedBox(
            width: 58,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(draw.issue, style: label(11.5, context.c.muted).copyWith(fontFeatures: tabular)),
                const SizedBox(height: 2),
                Text(draw.dateShort, style: label(10.5, context.c.faint).copyWith(fontFeatures: tabular)),
              ],
            ),
          ),
          Expanded(
            child: BallsRow(
              front: draw.front,
              back: draw.back,
              game: game,
              filled: true,
              size: 22,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoDraws extends StatelessWidget {
  final AppState state;
  final GameConfig game;

  const _NoDraws({required this.state, required this.game});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      decoration: BoxDecoration(
        color: context.c.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.c.line),
      ),
      child: Column(
        children: [
          Icon(Icons.cloud_off_rounded, size: 30, color: context.c.faint),
          const SizedBox(height: 12),
          const Text('还没有开奖数据', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 5),
          Text('连上网络后同步一次', style: label(12, context.c.faint)),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: state.syncing ? null : () => state.sync(force: true),
            child: Text(state.syncing ? '同步中…' : '立即同步'),
          ),
        ],
      ),
    );
  }
}
