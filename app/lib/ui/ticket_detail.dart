import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import 'components.dart';
import 'theme.dart';
import 'ticket_editor.dart';

Future<void> showTicketDetail(BuildContext context, AppState state, String ticketId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.65),
    builder: (_) => _TicketSheet(state: state, ticketId: ticketId),
  );
}

class _TicketSheet extends StatelessWidget {
  final AppState state;
  final String ticketId;

  const _TicketSheet({required this.state, required this.ticketId});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final ticket = state.findTicket(ticketId);
        if (ticket == null) return const SizedBox.shrink();
        final result = state.resultOf(ticket);
        final draw = state.drawForTicket(ticket);
        final game = ticket.config;

        return Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
          decoration: BoxDecoration(
            color: context.c.bgLift,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
            border: Border(top: BorderSide(color: context.c.line)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(color: context.c.line, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  Row(
                    children: [
                      GameTag(game),
                      const SizedBox(width: 10),
                      Text(
                        '第 ${ticket.issue} 期',
                        style: TextStyle(fontSize: 13, color: context.c.muted, fontFeatures: tabular),
                      ),
                      const Spacer(),
                      StatusBadge(result: result, game: game),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (draw != null) ...[
                    Row(
                      children: [
                        Text('开奖号码', style: label(11.5, context.c.faint)),
                        const SizedBox(width: 8),
                        Text(draw.date, style: label(11.5, context.c.faint).copyWith(fontFeatures: tabular)),
                      ],
                    ),
                    const SizedBox(height: 9),
                    BallsRow(
                      front: draw.front,
                      back: draw.back,
                      game: game,
                      filled: true,
                      size: 32,
                    ),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                      decoration: BoxDecoration(
                        color: context.c.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: context.c.line),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.hourglass_bottom_rounded, size: 18, color: context.c.muted),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              draw == null
                                  ? '这一期还没开奖，开奖后会自动对奖'
                                  : '已开奖',
                              style: TextStyle(fontSize: 13, color: context.c.muted),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Text('我的号码', style: label(11.5, context.c.faint)),
                      const Spacer(),
                      Text(
                        '${ticket.betCount} 注 · ${ticket.multiplier} 倍${ticket.append ? ' · 追加' : ''}',
                        style: label(11.5, context.c.faint),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (var i = 0; i < ticket.rows.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 18,
                            child: Text(
                              '${i + 1}',
                              style: label(11, context.c.faint).copyWith(fontFeatures: tabular),
                            ),
                          ),
                          Expanded(
                            child: BallsRow(
                              front: ticket.rows[i].front,
                              back: ticket.rows[i].back,
                              game: game,
                              size: 26,
                              hitFront: draw?.front.toSet() ?? const {},
                              hitBack: draw?.back.toSet() ?? const {},
                            ),
                          ),
                          if (result.rows.length > i && result.rows[i].level > 0)
                            Text(
                              '¥${formatMoney(result.rows[i].amount)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: context.c.gold,
                                fontWeight: FontWeight.w700,
                                fontFeatures: tabular,
                              ),
                            )
                          else if (!result.pending)
                            Text(
                              '${result.rows.length > i ? result.rows[i].frontHits : 0}+${result.rows.length > i ? result.rows[i].backHits : 0}',
                              style: label(11.5, context.c.faint).copyWith(fontFeatures: tabular),
                            ),
                          ],
                        ),
                        // 复式：一行展开成多注，逐级列出中奖注数
                        if (result.rows.length > i && result.rows[i].levelCounts.length > 1)
                          Padding(
                            padding: const EdgeInsets.only(left: 18, top: 4),
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                for (final e in result.rows[i].levelCounts.entries.toList()
                                  ..sort((a, b) => a.key.compareTo(b.key)))
                                  Text(
                                    '${levelName(game, e.key)} ×${e.value}',
                                    style: label(10.5, context.c.gold),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
                    decoration: BoxDecoration(
                      color: context.c.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: context.c.line),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Text('投入', style: label(12, context.c.muted)),
                            const Spacer(),
                            Text('¥${formatMoney(ticket.cost)}', style: _numStyle(context.c.ink)),
                          ],
                        ),
                        if (!result.pending) ...[
                          const SizedBox(height: 9),
                          Row(
                            children: [
                              Text('奖金', style: label(12, context.c.muted)),
                              const Spacer(),
                              Text(
                                result.totalAmount > 0 ? '¥${formatMoney(result.totalAmount)}' : '—',
                                style: _numStyle(result.totalAmount > 0 ? context.c.gold : context.c.faint),
                              ),
                            ],
                          ),
                        ],
                        if (result.won) ...[
                          const SizedBox(height: 9),
                          Divider(color: context.c.line.withValues(alpha: 0.6), height: 1),
                          const SizedBox(height: 9),
                          Row(
                            children: [
                              Text(
                                ticket.claimed ? '已兑奖' : '待兑奖',
                                style: label(12, ticket.claimed ? context.c.mint : context.c.gold),
                              ),
                              const Spacer(),
                              Text(
                                levelName(game, result.bestLevel),
                                style: label(12, context.c.gold).copyWith(fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ],
                        if (ticket.note.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(ticket.note, style: label(11.5, context.c.faint)),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      if (result.won)
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => state.toggleClaimed(ticket),
                            style: FilledButton.styleFrom(
                              backgroundColor: ticket.claimed ? context.c.surfaceHigh : context.c.gold,
                              foregroundColor: ticket.claimed ? context.c.muted : context.c.bg,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            icon: Icon(
                              ticket.claimed ? Icons.undo_rounded : Icons.check_rounded,
                              size: 18,
                            ),
                            label: Text(ticket.claimed ? '撤销兑奖' : '标记已兑奖'),
                          ),
                        )
                      else
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              Navigator.pop(context);
                              await Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => TicketEditorPage(state: state, ticket: ticket),
                              ));
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: context.c.ink,
                              side: BorderSide(color: context.c.line),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            icon: const Icon(Icons.edit_outlined, size: 17),
                            label: const Text('编辑'),
                          ),
                        ),
                      const SizedBox(width: 10),
                      IconButton.outlined(
                        onPressed: () async {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('删除这张彩票？'),
                              content: const Text('删除后无法恢复。'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context, false),
                                  child: const Text('取消'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  style: TextButton.styleFrom(foregroundColor: context.c.red),
                                  child: const Text('删除'),
                                ),
                              ],
                            ),
                          );
                          if (confirmed == true) {
                            await state.deleteTicket(ticket.id);
                            if (context.mounted) Navigator.pop(context);
                          }
                        },
                        style: IconButton.styleFrom(
                          side: BorderSide(color: context.c.line),
                          padding: const EdgeInsets.all(13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: Icon(Icons.delete_outline_rounded, size: 19, color: context.c.red),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  TextStyle _numStyle(Color color) => TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: color,
        fontFeatures: tabular,
      );
}
