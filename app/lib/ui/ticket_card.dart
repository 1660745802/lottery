import 'package:flutter/material.dart';

import '../data/models.dart';
import 'components.dart';
import 'theme.dart';

class TicketCard extends StatelessWidget {
  final Ticket ticket;
  final Draw? draw;
  final TicketResult result;
  final VoidCallback onTap;

  const TicketCard({
    super.key,
    required this.ticket,
    required this.draw,
    required this.result,
    required this.onTap,
  });

  String get _buyLabel {
    final raw = ticket.buyDate ?? ticket.createdAt;
    final date = DateTime.tryParse(raw);
    if (date == null) return '';
    return '${two(date.month)}-${two(date.day)} 购入';
  }

  @override
  Widget build(BuildContext context) {
    final game = ticket.config;
    final won = result.won;
    final multi = ticket.rows.length > 1;
    final hitFront = draw?.front.toSet() ?? const <int>{};
    final hitBack = draw?.back.toSet() ?? const <int>{};

    return Pressable(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: won ? context.c.gold.withValues(alpha: 0.28) : context.c.line),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [context.c.surface, context.c.bgLift],
          ),
          boxShadow: won
              ? [BoxShadow(color: context.c.gold.withValues(alpha: 0.07), blurRadius: 26, spreadRadius: -4)]
              : null,
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(15, 13, 15, 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      GameTag(game),
                      const SizedBox(width: 9),
                      Text(
                        ticket.issue,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: context.c.faint,
                          letterSpacing: 0.6,
                          fontFeatures: tabular,
                        ),
                      ),
                      if (multi) ...[
                        const SizedBox(width: 7),
                        Text('${ticket.rows.length} 注', style: label(11.5, context.c.muted)),
                      ],
                      const Spacer(),
                      StatusBadge(result: result, game: game, compact: true),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // 一张票的所有注全部铺开，不用点进详情。
                  for (var i = 0; i < ticket.rows.length; i++) ...[
                    if (i > 0) const SizedBox(height: 9),
                    _BetLine(
                      index: multi ? i + 1 : 0,
                      row: ticket.rows[i],
                      result: i < result.rows.length ? result.rows[i] : null,
                      game: game,
                      hitFront: hitFront,
                      hitBack: hitBack,
                      compact: multi,
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(
              height: 18,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: DashedDivider(color: context.c.line, dash: 4, gap: 5),
                  ),
                  Positioned(left: -7, child: _notch(context)),
                  Positioned(right: -7, child: _notch(context)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(15, 6, 15, 13),
              child: Row(
                children: [
                  Text(_buyLabel, style: label(11.5, context.c.faint)),
                  _dot(context),
                  Text(
                    '¥${formatMoney(ticket.cost)}',
                    style: label(11.5, context.c.muted).copyWith(fontFeatures: tabular),
                  ),
                  if (ticket.multiplier > 1) ...[
                    _dot(context),
                    Text('${ticket.multiplier} 倍', style: label(11.5, context.c.muted)),
                  ],
                  if (ticket.append) ...[
                    _dot(context),
                    Text('追加', style: label(11.5, context.c.blueSoft)),
                  ],
                  const Spacer(),
                  if (won)
                    _ClaimState(claimed: ticket.claimed)
                  else if (!result.pending)
                    Text('差一点', style: label(11.5, context.c.faint)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _notch(BuildContext context) => Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: context.c.bg,
          shape: BoxShape.circle,
          border: Border.all(color: context.c.line),
        ),
      );

  Widget _dot(BuildContext context) => Container(
        width: 2,
        height: 2,
        margin: const EdgeInsets.symmetric(horizontal: 7),
        decoration: BoxDecoration(color: context.c.faint, shape: BoxShape.circle),
      );
}

/// 票面上的一注：号码球 +（中奖时）这一注的奖金。
class _BetLine extends StatelessWidget {
  final int index;
  final BetRow row;
  final RowResult? result;
  final GameConfig game;
  final Set<int> hitFront;
  final Set<int> hitBack;
  final bool compact;

  const _BetLine({
    required this.index,
    required this.row,
    required this.result,
    required this.game,
    required this.hitFront,
    required this.hitBack,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final r = result;
    final amount = r?.amount ?? 0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (index > 0)
          SizedBox(
            width: 17,
            child: Text(
              '$index',
              style: TextStyle(
                fontSize: 10.5,
                color: context.c.faint,
                fontFeatures: tabular,
              ),
            ),
          ),
        Expanded(
          child: BallsRow(
            front: row.front,
            back: row.back,
            game: game,
            hitFront: hitFront,
            hitBack: hitBack,
            size: compact ? 24 : 27,
          ),
        ),
        if (amount > 0) ...[
          const SizedBox(width: 8),
          Text(
            '¥${formatMoney(amount)}',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: context.c.gold,
              fontFeatures: tabular,
            ),
          ),
        ],
      ],
    );
  }
}

class _ClaimState extends StatelessWidget {
  final bool claimed;

  const _ClaimState({required this.claimed});

  @override
  Widget build(BuildContext context) {
    final color = claimed ? context.c.mint : context.c.gold;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(claimed ? Icons.check_circle_rounded : Icons.savings_outlined, size: 13, color: color),
        const SizedBox(width: 4),
        Text(
          claimed ? '已兑奖' : '待兑奖',
          style: TextStyle(fontSize: 11.5, color: color, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}
