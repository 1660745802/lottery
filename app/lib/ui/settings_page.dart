import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/csv.dart';
import 'ai_settings_page.dart';
import 'scan_page.dart';
import '../data/models.dart';
import '../data/store.dart';
import 'theme.dart';
import 'update_dialog.dart';

class SettingsPage extends StatelessWidget {
  final AppState state;

  const SettingsPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return Scaffold(
          // 这个页面既可能是底部 Tab，也可能被 push 成独立路由，
          // 必须自带货底色，否则独立路由下透明背景会露出黑底。
          backgroundColor: context.c.bg,
          body: SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
              children: [
                const Text('设置', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
                const SizedBox(height: 20),
                _SyncCard(state: state),
                const SizedBox(height: 18),
                _group(context, '外观', [_ThemePicker(state: state)]),
                const SizedBox(height: 18),
                _group(context, '智能助手', [
                  _Action(
                    icon: Icons.auto_awesome_rounded,
                    title: 'AI 接口',
                    subtitle: state.ai.canSee
                        ? '已配置 ${state.ai.provider.name} · ${state.ai.effectiveVisionModel}'
                        : '填自己的 API Key，开启拍照识别彩票',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => AiSettingsPage(state: state)),
                    ),
                  ),
                  _Action(
                    icon: Icons.photo_camera_rounded,
                    title: '拍照记一笔',
                    subtitle: state.ai.canSee ? '拍彩票自动读号码，存进去前可以改' : '需要先配置带视觉的模型',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => ScanPage(state: state)),
                    ),
                  ),
                ]),
                const SizedBox(height: 18),
                _group(context, '数据', [
                  _Action(
                    icon: Icons.history_rounded,
                    title: '历史开奖数据',
                    subtitle: state.historyBusy
                        ? '正在拉取 ${state.historyDone}/${state.historyTotal} 期…'
                        : '双色球 ${state.historyCount('ssq')} 期 · 大乐透 ${state.historyCount('dlt')} 期，用来核对往期票据',
                    onTap: () {
                      if (!state.historyBusy) _loadHistory(context);
                    },
                  ),
                  _Action(
                    icon: Icons.ios_share_rounded,
                    title: '导出备份',
                    subtitle: '生成 JSON 或 CSV，发到微信、网盘或电脑',
                    onTap: () => _exportSheet(context),
                  ),
                  _Action(
                    icon: Icons.file_download_outlined,
                    title: '导入备份',
                    subtitle: '与现有记录合并，重复的票会自动跳过',
                    onTap: () => _import(context),
                  ),
                ]),
                const SizedBox(height: 18),
                _group(context, '关于', [
                  _Action(
                    icon: Icons.system_update_alt_rounded,
                    title: '检查更新',
                    subtitle: updateSubtitle(state),
                    onTap: () => manualCheckUpdate(context, state),
                  ),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                    leading: _icon(context, Icons.notifications_active_outlined),
                    title: const Text('自动检查更新',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: Text('启动时每天最多查一次，发现新版才提示',
                        style: label(11, context.c.faint).copyWith(height: 1.4)),
                    trailing: Switch(
                      value: state.autoUpdateCheck,
                      onChanged: (v) => state.setAutoUpdateCheck(v),
                    ),
                  ),
                  _Info(
                    icon: Icons.verified_outlined,
                    title: '数据来源',
                    subtitle: '中国福利彩票、中国体育彩票官方公开接口',
                  ),
                  _Info(
                    icon: Icons.lock_outline_rounded,
                    title: '隐私',
                    subtitle: '记录只存本机，导出文件不含 API Key；只有开奖号码和你主动发起的 AI 请求会联网',
                  ),
                  _Info(
                    icon: Icons.payments_outlined,
                    title: '金额说明',
                    subtitle: '大乐透追加票按一二等奖 80% 追加奖金估算，其余奖级按当期公告计算',
                  ),
                  _Info(
                    icon: Icons.casino_outlined,
                    title: '关于选号',
                    subtitle: '彩票每期独立随机，任何号码的中奖概率都一样，机选和精选没有区别',
                  ),
                ]),
                const SizedBox(height: 18),
                _group(context, '危险操作', [
                  _Action(
                    icon: Icons.delete_sweep_outlined,
                    title: '清空所有记录',
                    subtitle: '只删除本机的票据，开奖数据会保留',
                    danger: true,
                    onTap: () => _clear(context),
                  ),
                ]),
                const SizedBox(height: 26),
                Center(
                  child: Column(
                    children: [
                      Text('票夹 · ${state.appVersion}', style: label(11.5, context.c.faint)),
                      const SizedBox(height: 4),
                      Text('手动记账，开奖自动对账', style: label(10.5, context.c.faint.withValues(alpha: 0.7))),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _group(BuildContext context, String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 8),
          child: Text(title, style: label(11, context.c.faint)),
        ),
        // 用 Material 而不是 DecoratedBox 当卡片底，ListTile 的水波纹才画得出来。
        Material(
          color: context.c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: context.c.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) Divider(height: 1, color: context.c.line.withValues(alpha: 0.6), indent: 48),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _loadHistory(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await state.loadHistory(periods: 500);
    if (!context.mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(state.historyMessage ?? '已更新')));
  }

  Future<void> _import(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final picked = await pickImportFile();
    if (picked == null) return;

    List<dynamic> raw = const [];
    final errors = <String>[];
    try {
      if (picked.isJson) {
        final decoded = jsonDecode(picked.content);
        raw = extractTicketsFromJson(decoded);
        if (raw.isEmpty) errors.add('文件里没有找到彩票记录');
        // 完整备份里还带开奖缓存，一并合并，离线也能对奖。
        if (decoded is Map<String, dynamic> && decoded['draws'] is Map) {
          await state.importBackup(decoded);
        }
      } else {
        final parsed = csvToTickets(picked.content);
        raw = parsed.tickets;
        errors.addAll(parsed.errors);
      }
    } catch (err) {
      messenger.showSnackBar(SnackBar(content: Text('无法读取文件：${err.toString().replaceFirst('FormatException: ', '')}')));
      return;
    }

    final report = await state.importTickets(raw);
    if (!context.mounted) return;
    final lines = [report.message];
    if (report.invalid.isNotEmpty) lines.add(report.invalid.first);
    if (errors.isNotEmpty && report.imported == 0) lines.add(errors.first);
    messenger.showSnackBar(SnackBar(content: Text(lines.join('；'))));
  }

  Future<void> _exportSheet(BuildContext context) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.c.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(color: context.c.line, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 16),
              const Text('导出备份', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text('JSON 保留全部字段，适合自己留底；CSV 可以直接用 Excel 打开。',
                  style: label(12, context.c.faint).copyWith(height: 1.5)),
              const SizedBox(height: 16),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _icon(context, Icons.data_object_rounded),
                title: const Text('JSON 备份'),
                subtitle: Text('${state.tickets.length} 张票据，可再次导入', style: label(11, context.c.faint)),
                onTap: () => Navigator.pop(context, 'json'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _icon(context, Icons.table_chart_outlined),
                title: const Text('CSV 表格'),
                subtitle: Text('Excel / Numbers 可直接编辑', style: label(11, context.c.faint)),
                onTap: () => Navigator.pop(context, 'csv'),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final path = choice == 'csv'
          ? await exportCsvToTemp(state.tickets)
          : await exportJsonToTemp(state.tickets);
      await shareFile(path, subject: '票夹备份');
    } catch (err) {
      messenger.showSnackBar(SnackBar(content: Text('导出失败：$err')));
    }
  }

  Future<void> _clear(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.c.surfaceHigh,
        title: const Text('清空所有记录？'),
        content: Text('${state.tickets.length} 张票据将被删除，这个操作不能撤销。',
            style: label(13, context.c.muted).copyWith(height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.c.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok == true) {
      HapticFeedback.mediumImpact();
      await state.clearTickets();
    }
  }
}

class _SyncCard extends StatelessWidget {
  final AppState state;

  const _SyncCard({required this.state});

  @override
  Widget build(BuildContext context) {
    final time = state.lastSync;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.c.line),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [context.c.surfaceHigh, context.c.surface],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: context.c.red.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.campaign_outlined, color: context.c.red, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('开奖数据', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(
                  time == null
                      ? '还没有同步过'
                      : '最近同步 ${time.month}月${time.day}日 ${two(time.hour)}:${two(time.minute)}',
                  style: label(11, context.c.faint),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: state.syncing ? null : () => state.sync(force: true),
            child: Text(state.syncing ? '同步中' : '同步'),
          ),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool danger;

  const _Action({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: _icon(context, icon, danger: danger),
      title: Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: danger ? context.c.red : context.c.ink)),
      subtitle: Text(subtitle, style: label(11, context.c.faint).copyWith(height: 1.4)),
      trailing: Icon(Icons.chevron_right_rounded, size: 18, color: context.c.faint),
      onTap: onTap,
    );
  }
}

class _Info extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _Info({required this.icon, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: _icon(context, icon),
      title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: label(11, context.c.faint).copyWith(height: 1.4)),
    );
  }
}

Widget _icon(BuildContext context, IconData icon, {bool danger = false}) {
  return Container(
    width: 32,
    height: 32,
    decoration: BoxDecoration(
      color: (danger ? context.c.red : context.c.ink).withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Icon(icon, size: 17, color: danger ? context.c.red : context.c.muted),
  );
}

class _ThemePicker extends StatelessWidget {
  final AppState state;

  const _ThemePicker({required this.state});

  static const _options = [
    (value: 'system', title: '跟随系统', icon: Icons.brightness_auto_rounded),
    (value: 'light', title: '浅色', icon: Icons.light_mode_rounded),
    (value: 'dark', title: '深色', icon: Icons.dark_mode_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.palette_outlined, size: 18, color: c.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('主题', style: label(13.5, c.ink).copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text('默认跟随手机的深色设置', style: label(11, c.faint)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final o in _options) ...[
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => state.setThemeMode(o.value),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: state.themeMode == o.value ? c.red.withValues(alpha: 0.12) : c.surfaceHigh,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: state.themeMode == o.value ? c.red.withValues(alpha: 0.55) : Colors.transparent,
                        ),
                      ),
                      child: Column(
                        children: [
                          Icon(o.icon, size: 17, color: state.themeMode == o.value ? c.redSoft : c.muted),
                          const SizedBox(height: 5),
                          Text(
                            o.title,
                            style: label(11, state.themeMode == o.value ? c.ink : c.muted)
                                .copyWith(fontWeight: state.themeMode == o.value ? FontWeight.w700 : FontWeight.w500),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (o != _options.last) const SizedBox(width: 8),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
