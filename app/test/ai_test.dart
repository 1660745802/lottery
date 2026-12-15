import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:piaojia/data/ai_client.dart';
import 'package:piaojia/data/ai_settings.dart';
import 'package:piaojia/data/models.dart';
import 'package:piaojia/data/ticket_scan.dart';

AiConfig get cfg => const AiConfig(
      providerId: 'zhipu',
      apiKey: 'test-key',
    );

AiClient clientReturning(String body, {int status = 200, void Function(http.Request)? inspect}) {
  return AiClient(
    cfg,
    client: MockClient((req) async {
      inspect?.call(req);
      return http.Response(body, status, headers: {'content-type': 'application/json'});
    }),
  );
}

String chatReply(String content) => jsonEncode({
      'choices': [
        {'message': {'role': 'assistant', 'content': content}}
      ]
    });

Draw draw(String issue, List<int> front, List<int> back) => Draw(
      game: 'ssq',
      issue: issue,
      date: '2026-12-01',
      front: front,
      back: back,
    );

void main() {
  group('AiConfig', () {
    test('预设补齐地址与视觉模型', () {
      const c = AiConfig(providerId: 'zhipu', apiKey: 'k');
      expect(c.effectiveBaseUrl, contains('bigmodel.cn'));
      expect(c.effectiveVisionModel, 'glm-4v-flash');
      expect(c.canSee, isTrue);
    });

    test('DeepSeek 没有视觉能力', () {
      const c = AiConfig(providerId: 'deepseek', apiKey: 'k');
      expect(c.canSee, isFalse);
    });

    test('没 Key 就不可用', () {
      const c = AiConfig();
      expect(c.hasKey, isFalse);
      expect(c.canSee, isFalse);
    });

    test('自定义覆盖预设', () {
      const c = AiConfig(
          providerId: 'zhipu', apiKey: 'k', baseUrl: 'http://192.168.1.5:11434/v1', visionModel: 'qwen2-vl');
      expect(c.effectiveBaseUrl, 'http://192.168.1.5:11434/v1');
      expect(c.effectiveVisionModel, 'qwen2-vl');
    });

    test('JSON 往返', () {
      const c = AiConfig(providerId: 'qwen', apiKey: 'sk-1', visionModel: 'qwen-vl-max');
      expect(AiConfig.parse(jsonEncode(c.toJson())).apiKey, 'sk-1');
      expect(AiConfig.parse('坏数据').canSee, isFalse);
    });
  });

  group('AiClient', () {
    test('extractJson 处理围栏和废话', () {
      expect(AiClient.extractJson('```json\n{"a":1}\n```'), {'a': 1});
      expect(AiClient.extractJson('好的，结果如下：{"a":2} 希望有用'), {'a': 2});
      expect(AiClient.extractJson('[1,2]'), [1, 2]);
      expect(AiClient.extractJson('完全不是 json'), isNull);
    });

    test('extractJson 容忍没闭合围栏、字符串裸换行、尾逗号和多余花括号', () {
      expect(AiClient.extractJson('```json\n{"a":1}'), {'a': 1});
      expect(AiClient.extractJson('{"note":"第一行\n第二行",}'), {'note': '第一行\n第二行'});
      expect(AiClient.extractJson('说明 {"a":{"b":2}} 多余 }'), {'a': {'b': 2}});
      expect(AiClient.extractJson('{"s":"里面有个 } 符号"} 尾巴'), {'s': '里面有个 } 符号'});
    });

    test('请求带上模型、鉴权与图片', () async {
      http.Request? seen;
      final client = clientReturning(chatReply('可用'), inspect: (r) => seen = r);
      final out = await client.complete(
        system: 's',
        user: 'u',
        images: [Uint8List.fromList([1, 2, 3])],
      );
      expect(out, '可用');
      expect(seen!.url.toString(), endsWith('/chat/completions'));
      expect(seen!.headers['Authorization'], 'Bearer test-key');
      final body = jsonDecode(seen!.body) as Map;
      expect(body['model'], 'glm-4v-flash');
      final content = (body['messages'] as List)[1]['content'] as List;
      expect(content.last['type'], 'image_url');
      expect(content.last['image_url']['url'], startsWith('data:image/jpeg;base64,'));
    });

    test('401 给出可读提示', () async {
      final client = clientReturning('{"error":{"message":"invalid api key"}}', status: 401);
      expect(
        () => client.complete(system: 's', user: 'u'),
        throwsA(isA<AiException>().having((e) => e.message, 'message', contains('API Key 无效'))),
      );
    });

    test('content 是分段数组也能读', () async {
      final client = clientReturning(jsonEncode({
        'choices': [
          {
            'message': {
              'content': [
                {'type': 'text', 'text': '可'},
                {'type': 'text', 'text': '用'},
              ]
            }
          }
        ]
      }));
      expect(await client.ping(), '可用');
    });

    test('思考型模型只返回 reasoning_content 时，连通性测试算通过', () async {
      final client = clientReturning(jsonEncode({
        'choices': [
          {
            'finish_reason': 'length',
            'message': {'content': '', 'reasoning_content': '用户要我回复可用……'}
          }
        ]
      }));
      expect(await client.ping(), contains('可用'));
    });

    test('正文被 max_tokens 截断时给出可操作提示', () async {
      final client = clientReturning(jsonEncode({
        'choices': [
          {
            'finish_reason': 'length',
            'message': {'content': ''}
          }
        ]
      }));
      expect(
        () => client.complete(system: 's', user: 'u'),
        throwsA(isA<AiException>().having((e) => e.message, 'message', contains('截断'))),
      );
    });

    test('正文被截断只剩半截 JSON 时不会当成功回复', () async {
      final client = clientReturning(jsonEncode({
        'choices': [
          {
            'finish_reason': 'length',
            'message': {'content': '{"game":"ssq","issue":"20261'}
          }
        ]
      }));
      expect(
        () => client.complete(system: 's', user: 'u'),
        throwsA(isA<AiException>()
            .having((e) => e.message, 'message', contains('截断'))
            .having((e) => e.transient, 'transient', isTrue)),
      );
    });

    test('真的空回复仍然报错', () async {
      final client = clientReturning(jsonEncode({
        'choices': [
          {
            'finish_reason': 'stop',
            'message': {'content': '   '}
          }
        ]
      }));
      expect(
        () => client.ping(),
        throwsA(isA<AiException>().having((e) => e.message, 'message', contains('空内容'))),
      );
    });

    test('没配 Key 直接拒绝', () async {
      final client = AiClient(const AiConfig());
      expect(() => client.complete(system: 's', user: 'u'), throwsA(isA<AiException>()));
    });
  });

  group('拍照识别解析', () {
    Future<ScanResult> scan(Map<String, dynamic> payload, {String fallback = '2026140'}) {
      final client = clientReturning(chatReply(jsonEncode(payload)));
      return scanTicketPhoto(
        client: client,
        image: Uint8List.fromList([0]),
        fallbackIssue: fallback,
      );
    }

    test('倍数写成 "1.5" 不会被读成 15', () async {
      final r = await scan({
        'game': 'ssq',
        'issue': '2026139',
        'rows': [
          {'front': ['02', '08', '15', '16', '23', '32'], 'back': ['03']},
        ],
        'multiplier': '1.5',
      });
      expect(r.draft.multiplier, 2);
      expect(r.draft.rows.single.front, [2, 8, 15, 16, 23, 32]);
    });

    test('双色球多注 + 倍数', () async {
      final r = await scan({
        'game': 'ssq',
        'issue': '2026139',
        'rows': [
          {'front': [2, 8, 15, 16, 23, 32], 'back': [3]},
          {'front': [1, 5, 9, 12, 20, 30], 'back': [11]},
        ],
        'multiplier': 2,
        'confidence': 0.93,
        'buyDate': '2026-12-03',
      });
      expect(r.draft.game, 'ssq');
      expect(r.draft.issue, '2026139');
      expect(r.draft.rows.length, 2);
      expect(r.draft.multiplier, 2);
      expect(r.draft.betCount, 2);
      expect(r.draft.cost, 8);
      expect(r.confidence, 0.93);
      expect(r.warnings, isEmpty);
    });

    test('大乐透追加复式', () async {
      final r = await scan({
        'game': 'dlt',
        'issue': '26139',
        'rows': [
          {'front': [5, 6, 8, 17, 19, 22], 'back': [6, 8, 11]},
        ],
        'append': true,
      });
      expect(r.draft.append, isTrue);
      expect(r.draft.betCount, 18); // C(6,5) * C(3,2) = 6 * 3
      expect(r.draft.cost, 18 * 3);
    });

    test('号码去重排序、越界丢弃', () async {
      final r = await scan({
        'game': 'ssq',
        'issue': '2026139',
        'rows': [
          {'front': [32, 2, 2, 8, 15, 16, 23, 99], 'back': [3, 3]},
        ],
      });
      expect(r.draft.rows.first.front, [2, 8, 15, 16, 23, 32]);
      expect(r.draft.rows.first.back, [3]);
    });

    test('期号读不到用下一期并提示', () async {
      final r = await scan({
        'game': 'ssq',
        'issue': '',
        'rows': [
          {'front': [1, 2, 3, 4, 5, 6], 'back': [7]},
        ],
      });
      expect(r.draft.issue, '2026140');
      expect(r.warnings.join(), contains('期号'));
    });

    test('号码不全的行被剔除并提示', () async {
      final r = await scan({
        'game': 'ssq',
        'issue': '2026139',
        'rows': [
          {'front': [1, 2, 3], 'back': [7]},
          {'front': [1, 2, 3, 4, 5, 6], 'back': [7]},
        ],
      });
      expect(r.draft.rows.length, 1);
      expect(r.warnings.join(), contains('号码不全'));
    });

    test('双色球的追加被忽略', () async {
      final r = await scan({
        'game': 'ssq',
        'issue': '2026139',
        'append': true,
        'rows': [
          {'front': [1, 2, 3, 4, 5, 6], 'back': [7]},
        ],
      });
      expect(r.draft.append, isFalse);
      expect(r.warnings.join(), contains('追加'));
    });

    test('倍数异常回落到 1', () async {
      final r = await scan({
        'game': 'ssq',
        'issue': '2026139',
        'multiplier': 500,
        'rows': [
          {'front': [1, 2, 3, 4, 5, 6], 'back': [7]},
        ],
      });
      expect(r.draft.multiplier, 1);
    });

    test('低置信度会提醒核对', () async {
      final r = await scan({
        'game': 'ssq',
        'issue': '2026139',
        'confidence': 0.4,
        'rows': [
          {'front': [1, 2, 3, 4, 5, 6], 'back': [7]},
        ],
      });
      expect(r.warnings.join(), contains('40%'));
    });

    test('不是彩票时报错', () async {
      expect(
        () => scan({'game': '', 'rows': [], 'warnings': ['照片里不是双色球或大乐透彩票']}),
        throwsA(isA<AiException>().having((e) => e.message, 'message', contains('不是双色球'))),
      );
    });

    test('模型回复读不出 JSON 时标记为可重试', () async {
      final client = clientReturning(chatReply('这张图有点糊，我看不清号码'));
      await expectLater(
        scanTicketPhoto(client: client, image: Uint8List.fromList([0]), fallbackIssue: '2026140'),
        throwsA(isA<AiException>()
            .having((e) => e.message, 'message', contains('没读懂'))
            .having((e) => e.message, 'message', contains('模型原话'))
            .having((e) => e.transient, 'transient', isTrue)),
      );
    });

    test('围栏没闭合也能解析', () async {
      final client = clientReturning(chatReply(
          '```json\n{"game":"ssq","issue":"2026139","rows":[{"front":[1,2,3,4,5,6],"back":[7]}]}'));
      final r = await scanTicketPhoto(
        client: client,
        image: Uint8List.fromList([0]),
        fallbackIssue: '2026140',
      );
      expect(r.draft.rows.single.front, [1, 2, 3, 4, 5, 6]);
      expect(r.draft.issue, '2026139');
    });

    test('全都识别不全时报错', () async {
      expect(
        () => scan({
          'game': 'ssq',
          'issue': '2026139',
          'rows': [
            {'front': [1], 'back': []},
          ],
        }),
        throwsA(isA<AiException>()),
      );
    });
  });
}
