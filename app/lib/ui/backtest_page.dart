import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/backtest.dart';
import '../data/models.dart';
import '../data/strategies.dart';
import '../data/store.dart';
import 'components.dart';
import 'theme.dart';

/// 策略回测：用真实历史开奖复盘，验证「选号方法」到底有没有用。
class BacktestPage extends StatefulWidget {
  final AppState state;
  final GameConfig? game;
  final bool embedded;

  const BacktestPage({super.key, required this.state, this.game, this.embedded = false});

  @override
  State<BacktestPage> createState() => _BacktestPageState();
}

class _BacktestPageState extends State<BacktestPage> {
  late GameConfig _game = widget.game ?? GameConfig.ssq;
  int _periods = 100;
  int _bets = 5;
  int _window = 30;
  bool _busy = false;
  String? _error;
  BacktestReport? _report;
  PickStrategy _focus = PickStrategy.random;

  int get _available => widget.state.historyCount(_game.key);
  int get _runnable => (_available - _window).clamp(0, 3000);

  Future<void> _run() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final draws = widget.state.drawsOf(_game.key, limit: 3000);
      final report = await compute(
        backtestEntry,
        BacktestJob(
          BacktestConfig(
            game: _game.key,
            periods: _periods,
            betsPerPeriod: _bets,
            window: _window,
          ),
          draws,
        ),
      );
      if (!mounted) return;
      setState(() => _report = report);
    } catch (err) {
      if (!mounted) return;
      setState(() => _error = '回测失败：$err');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadMore() async {
    await widget.state.loadHistory(periods: 500);
    if (!mounted) return;
    final msg = widget.state.historyMessage;
    if (msg != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) {
        final body = ListView(
          padding: EdgeInsets.fromLTRB(20, widget.embedded ? 4 : 14, 20, 110),
          children: [
            if (!widget.embedded) ...[
              const Text('策略回测',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
              const SizedBox(height: 6),
            ],
            Text('拿真实开奖复盘：每期只看它之前的数据，按策略选号，再和实际开奖对奖。',
                style: label(11.5, context.c.faint).copyWith(height: 1.6)),
            const SizedBox(height: 16),
            _config(),
            const SizedBox(height: 14),
            _dataLine(),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: (_busy || _runnable < 10) ? null : _run,
              style: FilledButton.styleFrom(
                backgroundColor: context.c.mint,
                foregroundColor: Colors.white,
                disabledBackgroundColor: context.c.surfaceHigh,
                disabledForegroundColor: context.c.faint,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: _busy
                  ? const SizedBox(
                      width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.play_arrow_rounded, size: 20),
              label: Text(_busy ? '正在重放历史…' : '开始回测',
                  style: label(14, Colors.white).copyWith(fontWeight: FontWeight.w700)),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              Text(_error!, style: label(12, context.c.red).copyWith(height: 1.5)),
            ],
            if (_report != null) ...[
              const SizedBox(height: 24),
              _result(_report!),
            ] else ...[
              const SizedBox(height: 24),
              _method(),
            ],
          ],
        );

        if (widget.embedded) return body;
        return Scaffold(
          backgroundColor: context.c.bg,
          appBar: AppBar(title: const Text('策略回测')),
          body: SafeArea(bottom: false, child: body),
        );
      },
    );
  }

  Widget _config() => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.c.lineSoft),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                for (final g in GameConfig.all) ...[
                  ModeChip(
                    label: g.shortName,
                    active: g.kind == _game.kind,
                    onTap: () => setState(() {
                      _game = g;
                      _report = null;
                    }),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
            const SizedBox(height: 14),
            _chips('回测期数', [50, 100, 200], _periods, (v) => setState(() {
                  _periods = v;
                  _report = null;
                })),
            const SizedBox(height: 12),
            _chips('每期注数', [1, 3, 5], _bets, (v) => setState(() {
                  _bets = v;
                  _report = null;
                })),
            const SizedBox(height: 12),
            _chips('统计窗口', [30, 60], _window, (v) => setState(() {
                  _window = v;
                  _report = null;
                }), suffix: ' 期'),
          ],
        ),
      );

  Widget _chips(String title, List<int> values, int current, ValueChanged<int> onTap, {String suffix = ''}) => Row(
        children: [
          SizedBox(width: 66, child: Text(title, style: label(12, context.c.muted))),
          for (final v in values) ...[
            ModeChip(label: '$v$suffix', active: v == current, onTap: () => onTap(v)),
            const SizedBox(width: 8),
          ],
        ],
      );

  Widget _dataLine() {
    final enough = _runnable >= 10;
    return Row(
      children: [
        Icon(enough ? Icons.check_circle_outline_rounded : Icons.info_outline_rounded,
            size: 15, color: enough ? context.c.mint : context.c.gold),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            enough
                ? '本地 ${_game.shortName} $_available 期，最多可回测 $_runnable 期'
                : '本地只有 $_available 期，至少要 ${_window + 10} 期才能回测',
            style: label(11.5, enough ? context.c.muted : context.c.gold),
          ),
        ),
        if (!enough || _available < 300)
          TextButton(
            onPressed: widget.state.historyBusy ? null : _loadMore,
            style: TextButton.styleFrom(
              foregroundColor: context.c.red,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 34),
            ),
            child: widget.state.historyBusy
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                : Text('拉更多历史', style: label(12, context.c.red).copyWith(fontWeight: FontWeight.w700)),
          ),
      ],
    );
  }

  Widget _method() => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.c.lineSoft),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('回测怎么算的', style: label(13, context.c.ink).copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            _bullet('逐期往前走：第 N 期只用它之前 $_window 期做统计，不看未来。'),
            _bullet('奖金按当期官方公告算，含派奖；大乐透 2026 年前的期按九奖级旧规对奖。'),
            _bullet('五种策略跑同一段历史、同样的注数，纯机选作为基线。'),
            _bullet('固定奖理论期望用超几何分布精确算，不是抽样估计。'),
            const SizedBox(height: 10),
            Text('一、二等奖是浮动奖，回测里按当期公告金额计入，但样本里通常一次都碰不到。',
                style: label(11, context.c.faint).copyWith(height: 1.6)),
          ],
        ),
      );

  Widget _bullet(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 5, right: 8),
              child: Icon(Icons.circle, size: 4, color: context.c.faint),
            ),
            Expanded(child: Text(text, style: label(11.5, context.c.muted).copyWith(height: 1.55))),
          ],
        ),
      );

  Widget _result(BacktestReport report) {
    if (report.sample == 0) {
      return Text('历史数据不够，先拉更多历史。', style: label(12, context.c.gold));
    }
    final focus = report.reports.firstWhere(
      (r) => r.strategy == _focus,
      orElse: () => report.reports.first,
    );
    final maxRoi = report.reports.map((r) => r.roi).reduce((a, b) => a > b ? a : b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel('回测结果'),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: context.c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.c.lineSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${report.fromIssue} → ${report.toIssue}',
                  style: money(15, color: context.c.ink, weight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('${report.fromDate} 至 ${report.toDate} · ${report.sample} 期 · 每期 $_bets 注',
                  style: label(11, context.c.faint)),
              const SizedBox(height: 16),
              for (final r in report.reports) _strategyRow(r, maxRoi),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _conclusion(report),
        const SizedBox(height: 20),
        SectionLabel('${focus.strategy.title} · 资金曲线'),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: context.c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.c.lineSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 96,
                width: double.infinity,
                child: CustomPaint(painter: _CurvePainter(focus.curve, context.c)),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _mini('累计净收益', '${focus.net >= 0 ? '+' : ''}${formatMoney(focus.net)}',
                      focus.net >= 0 ? context.c.mint : context.c.red)),
                  Expanded(child: _mini('最大回撤', formatMoney(focus.maxDrawdown), context.c.muted)),
                  Expanded(child: _mini('中奖期数', '${focus.hitPeriods}/${report.sample}', context.c.muted)),
                ],
              ),
              if (focus.bestPeriod != null && focus.bestPeriod!.prize > 0) ...[
                const SizedBox(height: 12),
                Text(
                  '最好一期 ${focus.bestPeriod!.issue}：中 ${focus.bestPeriod!.hitBets} 注，¥${formatMoney(focus.bestPeriod!.prize)}',
                  style: label(11.5, context.c.gold),
                ),
              ],
              if (focus.levelCounts.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final entry in focus.levelCounts.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: context.c.surfaceHigh,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text('${levelName(_game, entry.key)} ×${entry.value}',
                            style: label(10.5, context.c.muted)),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _strategyRow(StrategyReport r, double maxRoi) {
    final selected = r.strategy == _focus;
    final isBase = r.strategy == PickStrategy.random;
    final width = maxRoi <= 0 ? 0.0 : (r.roi / maxRoi).clamp(0.0, 1.0);
    return Pressable(
      onTap: () => setState(() => _focus = r.strategy),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(r.strategy.title,
                    style: label(12.5, selected ? context.c.ink : context.c.muted)
                        .copyWith(fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
                if (isBase) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: context.c.blue.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text('基线', style: label(9.5, context.c.blueSoft)),
                  ),
                ],
                const Spacer(),
                Text('${(r.roi * 100).toStringAsFixed(1)}%',
                    style: money(13, color: r.net >= 0 ? context.c.mint : context.c.ink, weight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: width,
                minHeight: 6,
                backgroundColor: context.c.surfaceHigh,
                valueColor: AlwaysStoppedAnimation(
                  isBase ? context.c.blue : (r.net >= 0 ? context.c.mint : context.c.red),
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text('投入 ¥${formatMoney(r.cost)} · 奖金 ¥${formatMoney(r.prize)} · 中 ${r.winBets}/${r.bets} 注',
                style: label(10.5, context.c.faint)),
          ],
        ),
      ),
    );
  }

  Widget _conclusion(BacktestReport report) {
    final base = report.baseline;
    final theory = report.fixedExpectation / _game.price;
    final best = report.best;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.c.gold.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.c.gold.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.science_outlined, size: 16, color: context.c.gold),
              const SizedBox(width: 8),
              Text('这段历史说明了什么', style: label(13, context.c.ink).copyWith(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '固定奖的理论回报是 ${(theory * 100).toStringAsFixed(1)}%（每注期望 ¥${report.fixedExpectation.toStringAsFixed(2)}，不含一二等奖）。',
            style: label(11.5, context.c.muted).copyWith(height: 1.65),
          ),
          const SizedBox(height: 6),
          Text(
            base == null || best.strategy != PickStrategy.random
                ? '这段历史里最好的是「${best.strategy.title}」${(best.roi * 100).toStringAsFixed(1)}%，'
                    '纯机选基线 ${(base!.roi * 100).toStringAsFixed(1)}%，各策略相差 ${(report.roiSpread * 100).toStringAsFixed(1)} 个百分点。'
                : '这段历史里纯机选反而最好（${(best.roi * 100).toStringAsFixed(1)}%），'
                    '最低的「${report.worst.strategy.title}」只有 ${(report.worst.roi * 100).toStringAsFixed(1)}%，'
                    '相差 ${(report.roiSpread * 100).toStringAsFixed(1)} 个百分点。',
            style: label(11.5, context.c.muted).copyWith(height: 1.65),
          ),
          const SizedBox(height: 8),
          Text(
            '这个差距来自运气而不是方法：${report.sample} 期、每期 $_bets 注的样本量太小，'
            '换一段历史排名就会变。彩票每期独立随机，任何选号法都不改变中奖概率。',
            style: label(11.5, context.c.muted).copyWith(height: 1.65),
          ),
        ],
      ),
    );
  }

  Widget _mini(String title, String value, Color color) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: label(10.5, context.c.faint)),
          const SizedBox(height: 4),
          Text(value, style: money(14, color: color, weight: FontWeight.w700)),
        ],
      );
}

class _CurvePainter extends CustomPainter {
  final List<int> curve;
  final Palette c;

  _CurvePainter(this.curve, this.c);

  @override
  void paint(Canvas canvas, Size size) {
    if (curve.length < 2) return;
    final minV = curve.reduce((a, b) => a < b ? a : b);
    final maxV = curve.reduce((a, b) => a > b ? a : b);
    final lo = minV < 0 ? minV : 0;
    final hi = maxV > 0 ? maxV : 1;
    final span = (hi - lo) == 0 ? 1 : (hi - lo);
    double y(num v) => size.height - (v - lo) / span * size.height;
    double x(int i) => i / (curve.length - 1) * size.width;

    final zero = Paint()
      ..color = c.line
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, y(0)), Offset(size.width, y(0)), zero);

    final path = Path()..moveTo(x(0), y(curve.first));
    for (var i = 1; i < curve.length; i++) {
      path.lineTo(x(i), y(curve[i]));
    }

    final fill = Path.from(path)
      ..lineTo(size.width, y(0))
      ..lineTo(0, y(0))
      ..close();
    final down = curve.last < 0;
    canvas.drawPath(
      fill,
      Paint()..color = (down ? c.red : c.mint).withValues(alpha: 0.12),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = down ? c.red : c.mint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _CurvePainter old) => old.curve != curve || old.c != c;
}
