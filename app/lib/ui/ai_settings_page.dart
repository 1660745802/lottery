import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ai_client.dart';
import '../data/ai_settings.dart';
import '../data/store.dart';
import 'components.dart';
import 'theme.dart';

class AiSettingsPage extends StatefulWidget {
  final AppState state;
  const AiSettingsPage({super.key, required this.state});

  @override
  State<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends State<AiSettingsPage> {
  late String _providerId;
  late final TextEditingController _baseUrl;
  late final TextEditingController _apiKey;
  late final TextEditingController _visionModel;
  bool _obscure = true;
  bool _testing = false;
  String? _testResult;
  bool _testOk = false;

  @override
  void initState() {
    super.initState();
    final c = widget.state.ai;
    _providerId = c.providerId;
    _baseUrl = TextEditingController(text: c.baseUrl);
    _apiKey = TextEditingController(text: c.apiKey);
    _visionModel = TextEditingController(text: c.visionModel);
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _apiKey.dispose();
    _visionModel.dispose();
    super.dispose();
  }

  AiProvider get _provider => AiProvider.byId(_providerId);

  AiConfig get _current => AiConfig(
        providerId: _providerId,
        baseUrl: _baseUrl.text.trim(),
        apiKey: _apiKey.text.trim(),
        visionModel: _visionModel.text.trim(),
      );

  void _pickProvider(String id) {
    setState(() {
      _providerId = id;
      _baseUrl.clear();
      _visionModel.clear();
      _testResult = null;
    });
  }

  Future<void> _save({bool pop = false}) async {
    await widget.state.saveAi(_current);
    if (!mounted) return;
    if (pop) {
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已保存'), duration: Duration(seconds: 1)),
      );
    }
  }

  Future<void> _test() async {
    await widget.state.saveAi(_current);
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final client = AiClient(_current);
    try {
      final reply = await client.ping();
      if (!mounted) return;
      setState(() {
        _testOk = true;
        _testResult = '接口可用，模型回复：${reply.length > 30 ? '${reply.substring(0, 30)}…' : reply}';
      });
    } on AiException catch (err) {
      if (!mounted) return;
      setState(() {
        _testOk = false;
        _testResult = err.message;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _testOk = false;
        _testResult = '测试失败：$err';
      });
    } finally {
      client.close();
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _provider;
    final cfg = _current;
    return Scaffold(
      backgroundColor: context.c.bg,
      appBar: AppBar(
        backgroundColor: context.c.bg,
        title: const Text('AI 接口', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        actions: [
          TextButton(
            onPressed: () => _save(pop: true),
            child: Text('保存', style: TextStyle(color: context.c.red, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 30),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: context.c.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: context.c.lineSoft),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('拍照识别走你自己的接口，Key 只存本机', style: label(12.5, context.c.ink).copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text(
                    'Key 只存在这台手机上，请求直接发到你选的服务商，不经过任何第三方。'
                    '导出的备份文件里不包含 Key。',
                    style: label(11.5, context.c.muted).copyWith(height: 1.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            _head('服务商'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in AiProvider.presets)
                  ModeChip(
                    label: item.name,
                    active: item.id == _providerId,
                    onTap: () => _pickProvider(item.id),
                  ),
              ],
            ),
            if (p.note.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(p.note, style: label(11.5, context.c.gold).copyWith(height: 1.5)),
            ],
            const SizedBox(height: 20),
            _head('API Key'),
            TextField(
              controller: _apiKey,
              obscureText: _obscure,
              autocorrect: false,
              style: const TextStyle(fontSize: 14, fontFamily: 'monospace'),
              decoration: _dec(
                hint: p.keyHint,
                suffix: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18, color: context.c.muted),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                    IconButton(
                      icon: Icon(Icons.content_paste_rounded, size: 18, color: context.c.muted),
                      onPressed: () async {
                        final data = await Clipboard.getData('text/plain');
                        if (data?.text != null) _apiKey.text = data!.text!.trim();
                      },
                    ),
                  ],
                ),
              ),
            ),
            if (p.keyUrl.isNotEmpty) ...[
              const SizedBox(height: 8),
              Pressable(
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: p.keyUrl));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('申请地址已复制：${p.keyUrl}'), duration: const Duration(seconds: 2)),
                  );
                },
                child: Row(
                  children: [
                    Icon(Icons.link_rounded, size: 14, color: context.c.blue),
                    const SizedBox(width: 6),
                    Expanded(child: Text('复制申请 Key 的网址（浏览器打开）', style: label(11.5, context.c.blue))),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            _head('接口地址'),
            TextField(
              controller: _baseUrl,
              autocorrect: false,
              style: const TextStyle(fontSize: 13),
              decoration: _dec(hint: p.baseUrl.isEmpty ? 'https://你的服务/v1' : p.baseUrl),
            ),
            const SizedBox(height: 8),
            Text('留空就用预设：${p.baseUrl.isEmpty ? '需要自己填' : p.baseUrl}', style: label(11, context.c.faint).copyWith(height: 1.5)),
            const SizedBox(height: 20),
            _head('视觉模型'),
            TextField(
              controller: _visionModel,
              autocorrect: false,
              style: const TextStyle(fontSize: 13),
              decoration: _dec(hint: p.visionModel.isEmpty ? '该服务商没有视觉模型' : p.visionModel, prefix: '拍照'),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _testing ? null : _test,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.c.ink,
                      side: BorderSide(color: context.c.line),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: _testing
                        ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: context.c.muted))
                        : const Icon(Icons.wifi_tethering_rounded, size: 18),
                    label: Text(_testing ? '测试中…' : '测试连接', style: label(13, context.c.ink).copyWith(fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _save(pop: true),
                    style: FilledButton.styleFrom(
                      backgroundColor: context.c.red,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text('保存', style: label(13, Colors.white).copyWith(fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
            if (_testResult != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (_testOk ? context.c.mint : context.c.red).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: (_testOk ? context.c.mint : context.c.red).withValues(alpha: 0.35)),
                ),
                child: Text(_testResult!, style: label(12, _testOk ? context.c.mint : context.c.red).copyWith(height: 1.5)),
              ),
            ],
            const SizedBox(height: 22),
            _head('当前状态'),
            _statusRow('拍照识别', cfg.canSee, cfg.canSee ? cfg.effectiveVisionModel : '需要带视觉的模型'),
            const SizedBox(height: 18),
            Text(
              '提示：拍照识别会把彩票照片发给你选的服务商；不填 Key 也能手动记账、自动对奖和回测。',
              style: label(11, context.c.faint).copyWith(height: 1.6),
            ),
          ],
        ),
      ),
    );
  }

  Widget _head(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
      );

  Widget _statusRow(String name, bool ok, String detail) => Row(
        children: [
          Icon(ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked, size: 16, color: ok ? context.c.mint : context.c.faint),
          const SizedBox(width: 8),
          Text(name, style: label(12.5, context.c.ink)),
          const Spacer(),
          Flexible(child: Text(detail, style: label(11.5, context.c.muted), overflow: TextOverflow.ellipsis)),
        ],
      );

  InputDecoration _dec({required String hint, Widget? suffix, String? prefix}) => InputDecoration(
        hintText: hint,
        hintStyle: label(12.5, context.c.faint),
        prefixIcon: prefix == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(left: 14, right: 8),
                child: Text(prefix, style: label(11.5, context.c.muted)),
              ),
        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        suffixIcon: suffix,
        filled: true,
        fillColor: context.c.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: context.c.lineSoft)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: context.c.lineSoft)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: context.c.red)),
      );
}
