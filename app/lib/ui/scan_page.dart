import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/ai_client.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../data/ticket_scan.dart';
import 'ai_settings_page.dart';
import 'components.dart';
import 'theme.dart';
import 'ticket_editor.dart';

/// 拍照识别记一笔：拍照/选图 → 视觉模型识别 → 人工核对 → 进编辑器保存。
class ScanPage extends StatefulWidget {
  final AppState state;
  const ScanPage({super.key, required this.state});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _hint = TextEditingController();

  Uint8List? _image;
  bool _busy = false;
  String _busyNote = '正在读票，通常 5-20 秒…';
  String? _error;
  ScanResult? _result;
  GameKind _gameHint = GameKind.ssq;

  @override
  void dispose() {
    _hint.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    setState(() => _error = null);
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _image = bytes;
        _result = null;
      });
      await _recognize();
    } catch (err) {
      if (!mounted) return;
      setState(() => _error = '打不开相机或相册：$err');
    }
  }

  Future<void> _recognize() async {
    final image = _image;
    if (image == null) return;
    final config = widget.state.ai;
    if (!config.canSee) {
      setState(() => _error = '还没有可用的视觉模型，先去配置 AI 接口');
      return;
    }
    setState(() {
      _busy = true;
      _busyNote = '正在读票，通常 5-20 秒…';
      _error = null;
      _result = null;
    });
    final client = AiClient(config);
    try {
      final fallback = widget.state.suggestedIssue(GameConfig.of(_gameHint.name));
      ScanResult? result;
      // 网络抖动 / 超时 / 限流 / 5xx 时自动重试一次，免得用户手动点重试。
      for (var attempt = 0; attempt < 2 && result == null; attempt++) {
        try {
          result = await scanTicketPhoto(
            client: client,
            image: image,
            fallbackIssue: fallback,
            hint: _hint.text,
          );
        } on AiException catch (err) {
          if (!err.transient || attempt == 1) rethrow;
          if (!mounted) return;
          setState(() => _busyNote = '第一次没成功，正在自动重试…');
          await Future<void>.delayed(const Duration(milliseconds: 800));
          if (!mounted) return;
        }
      }
      if (!mounted || result == null) return;
      setState(() => _result = result!);
    } on AiException catch (err) {
      if (!mounted) return;
      setState(() => _error = err.message);
    } catch (err) {
      if (!mounted) return;
      setState(() => _error = '识别失败：$err');
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    final result = _result;
    if (result == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => TicketEditorPage(state: widget.state, draft: result.draft),
      ),
    );
    if (saved == true && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final canSee = widget.state.ai.canSee;
    return Scaffold(
      backgroundColor: context.c.bg,
      appBar: AppBar(
        backgroundColor: context.c.bg,
        title: const Text('拍照记一笔', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 30),
          children: [
            if (!canSee) _needKeyCard(),
            if (canSee) ...[
              _photoArea(),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: _pickButton(Icons.photo_camera_rounded, '拍照', () => _pick(ImageSource.camera))),
                  const SizedBox(width: 10),
                  Expanded(child: _pickButton(Icons.photo_library_outlined, '相册', () => _pick(ImageSource.gallery))),
                ],
              ),
              const SizedBox(height: 18),
              Text('票面提示（可选）', style: label(12.5, context.c.muted)),
              const SizedBox(height: 8),
              TextField(
                controller: _hint,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: '比如：这是大乐透追加票，第 3 注有点糊',
                  hintStyle: label(12.5, context.c.faint),
                  filled: true,
                  fillColor: context.c.surface,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: context.c.lineSoft)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: context.c.lineSoft)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: context.c.red)),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text('期号读不清时按', style: label(11.5, context.c.faint)),
                  const SizedBox(width: 8),
                  ModeChip(label: '双色球', active: _gameHint == GameKind.ssq, onTap: () => setState(() => _gameHint = GameKind.ssq)),
                  const SizedBox(width: 8),
                  ModeChip(label: '大乐透', active: _gameHint == GameKind.dlt, onTap: () => setState(() => _gameHint = GameKind.dlt)),
                ],
              ),
            ],
            if (_busy) ...[
              const SizedBox(height: 22),
              Row(
                children: [
                  SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: context.c.red)),
                  const SizedBox(width: 12),
                  Text(_busyNote, style: label(12.5, context.c.muted)),
                ],
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 18),
              _banner(_error!, context.c.red, Icons.error_outline_rounded),
              if (_image != null && canSee) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _recognize,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: context.c.ink,
                    side: BorderSide(color: context.c.line),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text('重试识别', style: label(13, context.c.ink)),
                ),
              ],
            ],
            if (_result != null) ...[
              const SizedBox(height: 20),
              _resultCard(_result!),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _confirm,
                style: FilledButton.styleFrom(
                  backgroundColor: context.c.red,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: const Icon(Icons.check_rounded, size: 20),
                label: Text('核对并存入票夹', style: label(14, Colors.white).copyWith(fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 10),
              Text('识别结果一定要逐个号码核对，存进去之前还能改。', style: label(11, context.c.faint).copyWith(height: 1.6)),
            ],
            if (canSee && _image == null) ...[
              const SizedBox(height: 24),
              _tips(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _needKeyCard() => Container(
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
                Icon(Icons.auto_awesome_rounded, size: 18, color: context.c.gold),
                const SizedBox(width: 8),
                Text('需要一个视觉模型', style: label(13.5, context.c.ink).copyWith(fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '拍照识别用你自己的 API Key 调用视觉模型（推荐智谱 glm-4v-flash，免费）。'
              '照片只发给你选的服务商。不配也能手动记账。',
              style: label(12, context.c.muted).copyWith(height: 1.6),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => AiSettingsPage(state: widget.state)),
                );
                if (mounted) setState(() {});
              },
              style: FilledButton.styleFrom(
                backgroundColor: context.c.red,
                padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 20),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text('去配置 AI 接口', style: label(13, Colors.white).copyWith(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );

  Widget _photoArea() => Container(
        height: 260,
        width: double.infinity,
        decoration: BoxDecoration(
          color: context.c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.c.lineSoft),
        ),
        clipBehavior: Clip.antiAlias,
        child: _image == null
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.receipt_long_rounded, size: 40, color: context.c.faint),
                  const SizedBox(height: 12),
                  Text('把彩票拍进来', style: label(13, context.c.muted)),
                  const SizedBox(height: 6),
                  Text('票面平整、光线均匀、号码清晰', style: label(11.5, context.c.faint)),
                ],
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(_image!, fit: BoxFit.contain, gaplessPlayback: true),
                  if (_busy)
                    Container(color: context.c.bg.withValues(alpha: 0.55), child: Center(child: CircularProgressIndicator(color: context.c.red))),
                ],
              ),
      );

  Widget _pickButton(IconData icon, String text, VoidCallback onTap) => OutlinedButton.icon(
        onPressed: _busy ? null : onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: context.c.ink,
          side: BorderSide(color: context.c.line),
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        icon: Icon(icon, size: 18),
        label: Text(text, style: label(13, context.c.ink).copyWith(fontWeight: FontWeight.w700)),
      );

  Widget _resultCard(ScanResult result) {
    final t = result.draft;
    final game = t.config;
    final color = gameColor(context, game);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GameTag(game),
              const SizedBox(width: 8),
              Text('第 ${t.issue} 期', style: label(13, context.c.ink).copyWith(fontWeight: FontWeight.w700)),
              const Spacer(),
              if (result.confidence > 0)
                Text('置信 ${(result.confidence * 100).round()}%', style: label(11, result.confidence >= 0.8 ? context.c.mint : context.c.gold)),
            ],
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < t.rows.length; i++) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(width: 22, child: Text('${i + 1}', style: label(12, context.c.faint))),
                Expanded(child: BallsRow(game: game, front: t.rows[i].front, back: t.rows[i].back, size: 26)),
              ],
            ),
            if (i != t.rows.length - 1) const SizedBox(height: 8),
          ],
          const SizedBox(height: 14),
          const DashedDivider(),
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              Text('${t.betCount} 注 · ${t.multiplier} 倍', style: label(12, context.c.muted)),
              Text('¥${formatMoney(t.cost)}', style: label(12, context.c.gold).copyWith(fontWeight: FontWeight.w700)),
              if (t.append) Text('追加', style: label(12, context.c.blueSoft)),
              if (t.buyDate != null) Text(t.buyDate!, style: label(12, context.c.faint)),
              if (t.note.isNotEmpty) Text(t.note, style: label(12, context.c.faint)),
            ],
          ),
          if (result.warnings.isNotEmpty) ...[
            const SizedBox(height: 14),
            for (final w in result.warnings)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(Icons.warning_amber_rounded, size: 14, color: context.c.gold),
                    ),
                    const SizedBox(width: 6),
                    Expanded(child: Text(w, style: label(11.5, context.c.gold).copyWith(height: 1.5))),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _banner(String text, Color color, IconData icon) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: label(12, color).copyWith(height: 1.5))),
          ],
        ),
      );

  Widget _tips() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('拍得准一点', style: label(12.5, context.c.muted).copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          for (final tip in const [
            '票放平，四个角都进画面，别用手挡住号码',
            '避免反光和阴影，热敏纸的字浅，亮一点更准',
            '多注票一次拍全，识别后会逐注列出',
            '复式票直接拍，号码会原样保留不拆注',
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: 5),
                    child: Icon(Icons.circle, size: 4, color: context.c.faint),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(tip, style: label(11.5, context.c.faint).copyWith(height: 1.5))),
                ],
              ),
            ),
        ],
      );
}
