import 'package:flutter/material.dart';

import '../data/models.dart';
import 'theme.dart';

Color gameColor(BuildContext context, GameConfig game) =>
    game.kind == GameKind.ssq ? context.c.red : context.c.blue;

class Ball extends StatelessWidget {
  final int value;
  final Color color;
  final bool filled;
  final bool glowing;
  final double size;

  const Ball(
    this.value, {
    super.key,
    required this.color,
    this.filled = false,
    this.glowing = false,
    this.size = 28,
  });

  @override
  Widget build(BuildContext context) {
    size / 2;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? color : color.withValues(alpha: 0.06),
        border: Border.all(
          color: filled ? color.withValues(alpha: 0.9) : color.withValues(alpha: 0.35),
          width: 1.2,
        ),
        boxShadow: glowing
            ? [BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 12, spreadRadius: 1)]
            : null,
      ),
      child: Text(
        two(value),
        style: TextStyle(
          fontSize: size * 0.39,
          height: 1,
          fontWeight: FontWeight.w700,
          color: filled ? Colors.white : color.withValues(alpha: 0.85),
          fontFeatures: tabular,
        ),
      ),
    );
  }
}

class DashedDivider extends StatelessWidget {
  final Color? color;
  final double dash;
  final double gap;
  final double height;

  const DashedDivider({
    super.key,
    this.color,
    this.dash = 5,
    this.gap = 4,
    this.height = 1,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => CustomPaint(
        size: Size(constraints.maxWidth, height),
        painter: _DashPainter(color: color ?? context.c.line, dash: dash, gap: gap, height: height),
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  final Color color;
  final double dash;
  final double gap;
  final double height;

  _DashPainter({required this.color, required this.dash, required this.gap, required this.height});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = height
      ..strokeCap = StrokeCap.round;
    var x = 0.0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, height / 2), Offset((x + dash).clamp(0, size.width), height / 2), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter old) => old.color != color || old.dash != dash || old.gap != gap;
}

class GameTag extends StatelessWidget {
  final GameConfig game;
  final bool small;

  const GameTag(this.game, {super.key, this.small = false});

  @override
  Widget build(BuildContext context) {
    final color = gameColor(context, game);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: small ? 6 : 7,
          height: small ? 6 : 7,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 6)],
          ),
        ),
        const SizedBox(width: 6),
        Text(
          game.name,
          style: TextStyle(
            fontSize: small ? 11.5 : 13,
            color: context.c.ink,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
          ),
        ),
      ],
    );
  }
}

class StatusBadge extends StatelessWidget {
  final TicketResult result;
  final GameConfig game;
  final bool compact;

  const StatusBadge({super.key, required this.result, required this.game, this.compact = false});

  @override
  Widget build(BuildContext context) {
    if (result.pending) {
      return _pill('待开奖', context.c.muted, context.c.muted.withValues(alpha: 0.08));
    }
    if (!result.won) {
      return _pill('未中奖', context.c.faint, context.c.ink.withValues(alpha: context.isDark ? 0.03 : 0.04));
    }
    final amount = result.totalAmount > 0 ? '¥${formatMoney(result.totalAmount)}' : '浮动奖';
    return _pill(
      '${levelName(game, result.bestLevel)} · $amount',
      context.c.gold,
      context.c.gold.withValues(alpha: 0.12),
      bold: true,
    );
  }

  Widget _pill(String text, Color color, Color bg, {bool bold = false}) => Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: compact ? 4 : 5),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Text(
          text,
          style: TextStyle(
            fontSize: compact ? 11 : 12,
            height: 1.1,
            color: color,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
      );
}

class ModeChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  final int? count;

  const ModeChip({super.key, required this.label, required this.active, required this.onTap, this.count});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? context.c.ink : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: active ? context.c.ink : context.c.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: active ? context.c.bg : context.c.muted,
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 5),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: active ? context.c.bg.withValues(alpha: 0.5) : context.c.faint,
                  fontFeatures: tabular,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;

  const SectionLabel(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 12),
      child: Row(
        children: [
          Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
          const Spacer(),
          ?trailing
        ],
      ),
    );
  }
}

class BallsRow extends StatelessWidget {
  final List<int> front;
  final List<int> back;
  final Set<int> hitFront;
  final Set<int> hitBack;
  final GameConfig game;
  final double size;
  final bool filled;

  const BallsRow({
    super.key,
    required this.front,
    required this.back,
    required this.game,
    this.hitFront = const {},
    this.hitBack = const {},
    this.size = 27,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    final frontColor = game.kind == GameKind.ssq ? context.c.red : context.c.red;
    final backColor = game.kind == GameKind.ssq ? context.c.blue : context.c.blue;
    return Wrap(
      spacing: 5,
      runSpacing: 5,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final n in front)
          Ball(
            n,
            color: frontColor,
            filled: filled || hitFront.contains(n),
            glowing: !filled && hitFront.contains(n),
            size: size,
          ),
        Container(
          width: 6,
          height: 1.4,
          margin: const EdgeInsets.symmetric(horizontal: 1),
          color: context.c.faint,
        ),
        for (final n in back)
          Ball(
            n,
            color: backColor,
            filled: filled || hitBack.contains(n),
            glowing: !filled && hitBack.contains(n),
            size: size,
          ),
      ],
    );
  }
}

class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const Pressable({super.key, required this.child, this.onTap, this.onLongPress});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 120),
        scale: _down ? 0.985 : 1,
        child: widget.child,
      ),
    );
  }
}
