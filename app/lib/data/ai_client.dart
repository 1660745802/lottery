import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'ai_settings.dart';

class AiException implements Exception {
  final String message;

  /// 网络抖动、超时、限流、服务端 5xx 这类过一会儿重试可能成功的错误。
  final bool transient;
  const AiException(this.message, {this.transient = false});
  @override
  String toString() => message;
}

/// 极简 OpenAI 兼容客户端：只做 /chat/completions，支持图片输入。
class AiClient {
  final AiConfig config;
  final http.Client _http;

  AiClient(this.config, {http.Client? client}) : _http = client ?? http.Client();

  String get _endpoint {
    var base = config.effectiveBaseUrl.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    if (base.endsWith('/chat/completions')) return base;
    return '$base/chat/completions';
  }

  /// 返回模型的纯文本回复。
  Future<String> complete({
    required String system,
    required String user,
    List<Uint8List> images = const [],
    int maxTokens = 1400,
    double temperature = 0.4,
    Duration timeout = const Duration(seconds: 90),
    bool acceptReasoning = false,
  }) async {
    if (!config.hasKey) {
      throw const AiException('还没有配置 AI 接口，请到 设置 → AI 接口 填写 API Key');
    }
    if (!config.canSee) {
      throw const AiException('当前服务商没有可用的视觉模型，请换一个（推荐智谱 glm-4v-flash）');
    }
    final model = config.effectiveVisionModel;

    final content = <Map<String, dynamic>>[
      {'type': 'text', 'text': user},
      for (final img in images)
        {
          'type': 'image_url',
          'image_url': {'url': 'data:image/jpeg;base64,${base64Encode(img)}'},
        },
    ];

    final body = jsonEncode({
      'model': model,
      'messages': [
        {'role': 'system', 'content': system},
        {'role': 'user', 'content': images.isEmpty ? user : content},
      ],
      'temperature': temperature,
      'max_tokens': maxTokens,
      'stream': false,
    });

    http.Response res;
    try {
      res = await _http
          .post(
            Uri.parse(_endpoint),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${config.apiKey.trim()}',
            },
            body: body,
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const AiException('请求超时了，检查网络或换个模型再试', transient: true);
    } catch (err) {
      throw AiException('连不上接口：$err', transient: true);
    }

    if (res.statusCode != 200) {
      final transient = res.statusCode == 408 || res.statusCode == 429 || res.statusCode >= 500;
      throw AiException(_errorText(res), transient: transient);
    }

    final decoded = jsonDecode(utf8.decode(res.bodyBytes));
    if (decoded is! Map) throw const AiException('接口返回格式不认识');
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) {
      final err = decoded['error'];
      throw AiException(err is Map ? '${err['message']}' : '接口没有返回内容');
    }
    final first = choices.first;
    if (first is! Map) throw const AiException('接口返回格式不认识');
    final choice = first;
    final message = choice['message'];
    final text = _contentText(message is Map ? message['content'] : null);
    final finish = '${choice['finish_reason']}';
    // 输出被 max_tokens 截断时，正文可能是半截 JSON，不能当成功回复用。
    if (finish == 'length') {
      if (text.isEmpty && acceptReasoning && message is Map) {
        final reasoning = _contentText(message['reasoning_content']);
        if (reasoning.isNotEmpty) return reasoning;
      }
      throw AiException(
        '模型回复被 max_tokens=$maxTokens 截断了（finish_reason=length），回答不完整。'
        '换个非思考型模型，或把思考关掉再试',
        transient: true,
      );
    }
    if (text.isNotEmpty) return text;

    // 思考型模型（glm-4.5v / qvq / qwen3-vl-thinking 等）会先写 reasoning_content，
    // token 不够时正文就是空的。连通性测试认这个，正式识别不认（要的是 JSON）。
    if (acceptReasoning && message is Map) {
      final reasoning = _contentText(message['reasoning_content']);
      if (reasoning.isNotEmpty) return reasoning;
    }
    throw const AiException('模型返回了空内容，换个模型试试', transient: true);
  }

  /// content 可能是字符串，也可能是 [{'type':'text','text':...}] 这样的分段数组。
  static String _contentText(dynamic content) {
    if (content is String) return content.trim();
    if (content is List) {
      final buffer = StringBuffer();
      for (final part in content) {
        if (part is String) {
          buffer.write(part);
        } else if (part is Map) {
          final t = part['text'] ?? part['content'];
          if (t is String) buffer.write(t);
        }
      }
      return buffer.toString().trim();
    }
    return '';
  }

  String _errorText(http.Response res) {
    var detail = '';
    try {
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      if (j is Map) {
        final e = j['error'];
        detail = e is Map ? '${e['message']}' : '${j['message'] ?? ''}';
      }
    } catch (_) {
      detail = utf8.decode(res.bodyBytes, allowMalformed: true);
    }
    if (detail.length > 200) detail = '${detail.substring(0, 200)}…';
    switch (res.statusCode) {
      case 401:
      case 403:
        return 'API Key 无效或没有权限（401/403）${detail.isEmpty ? '' : '：$detail'}';
      case 402:
        return '账户余额不足（402）${detail.isEmpty ? '' : '：$detail'}';
      case 404:
        return '接口地址或模型名不对（404）${detail.isEmpty ? '' : '：$detail'}';
      case 429:
        return '被限流或额度用完（429），稍后再试${detail.isEmpty ? '' : '：$detail'}';
      default:
        return '接口报错 ${res.statusCode}${detail.isEmpty ? '' : '：$detail'}';
    }
  }

  /// 从模型回复里抠出 JSON（兼容 ```json 围栏、没闭合的围栏、前后废话、
  /// 字符串里的裸换行和尾逗号）。
  static Object? extractJson(String text) {
    final s = text.trim();
    if (s.isEmpty) return null;
    final candidates = <String>[];
    final fence = RegExp(r'```[a-zA-Z]*\s*([\s\S]*?)(?:```|$)');
    for (final m in fence.allMatches(s)) {
      final body = m.group(1)!.trim();
      if (body.isNotEmpty) candidates.add(body);
    }
    candidates.add(s);
    for (final cand in candidates) {
      final direct = _tryDecodeJson(cand);
      if (direct != null) return direct;
      for (final pair in const [('{', '}'), ('[', ']')]) {
        var start = cand.indexOf(pair.$1);
        while (start >= 0) {
          final slice = _balancedJson(cand, start, pair.$1, pair.$2);
          if (slice != null) {
            final decoded = _tryDecodeJson(slice);
            if (decoded != null) return decoded;
          }
          start = cand.indexOf(pair.$1, start + 1);
        }
      }
    }
    return null;
  }

  static Object? _tryDecodeJson(String s) {
    try {
      return jsonDecode(s);
    } catch (_) {}
    final loose = _looseJson(s);
    if (loose != s) {
      try {
        return jsonDecode(loose);
      } catch (_) {}
    }
    return null;
  }

  /// 模型偶尔会在字符串里直接换行、留尾逗号，这里做最小修补再试。
  static String _looseJson(String s) {
    final out = StringBuffer();
    var inString = false;
    var escaped = false;
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      if (inString) {
        if (escaped) {
          escaped = false;
          out.write(ch);
          continue;
        }
        if (ch == '\\') {
          escaped = true;
          out.write(ch);
          continue;
        }
        if (ch == '"') {
          inString = false;
          out.write(ch);
          continue;
        }
        final code = ch.codeUnitAt(0);
        if (code < 0x20) {
          if (ch == '\n') {
            out.write(r'\n');
          } else if (ch == '\r') {
            out.write(r'\r');
          } else if (ch == '\t') {
            out.write(r'\t');
          } else {
            out.write(' ');
          }
          continue;
        }
        out.write(ch);
      } else {
        if (ch == '"') {
          inString = true;
          out.write(ch);
          continue;
        }
        if (ch == ',') {
          var j = i + 1;
          while (j < s.length && ' \n\r\t'.contains(s[j])) {
            j++;
          }
          if (j < s.length && (s[j] == '}' || s[j] == ']')) continue;
        }
        out.write(ch);
      }
    }
    return out.toString();
  }

  /// 从 start 起找括号配对的完整片段，跳过字符串里的括号。
  static String? _balancedJson(String s, int start, String open, String close) {
    var depth = 0;
    var inString = false;
    var escaped = false;
    for (var i = start; i < s.length; i++) {
      final ch = s[i];
      if (inString) {
        if (escaped) {
          escaped = false;
          continue;
        }
        if (ch == '\\') {
          escaped = true;
          continue;
        }
        if (ch == '"') inString = false;
        continue;
      }
      if (ch == '"') {
        inString = true;
        continue;
      }
      if (ch == open) depth++;
      if (ch == close) {
        depth--;
        if (depth == 0) return s.substring(start, i + 1);
      }
    }
    return null;
  }

  /// 连通性测试：给足 token，思考型模型的思考内容也算连通。
  Future<String> ping() => complete(
        system: '你是一个连通性测试助手。',
        user: '只回复两个字：可用',
        maxTokens: 2048,
        temperature: 0,
        timeout: const Duration(seconds: 60),
        acceptReasoning: true,
      );

  void close() => _http.close();
}
