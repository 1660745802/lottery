import 'package:flutter/material.dart';

import '../data/store.dart';
import 'backtest_page.dart';
import 'stats_page.dart';
import 'theme.dart';

/// 分析中心：选号 / 回测 / 战绩三段合一，避免底部塞五个 Tab。
class AnalysisPage extends StatefulWidget {
  final AppState state;

  const AnalysisPage({super.key, required this.state});

  @override
  State<AnalysisPage> createState() => _AnalysisPageState();
}

class _AnalysisPageState extends State<AnalysisPage> {
  int _index = 0;

  static const _tabs = [
    (title: '回测', hint: '选号法到底有没有用'),
    (title: '战绩', hint: '我赚了多少'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text('分析',
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
                  const SizedBox(width: 10),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(_tabs[_index].hint, style: label(11.5, c.faint)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: c.lineSoft),
                ),
                child: Row(
                  children: [
                    for (var i = 0; i < _tabs.length; i++)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _index = i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOut,
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            decoration: BoxDecoration(
                              color: _index == i ? c.red : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              _tabs[i].title,
                              textAlign: TextAlign.center,
                              style: label(13, _index == i ? Colors.white : c.muted).copyWith(
                                fontWeight: _index == i ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _index,
                children: [
                  BacktestPage(state: widget.state, embedded: true),
                  StatsPage(state: widget.state, embedded: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
