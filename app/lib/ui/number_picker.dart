import 'package:flutter/material.dart';

import '../data/models.dart';
import 'components.dart';
import 'theme.dart';

Future<BetRow?> showNumberPicker(
  BuildContext context, {
  required GameConfig game,
  BetRow? initial,
}) {
  return showModalBottomSheet<BetRow>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.65),
    builder: (_) => _NumberPickerSheet(game: game, initial: initial),
  );
}

class _NumberPickerSheet extends StatefulWidget {
  final GameConfig game;
  final BetRow? initial;

  const _NumberPickerSheet({required this.game, this.initial});

  @override
  State<_NumberPickerSheet> createState() => _NumberPickerSheetState();
}

class _NumberPickerSheetState extends State<_NumberPickerSheet> {
  late final Set<int> _front = {...?widget.initial?.front};
  late final Set<int> _back = {...?widget.initial?.back};

  GameConfig get game => widget.game;

  bool get _valid => _front.length >= game.frontPick && _back.length >= game.backPick;

  void _toggle(Set<int> set, int value, int max) {
    setState(() {
      if (set.contains(value)) {
        set.remove(value);
        return;
      }
      if (set.length >= max) {
        if (max == 1) {
          set
            ..clear()
            ..add(value);
        }
        return;
      }
      set.add(value);
    });
  }

  void _random() {
    final rnd = DateTime.now().microsecondsSinceEpoch;
    final f = <int>{};
    final b = <int>{};
    while (f.length < game.frontPick) {
      f.add((rnd >> (f.length * 3) & 0x7fffffff) % game.frontMax + 1);
    }
    while (b.length < game.backPick) {
      b.add((rnd >> (b.length * 5 + 3) & 0x7fffffff) % game.backMax + 1);
    }
    setState(() {
      _front
        ..clear()
        ..addAll(f);
      _back
        ..clear()
        ..addAll(b);
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsets.only(bottom: bottom),
      decoration: BoxDecoration(
        color: context.c.bgLift,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: context.c.line)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(color: context.c.line, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                Row(
                  children: [
                    Text('选择号码', style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(width: 10),
                    Text(game.name, style: TextStyle(fontSize: 12, color: gameColor(context, game))),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _random,
                      icon: const Icon(Icons.casino_outlined, size: 17),
                      label: const Text('机选'),
                      style: TextButton.styleFrom(foregroundColor: context.c.gold),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _zoneHeader('${game.frontLabel} · 选 ${game.frontPick} 个', _front.length, game.frontPick),
                const SizedBox(height: 10),
                _grid(_front, game.frontMax, context.c.red, game.frontPick),
                const SizedBox(height: 18),
                _zoneHeader('${game.backLabel} · 选 ${game.backPick} 个', _back.length, game.backPick),
                const SizedBox(height: 10),
                _grid(_back, game.backMax, context.c.blue, game.backPick),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setState(() {
                          _front.clear();
                          _back.clear();
                        }),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: context.c.muted,
                          side: BorderSide(color: context.c.line),
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: const Text('清空'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: _valid
                            ? () {
                                Navigator.of(context).pop(BetRow(
                                  front: _front.toList()..sort(),
                                  back: _back.toList()..sort(),
                                ));
                              }
                            : null,
                        style: FilledButton.styleFrom(
                          backgroundColor: gameColor(context, game),
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: context.c.surfaceHigh,
                          disabledForegroundColor: context.c.faint,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: Text(_valid ? '确定' : '还差 ${_missing()} 个'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  int _missing() =>
      (game.frontPick - _front.length).clamp(0, 99) + (game.backPick - _back.length).clamp(0, 99);

  Widget _zoneHeader(String label, int current, int required) {
    return Row(
      children: [
        Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.c.ink)),
        const Spacer(),
        Text(
          '$current / $required',
          style: TextStyle(
            fontSize: 12,
            color: current >= required ? context.c.mint : context.c.faint,
            fontFeatures: tabular,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _grid(Set<int> selected, int max, Color color, int limit) {
    return LayoutBuilder(builder: (context, constraints) {
      const columns = 7;
      const gap = 7.0;
      final cell = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (var n = 1; n <= max; n++)
            GestureDetector(
              onTap: () => _toggle(selected, n, limit),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: cell,
                height: cell,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected.contains(n) ? color : context.c.surface,
                  borderRadius: BorderRadius.circular(cell / 2),
                  border: Border.all(
                    color: selected.contains(n) ? color : context.c.line,
                    width: 1.1,
                  ),
                  boxShadow: selected.contains(n)
                      ? [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 10)]
                      : null,
                ),
                child: Text(
                  two(n),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: selected.contains(n) ? Colors.white : context.c.muted,
                    fontFeatures: tabular,
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }
}
