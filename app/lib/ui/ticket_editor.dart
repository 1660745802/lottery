import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import 'components.dart';
import 'number_picker.dart';
import 'theme.dart';

class TicketEditorPage extends StatefulWidget {
  final AppState state;
  final Ticket? ticket;

  /// 预填内容（拍照识别），保存时仍按新增处理。
  final Ticket? draft;

  const TicketEditorPage({super.key, required this.state, this.ticket, this.draft});

  @override
  State<TicketEditorPage> createState() => _TicketEditorPageState();
}

class _TicketEditorPageState extends State<TicketEditorPage> {
  late GameConfig _game;
  late final TextEditingController _issue;
  late final TextEditingController _note;
  late List<BetRow> _rows;
  late int _multiplier;
  late bool _append;
  String? _buyDate;
  bool _saving = false;

  bool get _isEdit => widget.ticket != null;

  @override
  void initState() {
    super.initState();
    final t = widget.ticket ?? widget.draft;
    _game = t != null ? t.config : GameConfig.ssq;
    _issue = TextEditingController(text: t?.issue ?? widget.state.suggestedIssue(_game));
    _note = TextEditingController(text: t?.note ?? '');
    _rows = t != null ? [...t.rows] : [];
    _multiplier = t?.multiplier ?? 1;
    _append = t?.append ?? false;
    _buyDate = t?.buyDate ?? _today();
  }

  String _today() {
    final now = DateTime.now();
    return '${now.year}-${two(now.month)}-${two(now.day)}';
  }

  @override
  void dispose() {
    _issue.dispose();
    _note.dispose();
    super.dispose();
  }

  int get _betCount => _rows.fold(0, (sum, r) => sum + betCountOf(_game, r));

  int get _cost => (_append ? _game.appendPrice : _game.price) * _betCount * _multiplier;

  void _switchGame(GameConfig game) {
    if (game.kind == _game.kind) return;
    setState(() {
      _game = game;
      _rows = [];
      _append = false;
      _issue.text = widget.state.suggestedIssue(game);
    });
  }

  Future<void> _addBet({int? index}) async {
    final picked = await showNumberPicker(
      context,
      game: _game,
      initial: index != null ? _rows[index] : null,
    );
    if (picked == null) return;
    setState(() {
      if (index != null) {
        _rows[index] = picked;
      } else {
        _rows.add(picked);
      }
    });
  }

  Future<void> _quickPick() async {
    final picked = await showNumberPicker(context, game: _game);
    if (picked == null) return;
    setState(() => _rows.add(picked));
  }

  Future<void> _paste() async {
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('粘贴号码'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '每行一注，前区和后区用 + 分隔，例如：\n01 05 09 12 18 23 + 07',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              style: const TextStyle(height: 1.5, fontFeatures: tabular),
              decoration: const InputDecoration(hintText: '01 05 09 12 18 23 + 07'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('解析')),
        ],
      ),
    );
    if (text == null || text.trim().isEmpty) return;

    final bets = <BetRow>[];
    final errors = <String>[];
    for (final line in text.split(RegExp(r'[\n;；]+'))) {
      if (line.trim().isEmpty) continue;
      try {
        bets.add(_parseLine(line.trim(), _game));
      } on FormatException catch (e) {
        errors.add(e.message);
      }
    }
    if (bets.isNotEmpty) {
      setState(() => _rows.addAll(bets));
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(errors.isEmpty ? '已添加 ${bets.length} 注' : '添加 ${bets.length} 注，${errors.first}'),
    ));
  }

  Future<void> _pickDate() async {
    final current = DateTime.tryParse(_buyDate ?? '') ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      helpText: '购买日期',
      cancelText: '取消',
      confirmText: '确定',
    );
    if (picked != null) {
      setState(() => _buyDate = '${picked.year}-${two(picked.month)}-${two(picked.day)}');
    }
  }

  Future<void> _save() async {
    if (_rows.isEmpty) {
      _toast('请先选择号码');
      return;
    }
    final issue = _issue.text.trim();
    if (!RegExp(r'^\d{5,7}$').hasMatch(issue)) {
      _toast('期号应为 5-7 位数字');
      return;
    }
    setState(() => _saving = true);
    final now = DateTime.now().toIso8601String();
    final ticket = Ticket(
      id: widget.ticket?.id ?? DateTime.now().microsecondsSinceEpoch.toRadixString(36),
      game: _game.key,
      issue: issue,
      rows: _rows,
      multiplier: _multiplier,
      append: _game.hasAppend && _append,
      buyDate: _buyDate,
      note: _note.text.trim(),
      claimed: widget.ticket?.claimed ?? false,
      createdAt: widget.ticket?.createdAt ?? now,
      updatedAt: now,
    );
    final error = _isEdit ? await widget.state.updateTicket(ticket) : await widget.state.addTicket(ticket);
    if (!mounted) return;
    setState(() => _saving = false);
    if (error != null) {
      _toast(error);
      return;
    }
    Navigator.of(context).pop(true);
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除这张彩票？'),
        content: const Text('删除后无法恢复。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: context.c.red),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.state.deleteTicket(widget.ticket!.id);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewPadding.bottom;
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? '编辑彩票' : '记录彩票'),
        actions: [
          if (_isEdit)
            IconButton(
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: '删除',
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 140),
        children: [
          Row(
            children: [
              for (final game in GameConfig.all) ...[
                Expanded(
                  child: _GameOption(
                    game: game,
                    selected: game.kind == _game.kind,
                    onTap: () => _switchGame(game),
                  ),
                ),
                if (game != GameConfig.all.last) const SizedBox(width: 10),
              ],
            ],
          ),
          const SizedBox(height: 22),
          _label('期号'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _issue,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, fontFeatures: tabular, letterSpacing: 1),
                  decoration: InputDecoration(
                    hintText: '${DateTime.now().year}001',
                    suffixIcon: IconButton(
                      tooltip: '填入下一期',
                      icon: Icon(Icons.bolt_rounded, size: 19, color: context.c.gold),
                      onPressed: () => setState(() => _issue.text = widget.state.suggestedIssue(_game)),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${_game.drawDayText} ${_game.drawTime} 开奖',
            style: label(11.5, context.c.faint),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              _label('投注号码'),
              const Spacer(),
              Text(
                _rows.isEmpty
                    ? '还没选号'
                    : '$_betCount 注 · ¥${formatMoney(_cost)}',
                style: label(11.5, context.c.muted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_rows.isEmpty)
            _EmptyBetSlots(onTap: _addBet)
          else
            ...List.generate(_rows.length, (i) {
              final row = _rows[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Pressable(
                  onTap: () => _addBet(index: i),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
                    decoration: BoxDecoration(
                      color: context.c.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: context.c.line),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: context.c.surfaceHigh,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            '${i + 1}',
                            style: label(11, context.c.faint).copyWith(fontFeatures: tabular),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: BallsRow(
                            front: row.front,
                            back: row.back,
                            game: _game,
                            size: 24,
                            filled: true,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() => _rows.removeAt(i)),
                          icon: Icon(Icons.close_rounded, size: 16, color: context.c.faint),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          if (_rows.isNotEmpty) const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _addBet,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('添加一注'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: context.c.ink,
                    side: BorderSide(color: context.c.line),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _GhostButton(icon: Icons.casino_outlined, label: '机选', onTap: _quickPick),
              const SizedBox(width: 8),
              _GhostButton(icon: Icons.content_paste_rounded, label: '粘贴', onTap: _paste),
            ],
          ),
          const SizedBox(height: 26),
          _label('倍数'),
          const SizedBox(height: 10),
          Row(
            children: [
              _StepButton(
                icon: Icons.remove_rounded,
                onTap: _multiplier > 1 ? () => setState(() => _multiplier--) : null,
              ),
              SizedBox(
                width: 64,
                child: Text(
                  '$_multiplier',
                  textAlign: TextAlign.center,
                  style: money(20),
                ),
              ),
              _StepButton(
                icon: Icons.add_rounded,
                onTap: _multiplier < 99 ? () => setState(() => _multiplier++) : null,
              ),
              const Spacer(),
              for (final m in [1, 2, 5, 10])
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: GestureDetector(
                    onTap: () => setState(() => _multiplier = m),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                      decoration: BoxDecoration(
                        color: _multiplier == m ? context.c.ink : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: _multiplier == m ? context.c.ink : context.c.line),
                      ),
                      child: Text(
                        '${m}x',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _multiplier == m ? context.c.bg : context.c.muted,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (_game.hasAppend) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              decoration: BoxDecoration(
                color: context.c.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: context.c.line),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('追加投注', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 3),
                        Text('每注 ${_game.appendPrice} 元，一二等奖多得 80%', style: label(11.5, context.c.faint)),
                      ],
                    ),
                  ),
                  Switch(
                    value: _append,
                    onChanged: (v) => setState(() => _append = v),
                    activeThumbColor: context.c.blueSoft,
                    activeTrackColor: context.c.blue.withValues(alpha: 0.4),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          _label('购买日期'),
          const SizedBox(height: 8),
          Pressable(
            onTap: _pickDate,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: context.c.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: context.c.line),
              ),
              child: Row(
                children: [
                  Icon(Icons.event_outlined, size: 18, color: context.c.muted),
                  const SizedBox(width: 10),
                  Text(_buyDate ?? '未填写', style: const TextStyle(fontSize: 14)),
                  const Spacer(),
                  Icon(Icons.chevron_right_rounded, size: 20, color: context.c.faint),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          _label('备注'),
          const SizedBox(height: 8),
          TextField(
            controller: _note,
            maxLines: 2,
            decoration: const InputDecoration(hintText: '比如：公司楼下彩票站'),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: EdgeInsets.fromLTRB(18, 12, 18, 12 + bottom),
        decoration: BoxDecoration(
          color: context.c.bgLift,
          border: Border(top: BorderSide(color: context.c.line)),
        ),
        child: Row(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('合计', style: label(11, context.c.faint)),
                const SizedBox(height: 2),
                Text('¥${formatMoney(_cost)}', style: money(24)),
              ],
            ),
            const SizedBox(width: 16),
            Expanded(
              child: FilledButton(
                onPressed: (_saving || _rows.isEmpty) ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: context.c.red,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: context.c.surfaceHigh,
                  disabledForegroundColor: context.c.faint,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text(
                  _saving ? '保存中…' : (_isEdit ? '保存修改' : '存进票夹'),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String text) => Text(
        text,
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: context.c.muted, letterSpacing: 0.6),
      );
}

class _GameOption extends StatelessWidget {
  final GameConfig game;
  final bool selected;
  final VoidCallback onTap;

  const _GameOption({required this.game, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = gameColor(context, game);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.12) : context.c.surface,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: selected ? color.withValues(alpha: 0.6) : context.c.line, width: selected ? 1.4 : 1),
        ),
        child: Column(
          children: [
            Text(
              game.name,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: selected ? context.c.ink : context.c.muted,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              game.kind == GameKind.ssq ? '6 红 + 1 蓝' : '5 前 + 2 后',
              style: label(10.5, selected ? color : context.c.faint),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;

  const _StepButton({required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: context.c.surface,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: context.c.line),
        ),
        child: Icon(icon, size: 18, color: onTap == null ? context.c.faint : context.c.ink),
      ),
    );
  }
}

class _GhostButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _GhostButton({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: context.c.muted,
        side: BorderSide(color: context.c.line),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }
}

class _EmptyBetSlots extends StatelessWidget {
  final VoidCallback onTap;

  const _EmptyBetSlots({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 26),
        decoration: BoxDecoration(
          color: context.c.surface.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.c.line),
        ),
        child: Column(
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: context.c.surfaceHigh,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.add_rounded, color: context.c.muted, size: 22),
            ),
            const SizedBox(height: 10),
            const Text('选择号码', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 3),
            Text('手选、机选或粘贴都可以', style: label(11.5, context.c.faint)),
          ],
        ),
      ),
    );
  }
}

BetRow _parseLine(String line, GameConfig game) {
  final normalized = line.replaceAll(RegExp(r'[＋|/]'), '+');
  List<int> numbers(String s) => RegExp(r'\d{1,2}')
      .allMatches(s)
      .map((m) => int.parse(m.group(0)!))
      .toList();

  List<int> front;
  List<int> back;
  if (normalized.contains('+')) {
    final parts = normalized.split('+');
    front = numbers(parts.first);
    back = numbers(parts.sublist(1).join(' '));
  } else {
    final all = numbers(normalized);
    if (all.length < game.frontPick + game.backPick) {
      throw const FormatException('号码数量不足');
    }
    front = all.take(all.length - game.backPick).toList();
    back = all.skip(all.length - game.backPick).toList();
  }
  if (front.length < game.frontPick || back.length < game.backPick) {
    throw const FormatException('号码数量不足');
  }
  if (front.any((v) => v < 1 || v > game.frontMax) || back.any((v) => v < 1 || v > game.backMax)) {
    throw const FormatException('号码超出范围');
  }
  return BetRow(front: front.toSet().toList()..sort(), back: back.toSet().toList()..sort());
}
