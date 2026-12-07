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
    final firstRow = ticket.rows.first;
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
                      const Spacer(),
                      StatusBadge(result: result, game: game, compact: true),
                    ],
                  ),
                  const SizedBox(height: 12),
                  BallsRow(
                    front: firstRow.front,
                    back: firstRow.back,
                    game: game,
                    hitFront: hitFront,
                    hitBack: hitBack,
                  ),
                  if (ticket.rows.length > 1) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          '另有 ${ticket.rows.length - 1} 注',
                          style: TextStyle(fontSize: 11.5, color: context.c.muted),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '共 ${ticket.rows.length} 注',
                          style: TextStyle(fontSize: 11.5, color: context.c.faint),
                        ),
                      ],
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
