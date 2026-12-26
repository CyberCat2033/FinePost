import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:finepost_ai_client/finepost_ai_client.dart';
import 'package:test/test.dart';

const _apiKey = 'sk-mock-local-key-987654321';
const _tinyJpeg = <int>[0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46];
const _tinyPng = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

const _boards = <PinterestBoard>[
  PinterestBoard(
    id: 'board_autumn',
    name: 'Autumn Landscapes',
    description: 'Golden hour forest trails',
  ),
  PinterestBoard(
    id: 'board_neon',
    name: 'Night & Cyberpunk',
    description: 'Wet city reflections and neon lights',
  ),
];

PostGroup _photoGroup({
  bool includeExifInAi = true,
  bool tgAttachOriginals = true,
  CaptionStylePreset style = CaptionStylePreset.editorial,
}) => PostGroup(
  id: 'g1',
  title: 'Golden Autumn Ridge',
  mediaIds: const <String>['p1', 'p2'],
  coverMediaId: 'p1',
  stylePreset: style,
  contextHint: 'Late afternoon ridge walk',
  tgAttachOriginals: tgAttachOriginals,
  includeExifInAi: includeExifInAi,
  drafts: <PlatformKind, PlatformDraft>{
    PlatformKind.telegram: PlatformDraft(
      platform: PlatformKind.telegram,
      enabled: true,
      caption: 'Old TG caption',
    ),
    PlatformKind.instagram: PlatformDraft(
      platform: PlatformKind.instagram,
      enabled: false,
      caption: 'Old IG caption',
      hashtags: const <String>['#oldig'],
    ),
    PlatformKind.pinterest: PlatformDraft(
      platform: PlatformKind.pinterest,
      enabled: true,
      title: 'Old Pin title',
      caption: 'Old Pin desc',
      hashtags: const <String>['#oldpin'],
      boardId: 'board_autumn',
      pinterestAllPhotos: true,
    ),
  },
);

void main() {
  late HttpServer server;
  late Uri base;
  late Future<void> Function(HttpRequest request, String body) handler;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}');
    handler = (_, _) async => fail('Unexpected HTTP request');
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      await handler(request, body);
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  group('model discovery and connection check', () {
    test('merges and sorts OpenAI /models and Ollama /api/tags', () async {
      final paths = <String>[];
      handler = (request, body) async {
        paths.add(request.uri.path);
        expect(request.method, 'GET');
        expect(request.headers.value('authorization'), 'Bearer $_apiKey');
        request.response.write(
          request.uri.path == '/custom/v1/models'
              ? '{"data":[{"id":"qwen3-vl:4b"},{"id":"gemma4:e4b"}]}'
              : '{"models":[{"name":"gemma4:e2b"},{"name":"gemma4:e4b"}]}',
        );
        await request.response.close();
      };

      final client = OpenAiCompatibleVlmClient(
        baseUrl: '$base/custom/v1/',
        model: 'gemma4:e4b',
        apiKey: _apiKey,
      );
      addTearDown(client.dispose);

      final check = await client.testConnection();
      expect(check.ok, isTrue);
      expect(check.discoveredModels, [
        'gemma4:e2b',
        'gemma4:e4b',
        'qwen3-vl:4b',
      ]);
      expect(check.messageSafe, 'Connected · 3 models available');
      expect(paths, ['/custom/v1/models', '/api/tags']);

      final models = await client.listModels();
      expect(models, ['gemma4:e2b', 'gemma4:e4b', 'qwen3-vl:4b']);
    });

    test('falls back to /v1/models when base URL has no path prefix', () async {
      final paths = <String>[];
      handler = (request, _) async {
        paths.add(request.uri.path);
        if (request.uri.path == '/v1/models') {
          request.response.write('{"data":[{"id":"llama-vlm"}]}');
        } else {
          request.response.statusCode = 404;
        }
        await request.response.close();
      };

      final client = OpenAiCompatibleVlmClient(
        baseUrl: '$base',
        model: 'llama-vlm',
      );
      addTearDown(client.dispose);

      final check = await client.testConnection();
      expect(check.ok, isTrue);
      expect(check.discoveredModels, ['llama-vlm']);
      expect(paths, ['/models', '/v1/models', '/api/tags']);
    });

    test(
      'rejects invalid URLs without network calls and redacts keys',
      () async {
        final client = OpenAiCompatibleVlmClient(
          baseUrl: '$base/?api_key=$_apiKey',
          model: 'gemma4:e4b',
          apiKey: _apiKey,
        );
        addTearDown(client.dispose);

        final check = await client.testConnection();
        expect(check.ok, isFalse);
        expect(check.messageSafe, isNot(contains(_apiKey)));

        await expectLater(
          client.listModels(),
          throwsA(
            isA<VlmException>().having(
              (e) => e.messageSafe,
              'messageSafe',
              isNot(contains(_apiKey)),
            ),
          ),
        );
      },
    );
  });

  group('chat completions generation', () {
    test(
      'sends multimodal payload, optional EXIF, boards and parses all platforms',
      () async {
        Map<String, Object?>? captured;
        handler = (request, body) async {
          expect(request.method, 'POST');
          expect(request.uri.path, '/v1/chat/completions');
          expect(request.headers.value('authorization'), 'Bearer $_apiKey');
          captured = jsonDecode(body) as Map<String, Object?>;
          request.response.write(
            jsonEncode(<String, Object?>{
              'model': 'gemma4:e4b',
              'choices': <Object?>[
                <String, Object?>{
                  'message': <String, Object?>{
                    'role': 'assistant',
                    'content': jsonEncode(<String, Object?>{
                      'telegram_caption':
                          'Warm late-afternoon light over the pine ridge on Fujifilm X-T5.',
                      'instagram_caption':
                          'Golden ridge stillness before dusk.',
                      'instagram_hashtags': <String>[
                        '#AutumnLight',
                        'goldenhour',
                        '#autumnlight',
                        '  #fujifilmxt5, ',
                      ],
                      'pinterest_title': 'Golden Hour Autumn Pine Ridge',
                      'pinterest_description':
                          'Warm autumn sunlight over a pine forest ridge.',
                      'pinterest_hashtags': <String>[
                        '#autumnlandscape',
                        'foresttrail',
                      ],
                      'suggested_board_id': 'board_neon',
                    }),
                  },
                },
              ],
            }),
          );
          await request.response.close();
        };

        final client = OpenAiCompatibleVlmClient(
          baseUrl: '$base/v1',
          model: 'gemma4:e4b',
          apiKey: _apiKey,
        );
        addTearDown(client.dispose);

        final result = await client.generateDrafts(
          VlmGenerationRequest(
            group: _photoGroup(includeExifInAi: true),
            images: const <List<int>>[_tinyJpeg, _tinyPng],
            localeCode: 'en',
            exif: const <ExifSummary>[
              ExifSummary(
                cameraModel: 'Fujifilm X-T5',
                lensModel: '35mm f/1.4',
                focalLengthMm: 35,
                aperture: 1.4,
                iso: 160,
                hasGps: true,
              ),
            ],
            boards: _boards,
            totalMediaCount: 6,
          ),
          CancelToken(),
        );

        expect(captured, isNotNull);
        expect(captured!['model'], 'gemma4:e4b');
        final responseFormat =
            captured!['response_format'] as Map<String, Object?>;
        expect(responseFormat['type'], 'json_schema');

        final messages = captured!['messages'] as List<Object?>;
        final userMessage = messages[1] as Map<String, Object?>;
        final parts = userMessage['content'] as List<Object?>;
        expect(parts, hasLength(3));
        // Images precede task text so Ollama keeps instructions newest.
        final img1 =
            ((parts[0] as Map<String, Object?>)['image_url']
                    as Map<String, Object?>)['url']
                as String;
        final img2 =
            ((parts[1] as Map<String, Object?>)['image_url']
                    as Map<String, Object?>)['url']
                as String;
        expect(img1, startsWith('data:image/jpeg;base64,'));
        expect(img2, startsWith('data:image/png;base64,'));
        final promptText = (parts[2] as Map<String, Object?>)['text'] as String;
        expect(promptText, contains('Fujifilm X-T5'));
        expect(promptText, contains('35mm'));
        expect(promptText, contains('board_autumn'));
        expect(promptText, contains('board_neon'));
        expect(promptText, contains('Late afternoon ridge walk'));
        expect(promptText, contains('6 frames'));

        expect(result.modelUsed, 'gemma4:e4b');
        expect(
          result.drafts[PlatformKind.telegram]!.caption,
          contains('pine ridge'),
        );
        // Preserves existing enabled and pinterestAllPhotos flags.
        expect(result.drafts[PlatformKind.instagram]!.enabled, isFalse);
        expect(result.drafts[PlatformKind.instagram]!.hashtags, [
          '#AutumnLight',
          '#goldenhour',
          '#fujifilmxt5',
        ]);
        final pin = result.drafts[PlatformKind.pinterest]!;
        expect(pin.title, 'Golden Hour Autumn Pine Ridge');
        expect(pin.caption, contains('Warm autumn sunlight'));
        expect(pin.hashtags, ['#autumnlandscape', '#foresttrail']);
        expect(pin.boardId, 'board_neon');
        expect(pin.pinterestAllPhotos, isTrue);
      },
    );

    test(
      'text-only post requests and returns only Telegram caption without images',
      () async {
        Map<String, Object?>? captured;
        handler = (request, body) async {
          expect(request.uri.path, '/v1/chat/completions');
          captured = jsonDecode(body) as Map<String, Object?>;
          request.response.write(
            jsonEncode(<String, Object?>{
              'choices': <Object?>[
                <String, Object?>{
                  'message': <String, Object?>{
                    'content':
                        '{"telegram_caption":"Friday print drop update."}',
                  },
                },
              ],
            }),
          );
          await request.response.close();
        };

        final client = OpenAiCompatibleVlmClient(
          baseUrl: '$base',
          model: 'gemma4:e2b',
        );
        addTearDown(client.dispose);

        final textGroup = PostGroup(
          id: 'gt_1',
          title: 'Print Drop',
          contextHint: 'Friday announcement',
          drafts: <PlatformKind, PlatformDraft>{
            PlatformKind.telegram: PlatformDraft(
              platform: PlatformKind.telegram,
              enabled: true,
            ),
          },
        );
        final result = await client.generateDrafts(
          VlmGenerationRequest(group: textGroup, images: const <List<int>>[]),
          CancelToken(),
        );

        final userMessage =
            (captured!['messages'] as List<Object?>)[1] as Map<String, Object?>;
        expect(userMessage['content'], isA<String>());
        final schema =
            ((captured!['response_format']
                        as Map<String, Object?>)['json_schema']
                    as Map<String, Object?>)['schema']
                as Map<String, Object?>;
        expect(schema['required'], ['telegram_caption']);
        expect(result.drafts.keys, [PlatformKind.telegram]);
        expect(
          result.drafts[PlatformKind.telegram]!.caption,
          'Friday print drop update.',
        );
      },
    );

    test(
      'targeted singlePlatform and hashtagsOnly preserve untouched fields',
      () async {
        final seenSchemas = <List<Object?>>[];
        handler = (request, body) async {
          final parsed = jsonDecode(body) as Map<String, Object?>;
          final schema =
              ((parsed['response_format']
                          as Map<String, Object?>)['json_schema']
                      as Map<String, Object?>)['schema']
                  as Map<String, Object?>;
          final reqKeys = schema['required'] as List<Object?>;
          seenSchemas.add(reqKeys);
          final content = reqKeys.contains('instagram_caption')
              ? '{"instagram_caption":"Fresh IG copy","instagram_hashtags":["#fresh","#ig"]}'
              : '{"pinterest_hashtags":"#seotag1, #seotag2 #seotag1"}';
          request.response.write(
            jsonEncode(<String, Object?>{
              'choices': <Object?>[
                <String, Object?>{
                  'message': <String, Object?>{'content': content},
                },
              ],
            }),
          );
          await request.response.close();
        };

        final client = OpenAiCompatibleVlmClient(
          baseUrl: '$base/v1',
          model: 'qwen3-vl:4b',
        );
        addTearDown(client.dispose);

        final group = _photoGroup(includeExifInAi: false);
        final igOnly = await client.generateDrafts(
          VlmGenerationRequest(
            group: group,
            images: const <List<int>>[_tinyJpeg],
            target: VlmGenerationTarget.singlePlatform,
            targetPlatform: PlatformKind.instagram,
          ),
          CancelToken(),
        );
        expect(igOnly.drafts.keys, [PlatformKind.instagram]);
        expect(igOnly.drafts[PlatformKind.instagram]!.caption, 'Fresh IG copy');
        expect(igOnly.drafts[PlatformKind.instagram]!.hashtags, [
          '#fresh',
          '#ig',
        ]);

        final pinTagsOnly = await client.generateDrafts(
          VlmGenerationRequest(
            group: group,
            images: const <List<int>>[_tinyJpeg],
            boards: _boards,
            target: VlmGenerationTarget.hashtagsOnly,
            targetPlatform: PlatformKind.pinterest,
          ),
          CancelToken(),
        );
        expect(pinTagsOnly.drafts.keys, [PlatformKind.pinterest]);
        final pin = pinTagsOnly.drafts[PlatformKind.pinterest]!;
        expect(pin.title, 'Old Pin title');
        expect(pin.caption, 'Old Pin desc');
        expect(pin.boardId, 'board_autumn');
        expect(pin.hashtags, ['#seotag1', '#seotag2']);
        expect(seenSchemas, [
          ['instagram_caption', 'instagram_hashtags'],
          ['pinterest_hashtags'],
        ]);
      },
    );

    test(
      'cascades response_format on HTTP 400/422 and parses think + fenced JSON',
      () async {
        final modes = <Object?>[];
        handler = (request, body) async {
          final parsed = jsonDecode(body) as Map<String, Object?>;
          final rf = parsed['response_format'] as Map<String, Object?>?;
          modes.add(rf?['type']);
          if (rf != null) {
            request.response
              ..statusCode = rf['type'] == 'json_schema' ? 400 : 422
              ..write('unsupported response_format');
            await request.response.close();
            return;
          }
          request.response.write(
            jsonEncode(<String, Object?>{
              'choices': <Object?>[
                <String, Object?>{
                  'message': <String, Object?>{
                    'content': <Object?>[
                      <String, Object?>{
                        'type': 'text',
                        'text':
                            '<think>Analyzing colors and board...</think>\n'
                            'Here is the JSON:\n```json\n'
                            '{"pinterest_title":"Misty Pine","pinterest_description":"Calm view","pinterest_hashtags":["#pine"],"suggested_board_id":"Night & Cyberpunk"}\n'
                            '```',
                      },
                    ],
                  },
                },
              ],
            }),
          );
          await request.response.close();
        };

        final client = OpenAiCompatibleVlmClient(
          baseUrl: '$base/v1',
          model: 'qwen3-vl:4b',
        );
        addTearDown(client.dispose);

        final result = await client.generateDrafts(
          VlmGenerationRequest(
            group: _photoGroup(),
            images: const <List<int>>[_tinyJpeg],
            boards: _boards,
            target: VlmGenerationTarget.singlePlatform,
            targetPlatform: PlatformKind.pinterest,
          ),
          CancelToken(),
        );

        expect(modes, ['json_schema', 'json_object', null]);
        final pin = result.drafts[PlatformKind.pinterest]!;
        expect(pin.title, 'Misty Pine');
        expect(pin.boardId, 'board_neon'); // Resolved by case-insensitive name.
      },
    );

    test('ignores hallucinated board IDs and rejects empty responses', () {
      final group = _photoGroup();
      final parsed = VlmResponseParser.parseChatCompletion(
        <String, Object?>{
          'choices': <Object?>[
            <String, Object?>{
              'message': <String, Object?>{
                'content':
                    '{"pinterest_title":"Title","pinterest_description":"Desc","pinterest_hashtags":[],"suggested_board_id":"invented_board"}',
              },
            },
          ],
        },
        VlmGenerationRequest(
          group: group,
          images: const <List<int>>[_tinyJpeg],
          boards: _boards,
          target: VlmGenerationTarget.singlePlatform,
          targetPlatform: PlatformKind.pinterest,
        ),
      );
      expect(parsed.drafts[PlatformKind.pinterest]!.boardId, 'board_autumn');

      expect(
        () => VlmResponseParser.parseChatCompletion(<String, Object?>{
          'choices': <Object?>[
            <String, Object?>{
              'message': <String, Object?>{'content': '{}'},
            },
          ],
        }, VlmGenerationRequest(group: group, images: const <List<int>>[])),
        throwsA(
          isA<VlmException>().having(
            (e) => e.code,
            'code',
            VlmErrorCode.emptyResponse,
          ),
        ),
      );
    });
  });

  group('serial queue, cancellation, dynamic config, and error safety', () {
    test(
      'executes strictly sequentially and cancels queued waiters without breaking lock',
      () async {
        var inFlight = 0;
        var maxInFlight = 0;
        final order = <String>[];
        final firstStarted = Completer<void>();
        final releaseFirst = Completer<void>();

        handler = (request, body) async {
          final parsed = jsonDecode(body) as Map<String, Object?>;
          final userText =
              ((parsed['messages'] as List<Object?>)[1]
                      as Map<String, Object?>)['content']
                  as String;
          final tag = userText.contains('JOB_1')
              ? 'JOB_1'
              : (userText.contains('JOB_2') ? 'JOB_2' : 'JOB_3');
          inFlight++;
          if (inFlight > maxInFlight) maxInFlight = inFlight;
          order.add('start:$tag');
          if (tag == 'JOB_1') {
            firstStarted.complete();
            await releaseFirst.future;
          }
          order.add('end:$tag');
          inFlight--;
          request.response.write(
            jsonEncode(<String, Object?>{
              'choices': <Object?>[
                <String, Object?>{
                  'message': <String, Object?>{
                    'content': '{"telegram_caption":"Done $tag"}',
                  },
                },
              ],
            }),
          );
          await request.response.close();
        };

        final client = OpenAiCompatibleVlmClient(
          baseUrl: '$base/v1',
          model: 'gemma4:e4b',
        );
        addTearDown(client.dispose);

        VlmGenerationRequest job(String label) => VlmGenerationRequest(
          group: PostGroup(id: label, title: label),
          images: const <List<int>>[],
        );

        final token1 = CancelToken();
        final token2 = CancelToken();
        final token3 = CancelToken();

        final f1 = client.generateDrafts(job('JOB_1'), token1);
        await firstStarted.future;

        final f2 = client.generateDrafts(job('JOB_2'), token2);
        final f3 = client.generateDrafts(job('JOB_3'), token3);

        // Cancel JOB_2 while queued — it must fail immediately while JOB_1 runs,
        // and JOB_3 must STILL wait until JOB_1 completes.
        token2.cancel();
        await expectLater(
          f2,
          throwsA(
            isA<VlmException>().having(
              (e) => e.isCancelled,
              'cancelled',
              isTrue,
            ),
          ),
        );
        expect(order, ['start:JOB_1']);

        releaseFirst.complete();
        final r1 = await f1;
        final r3 = await f3;
        expect(r1.drafts[PlatformKind.telegram]!.caption, 'Done JOB_1');
        expect(r3.drafts[PlatformKind.telegram]!.caption, 'Done JOB_3');
        expect(maxInFlight, 1);
        expect(order, ['start:JOB_1', 'end:JOB_1', 'start:JOB_3', 'end:JOB_3']);
      },
    );

    test(
      'cancels an in-flight stalled HTTP generation immediately and unblocks next job',
      () async {
        var count = 0;
        final stalledStarted = Completer<void>();
        handler = (request, _) async {
          count++;
          if (count == 1) {
            stalledStarted.complete();
            // Intentionally never respond.
            await Future<void>.delayed(const Duration(seconds: 10));
            return;
          }
          request.response.write(
            '{"choices":[{"message":{"content":"{\\"telegram_caption\\":\\"Recovered\\"}"}}]}',
          );
          await request.response.close();
        };

        final client = OpenAiCompatibleVlmClient(
          baseUrl: '$base/v1',
          model: 'gemma4:e4b',
          generationTimeout: const Duration(seconds: 30),
        );
        addTearDown(client.dispose);

        final cancel1 = CancelToken();
        final f1 = client.generateDrafts(
          VlmGenerationRequest(
            group: PostGroup(id: 'g1', title: 'Stalled'),
            images: const <List<int>>[],
          ),
          cancel1,
        );
        await stalledStarted.future;

        final sw = Stopwatch()..start();
        cancel1.cancel();
        await expectLater(
          f1,
          throwsA(
            isA<VlmException>().having(
              (e) => e.isCancelled,
              'cancelled',
              isTrue,
            ),
          ),
        );
        expect(sw.elapsedMilliseconds, lessThan(1500));

        final r2 = await client.generateDrafts(
          VlmGenerationRequest(
            group: PostGroup(id: 'g2', title: 'Next'),
            images: const <List<int>>[],
          ),
          CancelToken(),
        );
        expect(r2.drafts[PlatformKind.telegram]!.caption, 'Recovered');
      },
    );

    test(
      'redacts API key on HTTP errors and reads dynamic config updates',
      () async {
        var activeModel = 'gemma4:e2b';
        final seenModels = <String>[];
        handler = (request, body) async {
          final parsed = jsonDecode(body) as Map<String, Object?>;
          final model = parsed['model'] as String;
          seenModels.add(model);
          if (model == 'gemma4:e2b') {
            request.response
              ..statusCode = 401
              ..write('Unauthorized Bearer $_apiKey');
            await request.response.close();
            return;
          }
          request.response.write(
            '{"choices":[{"message":{"content":"{\\"telegram_caption\\":\\"Updated model ok\\"}"}}]}',
          );
          await request.response.close();
        };

        final client = OpenAiCompatibleVlmClient.dynamic(
          configProvider: () => VlmEndpointConfig(
            baseUrl: '$base/v1',
            model: activeModel,
            apiKey: _apiKey,
          ),
        );
        addTearDown(client.dispose);

        await expectLater(
          client.generateDrafts(
            VlmGenerationRequest(
              group: PostGroup(id: 'g1', title: 'Test'),
              images: const <List<int>>[],
            ),
            CancelToken(),
          ),
          throwsA(
            isA<VlmException>()
                .having((e) => e.code, 'code', VlmErrorCode.unauthorized)
                .having((e) => e.messageSafe, 'safe', isNot(contains(_apiKey))),
          ),
        );

        activeModel = 'qwen3-vl:4b';
        final ok = await client.generateDrafts(
          VlmGenerationRequest(
            group: PostGroup(id: 'g1', title: 'Test'),
            images: const <List<int>>[],
          ),
          CancelToken(),
        );
        expect(seenModels, ['gemma4:e2b', 'qwen3-vl:4b']);
        expect(ok.drafts[PlatformKind.telegram]!.caption, 'Updated model ok');
      },
    );

    test(
      'handles Gemma 4 thought tags, rejects unclosed reasoning, length truncation, and malformed fields',
      () {
        final group = _photoGroup();

        // Closed Gemma 4 reasoning block containing internal JSON is stripped cleanly.
        final gemma = VlmResponseParser.parseChatCompletion(
          <String, Object?>{
            'choices': <Object?>[
              <String, Object?>{
                'finish_reason': 'stop',
                'message': <String, Object?>{
                  'content':
                      '<|channel>thought\n{"telegram_caption":"draft thought"}<channel|>'
                      '{"telegram_caption":"Final verified caption"}',
                },
              },
            ],
          },
          VlmGenerationRequest(
            group: group,
            images: const <List<int>>[],
            target: VlmGenerationTarget.singlePlatform,
            targetPlatform: PlatformKind.telegram,
          ),
        );
        expect(
          gemma.drafts[PlatformKind.telegram]!.caption,
          'Final verified caption',
        );

        // Unclosed <think> or Gemma thought block with JSON inside MUST be rejected.
        for (final truncated in [
          '<think>{"telegram_caption":"internal leak"}',
          '<|channel>thought\n{"telegram_caption":"internal leak"}',
        ]) {
          expect(
            () => VlmResponseParser.parseChatCompletion(
              <String, Object?>{
                'choices': <Object?>[
                  <String, Object?>{
                    'message': <String, Object?>{'content': truncated},
                  },
                ],
              },
              VlmGenerationRequest(
                group: group,
                images: const <List<int>>[],
                target: VlmGenerationTarget.singlePlatform,
                targetPlatform: PlatformKind.telegram,
              ),
            ),
            throwsA(
              isA<VlmException>().having(
                (e) => e.code,
                'code',
                VlmErrorCode.invalidResponse,
              ),
            ),
          );
        }

        // finish_reason: length is rejected even if partial JSON is parseable.
        expect(
          () => VlmResponseParser.parseChatCompletion(
            <String, Object?>{
              'choices': <Object?>[
                <String, Object?>{
                  'finish_reason': 'length',
                  'message': <String, Object?>{
                    'content': '{"telegram_caption":"Cut off"}',
                  },
                },
              ],
            },
            VlmGenerationRequest(
              group: group,
              images: const <List<int>>[],
              target: VlmGenerationTarget.singlePlatform,
              targetPlatform: PlatformKind.telegram,
            ),
          ),
          throwsA(
            isA<VlmException>().having(
              (e) => e.code,
              'code',
              VlmErrorCode.invalidResponse,
            ),
          ),
        );

        // Malformed field type (instagram_hashtags: 42) rejects instead of clearing drafts.
        expect(
          () => VlmResponseParser.parseChatCompletion(
            <String, Object?>{
              'choices': <Object?>[
                <String, Object?>{
                  'message': <String, Object?>{
                    'content':
                        '{"telegram_caption":"Valid","instagram_caption":"Valid","instagram_hashtags":42,"pinterest_title":"T","pinterest_description":"D","pinterest_hashtags":[],"suggested_board_id":null}',
                  },
                },
              ],
            },
            VlmGenerationRequest(
              group: group,
              images: const <List<int>>[_tinyJpeg],
            ),
          ),
          throwsA(
            isA<VlmException>().having(
              (e) => e.code,
              'code',
              VlmErrorCode.invalidResponse,
            ),
          ),
        );
      },
    );

    test(
      'cancellation and disposal unblock stalled configProvider immediately',
      () async {
        final neverResolves = Completer<VlmEndpointConfig>();
        final client = OpenAiCompatibleVlmClient.dynamic(
          configProvider: () => neverResolves.future,
          probeTimeout: const Duration(seconds: 30),
        );

        final token = CancelToken();
        final f1 = client.generateDrafts(
          VlmGenerationRequest(
            group: PostGroup(id: 'g1', title: 'Test'),
            images: const <List<int>>[],
          ),
          token,
        );
        token.cancel();
        await expectLater(
          f1,
          throwsA(
            isA<VlmException>().having(
              (e) => e.isCancelled,
              'cancelled',
              isTrue,
            ),
          ),
        );

        final f2 = client.generateDrafts(
          VlmGenerationRequest(
            group: PostGroup(id: 'g2', title: 'Test 2'),
            images: const <List<int>>[],
          ),
          CancelToken(),
        );
        client.dispose();
        await expectLater(
          f2,
          throwsA(
            isA<VlmException>().having(
              (e) => e.isCancelled,
              'cancelled',
              isTrue,
            ),
          ),
        );
      },
    );

    test('caps board context to 30 boards and clips long descriptions', () {
      final manyBoards = <PinterestBoard>[
        for (var i = 0; i < 40; i++)
          PinterestBoard(
            id: 'b_$i',
            name: 'Board $i ${'X' * 80}',
            description: 'Desc $i\n${'Y' * 200}',
          ),
      ];
      final body = VlmPromptBuilder.buildRequestBody(
        model: 'gemma4:e4b',
        request: VlmGenerationRequest(
          group: _photoGroup(),
          images: const <List<int>>[_tinyJpeg],
          boards: manyBoards,
        ),
        responseFormatMode: ResponseFormatMode.jsonSchema,
      );
      final parts =
          ((body['messages'] as List<Object?>)[1]
                  as Map<String, Object?>)['content']
              as List<Object?>;
      final prompt = (parts.last as Map<String, Object?>)['text'] as String;
      expect(prompt, contains('b_0'));
      expect(prompt, contains('b_29'));
      expect(prompt, isNot(contains('b_30')));
      expect(prompt, isNot(contains('Y' * 120)));
    });
  });
}
