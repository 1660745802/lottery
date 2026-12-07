import 'dart:convert';

/// 一个 OpenAI 兼容的服务商预设。
class AiProvider {
  final String id;
  final String name;
  final String baseUrl;
  final String visionModel;
  final String keyHint;
  final String keyUrl;
  final String note;

  const AiProvider({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.visionModel,
    required this.keyHint,
    required this.keyUrl,
    this.note = '',
  });

  static const List<AiProvider> presets = [
    AiProvider(
      id: 'zhipu',
      name: '智谱 GLM',
      baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
      visionModel: 'glm-4v-flash',
      keyHint: '形如 xxxxxxxx.xxxxxxxx',
      keyUrl: 'https://open.bigmodel.cn/usercenter/apikeys',
      note: 'glm-4v-flash 拍照识别免费，推荐先用这个',
    ),
    AiProvider(
      id: 'qwen',
      name: '通义千问',
      baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
      visionModel: 'qwen-vl-max',
      keyHint: '形如 sk-xxxxxxxx',
      keyUrl: 'https://bailian.console.aliyun.com/?apiKey=1',
      note: '国内直连快，视觉识别准',
    ),
    AiProvider(
      id: 'moonshot',
      name: 'Kimi',
      baseUrl: 'https://api.moonshot.cn/v1',
      visionModel: 'moonshot-v1-8k-vision-preview',
      keyHint: '形如 sk-xxxxxxxx',
      keyUrl: 'https://platform.moonshot.cn/console/api-keys',
    ),
    AiProvider(
      id: 'deepseek',
      name: 'DeepSeek',
      baseUrl: 'https://api.deepseek.com/v1',
      visionModel: '',
      keyHint: '形如 sk-xxxxxxxx',
      keyUrl: 'https://platform.deepseek.com/api_keys',
      note: '没有视觉模型，不能用于拍照识别',
    ),
    AiProvider(
      id: 'openai',
      name: 'OpenAI',
      baseUrl: 'https://api.openai.com/v1',
      visionModel: 'gpt-4o-mini',
      keyHint: '形如 sk-xxxxxxxx',
      keyUrl: 'https://platform.openai.com/api-keys',
      note: '需要能访问境外网络',
    ),
    AiProvider(
      id: 'custom',
      name: '自定义 / 本地',
      baseUrl: '',
      visionModel: '',
      keyHint: '本地服务可随便填，比如 ollama',
      keyUrl: '',
      note: '任何 OpenAI 兼容接口，例如 Ollama：http://192.168.1.10:11434/v1',
    ),
  ];

  static AiProvider byId(String id) =>
      presets.firstWhere((p) => p.id == id, orElse: () => presets.first);
}

class AiConfig {
  final String providerId;
  final String baseUrl;
  final String apiKey;
  final String visionModel;

  const AiConfig({
    this.providerId = 'zhipu',
    this.baseUrl = '',
    this.apiKey = '',
    this.visionModel = '',
  });

  AiProvider get provider => AiProvider.byId(providerId);

  String get effectiveBaseUrl => baseUrl.trim().isNotEmpty ? baseUrl.trim() : provider.baseUrl;
  String get effectiveVisionModel =>
      visionModel.trim().isNotEmpty ? visionModel.trim() : provider.visionModel;

  bool get hasKey => apiKey.trim().isNotEmpty;
  bool get canSee => hasKey && effectiveBaseUrl.isNotEmpty && effectiveVisionModel.isNotEmpty;

  AiConfig copyWith({
    String? providerId,
    String? baseUrl,
    String? apiKey,
    String? visionModel,
  }) =>
      AiConfig(
        providerId: providerId ?? this.providerId,
        baseUrl: baseUrl ?? this.baseUrl,
        apiKey: apiKey ?? this.apiKey,
        visionModel: visionModel ?? this.visionModel,
      );

  Map<String, dynamic> toJson() => {
        'providerId': providerId,
        'baseUrl': baseUrl,
        'apiKey': apiKey,
        'visionModel': visionModel,
      };

  static AiConfig fromJson(Map<String, dynamic> j) => AiConfig(
        providerId: (j['providerId'] as String?) ?? 'zhipu',
        baseUrl: (j['baseUrl'] as String?) ?? '',
        apiKey: (j['apiKey'] as String?) ?? '',
        visionModel: (j['visionModel'] as String?) ?? '',
      );

  static AiConfig parse(String raw) {
    try {
      final j = jsonDecode(raw);
      if (j is Map<String, dynamic>) return fromJson(j);
    } catch (_) {}
    return const AiConfig();
  }
}
