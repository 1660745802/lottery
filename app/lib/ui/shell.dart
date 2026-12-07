import 'package:flutter/material.dart';

import '../data/store.dart';
import 'analysis_page.dart';
import 'draws_page.dart';
import 'scan_page.dart';
import 'ticket_editor.dart';
import 'settings_page.dart';
import 'theme.dart';
import 'update_dialog.dart';
import 'wallet_page.dart';

class AppShell extends StatefulWidget {
  final AppState state;

  const AppShell({super.key, required this.state});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  bool _updatePrompted = false;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_watchUpdate);
    WidgetsBinding.instance.addPostFrameCallback((_) => _watchUpdate());
  }

  @override
  void dispose() {
    widget.state.removeListener(_watchUpdate);
    super.dispose();
  }

  void _watchUpdate() {
    if (_updatePrompted || !mounted) return;
    if (widget.state.pendingUpdate == null) return;
    _updatePrompted = true;
    maybePromptUpdate(context, widget.state);
  }

  static const _tabs = [
    (icon: Icons.receipt_long_outlined, active: Icons.receipt_long_rounded, label: '票夹'),
    (icon: Icons.ballot_outlined, active: Icons.ballot_rounded, label: '开奖'),
    (icon: Icons.insights_outlined, active: Icons.insights_rounded, label: '分析'),
    (icon: Icons.tune_rounded, active: Icons.tune_rounded, label: '设置'),
  ];

  Future<void> _openEditor() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => TicketEditorPage(state: widget.state)),
    );
    if (saved == true && mounted) {
      setState(() => _index = 0);
    }
  }

  Future<void> _openScanner() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ScanPage(state: widget.state)),
    );
    if (saved == true && mounted) {
      setState(() => _index = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.c.bg,
      body: Stack(
        children: [
          Positioned.fill(
            child: IndexedStack(
              index: _index,
              children: [
                WalletPage(state: widget.state),
                DrawsPage(state: widget.state),
                AnalysisPage(state: widget.state),
                SettingsPage(state: widget.state),
              ],
            ),
          ),
          if (_index == 0)
            Positioned(
              right: 18,
              bottom: 76,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FloatingActionButton.small(
                    heroTag: 'scan-ticket',
                    onPressed: _openScanner,
                    backgroundColor: context.c.surfaceHigh,
                    foregroundColor: context.c.ink,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: context.c.line),
                    ),
                    child: const Icon(Icons.photo_camera_rounded, size: 19),
                  ),
                  const SizedBox(height: 10),
                  FloatingActionButton.extended(
                    heroTag: 'add-ticket',
                    onPressed: _openEditor,
                    backgroundColor: context.c.red,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    extendedPadding: const EdgeInsets.symmetric(horizontal: 20),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: const Text('记一笔', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  ),
                ],
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _BottomBar(
              index: _index,
              tabs: _tabs,
              onTap: (i) => setState(() => _index = i),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  final int index;
  final List<({IconData icon, IconData active, String label})> tabs;
  final ValueChanged<int> onTap;

  const _BottomBar({required this.index, required this.tabs, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.c.bgLift.withValues(alpha: 0.96),
        border: Border(top: BorderSide(color: context.c.lineSoft)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 58,
          child: Row(
            children: [
              for (var i = 0; i < tabs.length; i++)
                Expanded(
                  child: InkResponse(
                    onTap: () => onTap(i),
                    radius: 40,
                    splashColor: Colors.transparent,
                    hoverColor: Colors.transparent,
                    focusColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          i == index ? tabs[i].active : tabs[i].icon,
                          size: 21,
                          color: i == index ? context.c.redSoft : context.c.faint,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tabs[i].label,
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: 0.6,
                            fontWeight: i == index ? FontWeight.w700 : FontWeight.w500,
                            color: i == index ? context.c.ink : context.c.faint,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
