import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import 'components.dart';
import 'scan_page.dart';
import 'settings_page.dart';
import 'theme.dart';
import 'ticket_card.dart';
import 'ticket_detail.dart';
import 'ticket_editor.dart';

enum _Filter { pending, won, all }

class WalletPage extends StatefulWidget {
  final AppState state;

  const WalletPage({super.key, required this.state});

  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> {
  _Filter _filter = _Filter.pending;

  AppState get state => widget.state;

  List<Ticket> get _visible {
    final tickets = [...state.tickets];
    tickets.sort((a, b) {
      final ra = state.resultOf(a);
      final rb = state.resultOf(b);
      final pa = ra.pending ? 0 : 1;
      final pb = rb.pending ? 0 : 1;
      if (pa != pb) return pa - pb;
      return b.issue.compareTo(a.issue);
    });
    switch (_filter) {
      case _Filter.pending:
        return tickets.where((t) => state.resultOf(t).pending).toList();
      case _Filter.won:
        return tickets.where((t) => state.resultOf(t).won).toList();
      case _Filter.all:
        return tickets;
    }
  }

  Future<void> _openEditor({Ticket? ticket}) async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => TicketEditorPage(state: state, ticket: ticket),
    ));
    if (changed == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ticket == null ? '已存入票夹' : '已保存修改')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        color: context.c.red,
        backgroundColor: context.c.surface,
        onRefresh: () => state.sync(force: true),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: _Header(state: state, onSettings: _openSettings, onScan: _openScanner)),
            SliverToBoxAdapter(child: _filters()),
            if (_visible.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyState(
                  hasAny: state.tickets.isNotEmpty,
                  onAdd: () => _openEditor(),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 120),
                sliver: SliverList.separated(
                  itemCount: _visible.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final ticket = _visible[i];
                    final result = state.resultOf(ticket);
                    return TicketCard(
                      ticket: ticket,
                      draw: state.drawForTicket(ticket),
                      result: result,
                      onTap: () => showTicketDetail(context, state, ticket.id),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openScanner() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ScanPage(state: state)),
    );
  }

  void _openSettings() {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => SettingsPage(state: state)));
  }

  Widget _filters() {
    final pending = state.tickets.where((t) => state.resultOf(t).pending).length;
    final won = state.tickets.where((t) => state.resultOf(t).won).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 14),
      child: Row(
        children: [
          ModeChip(
            label: '待开奖',
            count: pending,
            active: _filter == _Filter.pending,
            onTap: () => setState(() => _filter = _Filter.pending),
          ),
          const SizedBox(width: 8),
          ModeChip(
            label: '已中奖',
            count: won,
            active: _filter == _Filter.won,
            onTap: () => setState(() => _filter = _Filter.won),
          ),
          const SizedBox(width: 8),
          ModeChip(
            label: '全部',
            count: state.tickets.length,
            active: _filter == _Filter.all,
            onTap: () => setState(() => _filter = _Filter.all),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final AppState state;
  final VoidCallback onSettings;
  final VoidCallback onScan;

  const _Header({required this.state, required this.onSettings, required this.onScan});

  @override
  Widget build(BuildContext context) {
    final summary = state.summary;
    final now = DateTime.now();
    final next = <(GameConfig, DateTime)>[];
    for (final game in GameConfig.all) {
      final at = nextDrawDate(game, now);
      if (at != null) next.add((game, at));
    }
    next.sort((a, b) => a.$2.compareTo(b.$2));
    final upcoming = next.isEmpty ? null : next.first;

    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.75, -1.15),
                  radius: 1.15,
                  colors: [context.c.red.withValues(alpha: 0.28), context.c.red.withValues(alpha: 0.0)],
                  stops: const [0, 1],
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: context.c.red,
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: [
                          BoxShadow(color: context.c.red.withValues(alpha: 0.4), blurRadius: 16, offset: const Offset(0, 4)),
                        ],
                      ),
                      child: const Text(
                        '票',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      '票夹',
                      style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: 1.5),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: onScan,
                      icon: const Icon(Icons.photo_camera_rounded, size: 21),
                      color: context.c.muted,
                      visualDensity: VisualDensity.compact,
                      tooltip: '拍照记一笔',
                    ),
                    _SyncButton(state: state),
                    IconButton(
                      onPressed: onSettings,
                      icon: const Icon(Icons.tune_rounded, size: 21),
                      color: context.c.muted,
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text('净收益', style: label(11.5, context.c.muted)),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '¥${formatMoney(summary.net)}',
                      style: money(40, color: summary.net > 0 ? context.c.gold : (summary.net < 0 ? context.c.ink : context.c.muted)),
                    ),
                    const SizedBox(width: 10),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        summary.invested == 0
                            ? '还没有投入'
                            : '回本 ×${summary.roi.toStringAsFixed(summary.roi >= 10 ? 0 : 2)}',
                        style: label(11.5, summary.roi >= 1 ? context.c.gold : context.c.faint),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    _Stat(title: '累计投入', value: summary.invested, muted: true),
                    _divider(context),
                    _Stat(title: '累计奖金', value: summary.winnings, accent: context.c.gold),
                    _divider(context),
                    _Stat(
                      title: '待开奖',
                      value: summary.pendingCost,
                      muted: true,
                      suffix: '${summary.pendingCount}张'),
                  ],
                ),
                if (upcoming != null) ...[
                  const SizedBox(height: 18),
                  _NextDraw(game: upcoming.$1, at: upcoming.$2),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _divider(BuildContext context) => Container(width: 1, height: 26, color: context.c.line, margin: const EdgeInsets.symmetric(horizontal: 14));
}

class _Stat extends StatelessWidget {
  final int value;
  final Color? accent;
  final bool muted;
  final String? suffix;
  final String title;

  const _Stat({required this.title, required this.value, this.accent, this.muted = false, this.suffix});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: label(10.5, context.c.faint)),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '¥${formatMoney(value)}',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: accent ?? (muted ? context.c.muted : context.c.ink),
                  fontFeatures: tabular,
                ),
              ),
              if (suffix != null) ...[
                const SizedBox(width: 4),
                Text(suffix!, style: label(10, context.c.faint)),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _NextDraw extends StatelessWidget {
  final GameConfig game;
  final DateTime at;

  const _NextDraw({required this.game, required this.at});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isToday = at.year == now.year && at.month == now.month && at.day == now.day;
    final diff = at.difference(now);
    final when = isToday
        ? '今天 ${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}'
        : '${GameConfig.weekdayNames[at.weekday]} ${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    final left = diff.inHours >= 1 ? '还有 ${diff.inHours} 小时' : '还有 ${diff.inMinutes} 分钟';

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      decoration: BoxDecoration(
        color: context.c.ink.withValues(alpha: context.isDark ? 0.03 : 0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.c.line),
      ),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: gameColor(context, game),
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: gameColor(context, game), blurRadius: 8)],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '下一期 ${game.name} · $when 开奖',
            style: TextStyle(fontSize: 12, color: context.c.muted, fontWeight: FontWeight.w500),
          ),
          const Spacer(),
          Text(left, style: label(11, context.c.faint)),
        ],
      ),
    );
  }
}

class _SyncButton extends StatelessWidget {
  final AppState state;

  const _SyncButton({required this.state});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return IconButton(
          onPressed: state.syncing ? null : () => state.sync(force: true),
          icon: state.syncing
              ? SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(strokeWidth: 2, color: context.c.muted),
                )
              : const Icon(Icons.sync_rounded, size: 20),
          color: context.c.muted,
          visualDensity: VisualDensity.compact,
          tooltip: '同步开奖',
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  final bool hasAny;
  final VoidCallback onAdd;

  const _EmptyState({required this.hasAny, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 10, 40, 120),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 86,
              height: 86,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: context.c.line),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [context.c.surface, context.c.bg],
                ),
              ),
              child: Icon(Icons.confirmation_number_outlined, size: 34, color: context.c.faint),
            ),
            const SizedBox(height: 18),
            Text(
              hasAny ? '这里还空着' : '票夹还是空的',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 7),
            Text(
              hasAny ? '换个分类看看，或者再记一张。' : '把买过的彩票记下来，\n开奖后自动对奖、算奖金。',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: context.c.muted, height: 1.6),
            ),
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: onAdd,
              style: OutlinedButton.styleFrom(
                foregroundColor: context.c.ink,
                side: BorderSide(color: context.c.line),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('记第一张'),
            ),
          ],
        ),
      ),
    );
  }
}
