import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:finepost_ai_client/finepost_ai_client.dart';
import 'package:test/test.dart';

const _apiKey = 'sk-mock-local-key-987654321';
const _tinyJpeg = <int>[0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46];
const _tinyPng = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

const _frameJpeg = <int>[
  255,
  216,
  255,
  192,
  0,
  11,
  8,
  1,
  0,
  2,
  0,
  1,
  1,
  17,
  0,
  255,
  217,
];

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

class _PendingHttp implements HttpClient {
  final opening = Completer<void>();
  final release = Completer<HttpClientRequest>();
  final events = <String>[];

  @override
  Future<HttpClientRequest> getUrl(Uri url) => _open('GET');
  @override
  Future<HttpClientRequest> postUrl(Uri url) => _open('POST');
  Future<HttpClientRequest> _open(String verb) {
    events.add(verb);
    opening.complete();
    return release.future;
  }

  @override
  void close({bool force = false}) => events.add('closed');
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.isSetter) return null;
    return super.noSuchMethod(invocation);
  }
}

class _LateRequest implements HttpClientRequest {
  _LateRequest(this.events);
  final List<String> events;
  @override
  void abort([Object? exception, StackTrace? stackTrace]) {
    events.add('aborted');
    throw const SocketException('already closed');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    events.add(invocation.memberName.toString());
    return super.noSuchMethod(invocation);
  }
}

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

  for (final fallback in [false, true]) {
    test(
      'video prompt and bounded attachments (poster fallback $fallback)',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'finepost_ai_frames_',
        );
        addTearDown(() => dir.delete(recursive: true));
        final frames = <String>[];
        for (var i = 0; i < 6; i++) {
          final file = await File(
            '${dir.path}/frame$i.jpg',
          ).writeAsBytes(_frameJpeg);
          frames.add(file.path);
        }
        handler = (request, body) async {
          final messages = (jsonDecode(body) as Map)['messages'] as List;
          final parts = (messages.last as Map)['content'] as List;
          expect(parts.length, fallback ? 2 : 5);
          for (final image in parts.take(parts.length - 1)) {
            expect(
              ((image as Map)['image_url'] as Map)['url'],
              startsWith('data:image/jpeg;base64,'),
            );
          }
          final prompt = (parts.last as Map)['text'] as String;
          expect(prompt, contains('Instagram Reels'));
          expect(prompt, contains(fallback ? 'landscape' : 'vertical 9:16'));
          expect(prompt, contains(fallback ? 'no audio' : 'audio present'));
          expect(prompt, contains('4.5 seconds'));
          expect(prompt, isNot(contains('originals')));
          expect(body, isNot(contains(dir.path)));
          request.response.write(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': jsonEncode({'telegram_caption': 'Clip'}),
                  },
                },
              ],
            }),
          );
          await request.response.close();
        };
        final client = OpenAiCompatibleVlmClient(
          baseUrl: '$base',
          model: 'local',
        );
        addTearDown(client.dispose);
        final result = await client.generateDrafts(
          VlmGenerationRequest(
            group: PostGroup(id: 'g', mediaIds: ['v'], tgAttachOriginals: true),
            images: [],
            target: VlmGenerationTarget.singlePlatform,
            targetPlatform: PlatformKind.telegram,
          ).withMediaItems([
            MediaItem(
              id: 'v',
              sourcePath: 'clip.mp4',
              fileName: 'clip.mp4',
              width: 1920,
              height: 1080,
              kind: MediaKind.video,
              thumbnailPath: frames.first,
              video: VideoMetadata(
                durationMs: 4500,
                rotationDegrees: fallback ? 0 : 90,
                hasAudio: !fallback,
                keyframePaths: fallback ? [] : frames,
              ),
            ),
          ]),
          CancelToken(),
        );
        expect(result.drafts[PlatformKind.telegram]!.caption, 'Clip');
      },
    );
  }

  test('oversized cached video frame never reaches the model', () async {
    final dir = await Directory.systemTemp.createTemp('finepost_ai_large_');
    addTearDown(() => dir.delete(recursive: true));
    final poster = await File('${dir.path}/poster.jpg').writeAsBytes([
      255,
      216,
      255,
      192,
      0,
      11,
      8,
      4,
      0,
      2,
      0,
      1,
      1,
      17,
      0,
      255,
      217,
    ]);
    final client = OpenAiCompatibleVlmClient(baseUrl: '$base', model: 'local');
    addTearDown(client.dispose);
    await expectLater(
      client.generateDrafts(
        VlmGenerationRequest(group: _photoGroup(), images: []),
        CancelToken(),
        mediaItems: [
          MediaItem(
            id: 'p1',
            sourcePath: 'clip',
            fileName: 'clip',
            kind: MediaKind.video,
            thumbnailPath: poster.path,
          ),
        ],
      ),
      throwsA(
        isA<VlmException>().having(
          (e) => e.code,
          'code',
          VlmErrorCode.imagePrepFailed,
        ),
      ),
    );
  });

  group('caption languages', () {
    String systemPrompt(VlmGenerationRequest request) {
      final body = VlmPromptBuilder.buildRequestBody(
        model: 'local',
        request: request,
        responseFormatMode: ResponseFormatMode.none,
      );
      final messages = body['messages'] as List<Map<String, Object?>>;
      return messages.first['content'] as String;
    }

    test('per-platform languages override UI locale with partial fallback', () {
      final prompt = systemPrompt(
        VlmGenerationRequest(
          group: _photoGroup(),
          images: [_tinyJpeg],
          localeCode: 'en',
          platformLanguages: {
            PlatformKind.telegram: PlatformLanguageConfig(
              primaryLanguage: 'ru',
            ),
            PlatformKind.instagram: PlatformLanguageConfig(
              primaryLanguage: 'en',
            ),
          },
        ),
      );
      expect(prompt, contains('telegram_caption: use Russian'));
      expect(
        prompt,
        contains('instagram_caption, instagram_hashtags: use English'),
      );
      expect(
        prompt,
        contains(
          'pinterest_title, pinterest_description, pinterest_hashtags: use English',
        ),
      );
      expect(prompt, isNot(contains('Language: English.')));
    });

    test('empty and invalid legacy locales fall back to English', () {
      for (final code in ['', '  ', '??', 'bad code']) {
        final prompt = systemPrompt(
          VlmGenerationRequest(
            group: _photoGroup(),
            images: [_tinyJpeg],
            localeCode: code,
            platformLanguages: {
              PlatformKind.telegram: PlatformLanguageConfig(
                primaryLanguage: 'ru',
              ),
            },
          ),
        );
        expect(prompt, contains('telegram_caption: use Russian'));
        expect(
          prompt,
          contains('instagram_caption, instagram_hashtags: use English [en]'),
        );
        expect(
          systemPrompt(
            VlmGenerationRequest(
              group: _photoGroup(),
              images: [_tinyJpeg],
              localeCode: code,
            ),
          ),
          contains('Language: English.'),
        );
      }
    });

    test(
      'bilingual drafts require exactly two parts in each requested field',
      () {
        const valid = 'Sea||Море';
        for (final platform in PlatformKind.values) {
          VlmGenerationResult parse(
            Map<String, Object?> copy, {
            String separator = '||',
            bool tagsOnly = false,
          }) => VlmResponseParser.parseChatCompletion(
            {
              'choices': [
                {
                  'message': {'content': jsonEncode(copy)},
                },
              ],
            },
            VlmGenerationRequest(
              group: _photoGroup(),
              images: [_tinyJpeg],
              target: tagsOnly
                  ? VlmGenerationTarget.hashtagsOnly
                  : VlmGenerationTarget.singlePlatform,
              targetPlatform: platform,
              platformLanguages: {
                platform: PlatformLanguageConfig(
                  secondaryLanguage: 'ru',
                  bilingualSeparator: separator,
                ),
              },
            ),
          );
          final error = throwsA(
            isA<VlmException>().having(
              (e) => e.code,
              'code',
              VlmErrorCode.invalidResponse,
            ),
          );
          final fields = {
            'caption': valid,
            if (platform == PlatformKind.pinterest) 'title': valid,
          };
          for (final key in fields.keys) {
            for (final bad in [
              null,
              'Sea',
              '  ||Море',
              'Sea||  ',
              'Sea||Море||Mar',
            ]) {
              expect(() => parse({...fields, key: bad}), error);
            }
          }
          expect(() => parse(fields, separator: ''), error);
          expect(parse(fields).drafts[platform]!.caption, valid);
          final paragraphs = fields.map(
            (key, value) => MapEntry(key, value.replaceAll('||', '\n\n')),
          );
          expect(
            parse(paragraphs, separator: '\n\n').drafts[platform]!.caption,
            'Sea\n\nМоре',
          );
          if (platform != PlatformKind.telegram) {
            expect(
              parse({
                'hashtags': ['#sea'],
              }, tagsOnly: true).drafts[platform]!.hashtags,
              ['#sea'],
            );
          }
        }
      },
    );

    test('legacy requests keep one locale instruction', () {
      final prompt = systemPrompt(
        VlmGenerationRequest(
          group: _photoGroup(),
          images: [_tinyJpeg],
          localeCode: 'ru_RU',
        ),
      );
      expect(prompt, contains('Language: Russian (Русский).'));
      expect(prompt, isNot(contains('English')));
    });

    test(
      'hashtags only target the requested languages and preserve regions',
      () {
        final prompt = systemPrompt(
          VlmGenerationRequest(
            group: _photoGroup(),
            images: [_tinyJpeg],
            target: VlmGenerationTarget.hashtagsOnly,
            targetPlatform: PlatformKind.instagram,
            platformLanguages: {
              PlatformKind.instagram: PlatformLanguageConfig(
                primaryLanguage: 'pt-BR',
                secondaryLanguage: 'pt-PT',
              ),
              PlatformKind.telegram: PlatformLanguageConfig(
                primaryLanguage: 'ru',
              ),
            },
          ),
        );
        expect(
          prompt,
          contains('hashtags in both Português [pt-br] and Português [pt-pt]'),
        );
        expect(prompt, isNot(contains('Russian')));
        expect(prompt, isNot(contains('separated by')));
      },
    );

    test(
      'client requests and parses bilingual Pin copy in one completion',
      () async {
        const separator = '\n— "•" —\n';
        final title = ['Coast', 'Берег'].join(separator);
        final caption = ['Calm sea', 'Спокойное море'].join(separator);
        handler = (request, body) async {
          final messages =
              (jsonDecode(body) as Map<String, Object?>)['messages'] as List;
          final prompt = (messages.first as Map)['content'] as String;
          for (final field in ['pinterest_title', 'pinterest_description']) {
            expect(
              prompt,
              contains('$field: write English [en] first, then Russian'),
            );
          }
          expect(prompt, contains(jsonEncode(separator)));
          expect(prompt, contains('bilingual title under 100 characters'));
          expect(prompt, contains('hashtags in both English [en] and Russian'));
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': jsonEncode({
                      'pinterest_title': title,
                      'pinterest_description': caption,
                      'pinterest_hashtags': ['#sea', '#море'],
                      'suggested_board_id': null,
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
          model: 'local',
        );
        addTearDown(client.dispose);
        final result = await client.generateDrafts(
          VlmGenerationRequest(
            group: _photoGroup(),
            images: [_tinyJpeg],
            localeCode: 'de',
            target: VlmGenerationTarget.singlePlatform,
            targetPlatform: PlatformKind.pinterest,
            platformLanguages: {
              PlatformKind.pinterest: PlatformLanguageConfig(
                primaryLanguage: 'en',
                secondaryLanguage: 'ru',
                bilingualSeparator: separator,
              ),
            },
          ),
          CancelToken(),
        );
        final pin = result.drafts[PlatformKind.pinterest]!;
        expect(pin.caption, caption);
        expect(pin.title, title);
        expect(pin.hashtags, ['#sea', '#море']);
      },
    );
  });

  group('BYOK', () {
    const routerKey = 'sk-or-v1-mock-only-no-real-credentials';
    const customKey = 'mock-custom-credential';
    const localKey = 'mock-private-local-credential';
    const textModel = 'deepseek/deepseek-chat-v3';
    final textPost = VlmGenerationRequest(
      group: PostGroup(id: 'text'),
      images: [],
    );
    final photoPost = VlmGenerationRequest(
      group: _photoGroup(),
      images: [_tinyJpeg],
      boards: _boards,
      totalMediaCount: 6,
      exif: const [ExifSummary(cameraModel: 'Fujifilm X-T5')],
      platformLanguages: {
        PlatformKind.telegram: PlatformLanguageConfig(primaryLanguage: 'ru'),
      },
    );

    OpenAiCompatibleVlmClient clientFor(VlmEndpointConfig config) {
      final client = OpenAiCompatibleVlmClient.dynamic(
        configProvider: () => config,
      );
      addTearDown(client.dispose);
      return client;
    }

    Matcher failsWith(VlmErrorCode code) =>
        throwsA(isA<VlmException>().having((e) => e.code, 'code', code));

    Future<void> respond(
      HttpRequest request,
      String text, {
      Object? usage,
      String? model,
    }) async {
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'model': ?model,
          'usage': ?usage,
          'choices': [
            {
              'message': {'content': text},
            },
          ],
        }),
      );
      await request.response.close();
    }

    test(
      'OpenRouter defaults to the HTTPS API without a supplied URL',
      () async {
        final client = clientFor(
          const VlmEndpointConfig(
            baseUrl: '',
            model: textModel,
            preset: AiProviderPreset.openRouter,
            apiKey: routerKey,
          ),
        );
        final transport = HttpClient()..findProxy = (_) => 'DIRECT';
        final urls = <Uri>[];
        transport.connectionFactory = (uri, _, _) async {
          urls.add(uri);
          throw const SocketException('No external connections in tests');
        };
        await HttpOverrides.runZoned(
          () => client.testConnection(),
          createHttpClient: (_) => transport,
        );
        expect(urls, [Uri.parse('$openRouterBaseUrl/models')]);
      },
    );

    test(
      'OpenRouter attributes probes and completions, parses actual usage',
      () async {
        final paths = <String>[];
        handler = (request, body) async {
          paths.add(request.uri.path);
          expect(request.headers.value('HTTP-Referer'), 'https://test.invalid');
          expect(request.headers.value('X-Title'), 'Test App');
          expect(request.headers.value('Authorization'), 'Bearer $routerKey');
          if (request.method == 'GET') {
            request.response.write('{"data":[{"id":"$textModel"}]}');
            await request.response.close();
          } else {
            expect(body, isNot(contains('image_url')));
            await respond(
              request,
              '{"telegram_caption":"Text"}',
              model: 'resolved-model',
              usage: {
                'prompt_tokens': 10,
                'completion_tokens': 4,
                'total_tokens': 15,
              },
            );
          }
        };
        final client = OpenAiCompatibleVlmClient(
          baseUrl: '$base/api/v1/',
          model: textModel,
          preset: AiProviderPreset.openRouter,
          apiKey: routerKey,
          supportsVision: false,
          hybridEnabled: true,
          appReferer: 'https://test.invalid',
          appTitle: 'Test App',
          onHybridStep: (_, _) => fail('Text needs no local vision'),
        );
        addTearDown(client.dispose);
        expect(await client.listModels(), [textModel]);
        final result = await client.generateDrafts(textPost, CancelToken());
        expect(paths, ['/api/v1/models', '/api/v1/chat/completions']);
        expect(result.modelUsed, 'resolved-model');
        expect(result.hybridSceneBrief, isNull);
        expect(result.usage!.durationMs, greaterThanOrEqualTo(0));
        expect(
          result.usage,
          AiUsageMetrics(
            promptTokens: 10,
            completionTokens: 4,
            totalTokens: 15,
            providerPreset: AiProviderPreset.openRouter,
            modelUsed: 'resolved-model',
            durationMs: result.usage!.durationMs,
          ),
        );
      },
    );

    test(
      'Custom allows no key, skips tags, blocks frames before file access',
      () async {
        final client = clientFor(
          VlmEndpointConfig(
            baseUrl: '$base/service/v1',
            model: 'text',
            preset: AiProviderPreset.custom,
            supportsVision: false,
          ),
        );
        final videoPost = textPost.withMediaItems([
          MediaItem(
            id: 'v',
            kind: MediaKind.video,
            sourcePath: 'clip.mp4',
            fileName: 'clip.mp4',
            thumbnailPath: '/missing/poster.jpg',
          ),
        ]);
        for (final request in [photoPost, videoPost]) {
          await expectLater(
            client.generateDrafts(request, CancelToken()),
            failsWith(VlmErrorCode.visionNotSupported),
          );
        }
        final paths = <String>[];
        handler = (request, body) async {
          paths.add(request.uri.path);
          for (final name in ['Authorization', 'HTTP-Referer', 'X-Title']) {
            expect(request.headers.value(name), isNull);
          }
          if (request.method == 'GET') {
            request.response.write('{"data":[]}');
            await request.response.close();
          } else {
            expect(body, isNot(contains('image_url')));
            final messages = (jsonDecode(body) as Map)['messages'] as List;
            expect((messages.last as Map)['content'], isA<String>());
            await respond(
              request,
              '{"telegram_caption":"Text"}',
              usage: {
                'prompt_tokens': -1,
                'completion_tokens': 7,
                'total_tokens': 'bad',
              },
            );
          }
        };
        expect((await client.testConnection()).ok, isTrue);
        final result = await client.generateDrafts(textPost, CancelToken());
        expect(result.drafts.keys, [PlatformKind.telegram]);
        expect(result.usage!.modelUsed, 'text');
        expect(result.usage!.promptTokens, 0);
        expect(result.usage!.totalTokens, 7);
        expect(paths, ['/service/v1/models', '/service/v1/chat/completions']);
      },
    );

    test(
      'Cloud, missing key, wrong origin and invalid custom URLs fail offline',
      () async {
        final configs = [
          VlmEndpointConfig(
            baseUrl: '$base',
            model: '',
            preset: AiProviderPreset.finePostCloud,
          ),
          VlmEndpointConfig(
            baseUrl: '$base',
            model: textModel,
            apiKey: '  ',
            preset: AiProviderPreset.openRouter,
          ),
          const VlmEndpointConfig(
            baseUrl: 'https://openrouter.ai.example.org',
            model: textModel,
            apiKey: routerKey,
            preset: AiProviderPreset.openRouter,
          ),
          for (final url in [
            'file:///tmp',
            'http://user@127.0.0.1',
            '$base?a=b',
            '$base#fragment',
            '$base/%ff',
          ])
            VlmEndpointConfig(
              baseUrl: url,
              model: textModel,
              preset: AiProviderPreset.custom,
            ),
        ];
        var connections = 0;
        await HttpOverrides.runZoned(
          () async {
            for (final config in configs) {
              final client = clientFor(config);
              final check = await client.testConnection();
              expect(check.ok, isFalse);
              if (config.preset == AiProviderPreset.finePostCloud) {
                for (final term in ['Stage 9', 'Local', 'BYOK']) {
                  expect(check.messageSafe, contains(term));
                }
              }
              await expectLater(
                client.generateDrafts(photoPost, CancelToken()),
                failsWith(VlmErrorCode.invalidConfig),
              );
            }
          },
          createHttpClient: (_) {
            connections++;
            throw const SocketException('Unexpected network');
          },
        );
        expect(connections, 0);
      },
    );

    test(
      'direct clients enforce transport, Local, vision and external authorization before opening HTTP',
      () async {
        var opened = 0;
        await HttpOverrides.runZoned(
          () async {
            for (final preset in [
              AiProviderPreset.custom,
              AiProviderPreset.local,
            ]) {
              for (final scheme in [
                'http',
                if (preset == AiProviderPreset.local) 'https',
              ]) {
                final client = OpenAiCompatibleVlmClient(
                  baseUrl: '$scheme://remote.example/v1',
                  model: 'vision',
                  apiKey: customKey,
                  preset: preset,
                  allowExternalImages: true,
                );
                addTearDown(client.dispose);
                expect((await client.testConnection()).ok, isFalse);
                await expectLater(
                  client.generateDrafts(photoPost, CancelToken()),
                  failsWith(VlmErrorCode.invalidConfig),
                );
              }
            }
            for (final id in [
              textModel,
              'deepseek/deepseek-chat-v3.1',
              'unknown/model',
            ]) {
              final client = OpenAiCompatibleVlmClient(
                baseUrl: openRouterBaseUrl,
                model: id,
                preset: AiProviderPreset.openRouter,
                apiKey: routerKey,
                allowExternalImages: true,
              );
              addTearDown(client.dispose);
              await expectLater(
                client.generateDrafts(photoPost, CancelToken()),
                failsWith(VlmErrorCode.visionNotSupported),
              );
            }
            for (final preset in [
              AiProviderPreset.custom,
              AiProviderPreset.local,
            ]) {
              final known = clientFor(
                VlmEndpointConfig(
                  baseUrl: '$base/v1',
                  model: textModel,
                  preset: preset,
                ),
              );
              await expectLater(
                known.generateDrafts(photoPost, CancelToken()),
                failsWith(VlmErrorCode.visionNotSupported),
              );
            }
            final client = clientFor(
              const VlmEndpointConfig(
                baseUrl: 'https://remote.example/v1',
                model: 'vision',
                preset: AiProviderPreset.custom,
              ),
            );
            await expectLater(
              client.generateDrafts(photoPost, CancelToken()),
              failsWith(VlmErrorCode.invalidConfig),
            );
          },
          createHttpClient: (_) {
            opened++;
            throw const SocketException('unexpected HTTP');
          },
        );
        expect(opened, 0);
      },
    );

    test(
      'OpenRouter discovery drives subsequent requests by exact ID',
      () async {
        var model = 'vendor/text';
        final client = OpenAiCompatibleVlmClient.dynamic(
          configProvider: () => VlmEndpointConfig(
            baseUrl: '$base/v1',
            preset: AiProviderPreset.openRouter,
            apiKey: routerKey,
            model: model,
            supportsVision: model == 'vendor/text' ? true : null,
          ),
        );
        addTearDown(client.dispose);
        handler = (request, body) async {
          if (request.method == 'GET') {
            request.response.write(
              jsonEncode({
                'data': [
                  {
                    'id': 'vendor/text',
                    'architecture': {
                      'input_modalities': ['text'],
                    },
                  },
                  {
                    'id': 'vendor/photo',
                    'architecture': {
                      'input_modalities': ['text', 'image', 'file'],
                    },
                  },
                  {
                    'id': 'vendor/unknown',
                    'architecture': {'input_modalities': 'image'},
                  },
                ],
              }),
            );
            await request.response.close();
          } else {
            expect((jsonDecode(body) as Map)['model'], 'vendor/photo');
            expect(body, contains('image_url'));
            await respond(request, '{"telegram_caption":"ok"}');
          }
        };
        final check = await client.testConnection();
        expect(check.visionFor(model), isFalse);
        expect(check.visionFor('vendor/photo'), isTrue);
        expect(check.visionFor('vendor/unknown'), isNull);
        await expectLater(
          client.generateDrafts(photoPost, CancelToken()),
          failsWith(VlmErrorCode.visionNotSupported),
        );
        model = 'vendor/photo';
        await client.generateDrafts(
          VlmGenerationRequest(
            group: _photoGroup(),
            images: [_tinyJpeg],
            target: VlmGenerationTarget.singlePlatform,
            targetPlatform: PlatformKind.telegram,
          ),
          CancelToken(),
        );
      },
    );

    for (final probe in [false, true]) {
      for (final timeout in [false, true]) {
        test(
          'late ${probe ? "GET" : "POST"} after ${timeout ? "timeout" : "cancellation"} is aborted untouched',
          () async {
            final http = _PendingHttp();
            final token = CancelToken();
            final client = OpenAiCompatibleVlmClient(
              baseUrl: 'https://remote.example/v1',
              model: 'vision',
              preset: AiProviderPreset.custom,
              apiKey: customKey,
              allowExternalImages: true,
              probeTimeout: const Duration(milliseconds: 100),
              generationTimeout: const Duration(milliseconds: 100),
            );
            addTearDown(client.dispose);
            await HttpOverrides.runZoned(() async {
              final done = probe
                  ? client.testConnection().then((check) {
                      expect(check.ok, isFalse);
                      if (timeout) {
                        expect(check.metadata['errorCode'], 'timeout');
                      }
                    })
                  : expectLater(
                      client.generateDrafts(photoPost, token),
                      failsWith(
                        timeout ? VlmErrorCode.timeout : VlmErrorCode.cancelled,
                      ),
                    );
              await http.opening.future;
              if (!timeout) {
                if (probe) {
                  client.dispose();
                } else {
                  token.cancel();
                }
              }
              await done;
              http.release.complete(_LateRequest(http.events));
              await Future<void>.delayed(Duration.zero);
              expect(http.events, contains('aborted'));
              expect(
                http.events,
                unorderedEquals([probe ? 'GET' : 'POST', 'closed', 'aborted']),
              );
            }, createHttpClient: (_) => http);
          },
        );
      }
    }

    test(
      'external image opt-in permits a direct visual payload through the intercepted transport',
      () async {
        final transport = _PendingHttp();
        final loopback = HttpClient();
        addTearDown(() => loopback.close(force: true));
        handler = (request, body) async {
          expect(body, contains('image_url'));
          expect(body, contains(base64Encode(_tinyJpeg)));
          await respond(request, '{"telegram_caption":"Visual"}');
        };
        final client = clientFor(
          const VlmEndpointConfig(
            baseUrl: 'https://remote.example/v1',
            model: 'vision',
            preset: AiProviderPreset.custom,
            allowExternalImages: true,
          ),
        );
        await HttpOverrides.runZoned(() async {
          final job = client.generateDrafts(
            VlmGenerationRequest(
              group: _photoGroup(),
              images: [_tinyJpeg],
              target: VlmGenerationTarget.singlePlatform,
              targetPlatform: PlatformKind.telegram,
            ),
            CancelToken(),
          );
          await transport.opening.future;
          transport.release.complete(await loopback.postUrl(base));
          expect((await job).drafts[PlatformKind.telegram]!.caption, 'Visual');
        }, createHttpClient: (_) => transport);
      },
    );

    test(
      'model identifiers are exact even with a short placeholder key',
      () async {
        handler = (request, body) async {
          expect((jsonDecode(body) as Map)['model'], 'local-vision');
          await respond(
            request,
            '{"telegram_caption":"A locally grown flower."}',
          );
        };
        final client = clientFor(
          VlmEndpointConfig(
            baseUrl: '$base',
            model: 'local-vision',
            apiKey: 'local',
          ),
        );
        final result = await client.generateDrafts(textPost, CancelToken());
        expect(
          result.drafts[PlatformKind.telegram]!.caption,
          'A locally grown flower.',
        );
      },
    );

    test('rewrite includes only the selected source and no images', () {
      for (final platform in PlatformKind.values) {
        final body = VlmPromptBuilder.buildRequestBody(
          model: textModel,
          request: VlmGenerationRequest(
            group: _photoGroup(),
            images: [],
            target: VlmGenerationTarget.singlePlatform,
            targetPlatform: platform,
            localeCode: 'ru',
          ),
          responseFormatMode: ResponseFormatMode.none,
        );
        final encoded = jsonEncode(body);
        expect(encoded, contains('Rewrite, refine or translate'));
        expect(encoded, isNot(contains('image_url')));
        for (final entry in _photoGroup().drafts.entries) {
          expect(encoded.contains(entry.value.caption), entry.key == platform);
        }
        expect(
          encoded.contains('Old Pin title'),
          platform == PlatformKind.pinterest,
        );
      }
      final body = VlmPromptBuilder.buildRequestBody(
        model: textModel,
        request: VlmGenerationRequest(
          group: PostGroup(id: 'text', drafts: _photoGroup().drafts),
          images: [],
        ),
        responseFormatMode: ResponseFormatMode.none,
      );
      expect(jsonEncode(body), contains('Old TG caption'));
      expect(jsonEncode(body), isNot(contains('Old IG caption')));
    });

    for (final (status, header, seconds) in [
      (429, '42', 42),
      (429, 'date', 60),
      (429, '0', 1),
      (429, '3600', 3600),
      (429, '99999', 86400),
      (429, '-10', null),
      (429, 'invalid', null),
      (402, null, null),
    ]) {
      test(
        'HTTP $status with Retry-After $header on probe and generation',
        () async {
          var calls = 0;
          handler = (request, _) async {
            calls++;
            request.response.statusCode = status;
            if (header != null) {
              request.response.headers.set(
                'Retry-After',
                header == 'date'
                    ? HttpDate.format(
                        DateTime.now().toUtc().add(const Duration(seconds: 60)),
                      )
                    : header,
              );
            }
            request.response.write(
              'private response body $routerKey $localKey',
            );
            await request.response.close();
          };
          final client = clientFor(
            VlmEndpointConfig(
              baseUrl: '$base',
              model: textModel,
              preset: AiProviderPreset.openRouter,
              apiKey: routerKey,
              localApiKey: localKey,
            ),
          );
          final check = await client.testConnection();
          expect(check.ok, isFalse);
          void checkMessage(String message) {
            expect(message, contains('HTTP $status'));
            if (status == 402) {
              expect(message, contains('credit balance exhausted'));
            }
            if (seconds != null) expect(message, contains('Retry after'));
            for (final value in ['private response', routerKey, localKey]) {
              expect(message, isNot(contains(value)));
            }
          }

          checkMessage(check.messageSafe);
          expect(check.metadata['statusCode'], '$status');
          expect(
            check.metadata['errorCode'],
            status == 429 ? 'rateLimited' : 'insufficientCredits',
          );
          if (header != 'date') {
            expect(check.metadata['retryAfterSeconds'], seconds?.toString());
          }
          try {
            await client.generateDrafts(textPost, CancelToken());
            fail('Expected an HTTP error');
          } on VlmException catch (error) {
            expect(
              error.code,
              status == 429
                  ? VlmErrorCode.rateLimited
                  : VlmErrorCode.insufficientCredits,
            );
            expect(error.statusCode, status);
            checkMessage(error.messageSafe);
            if (header == 'date') {
              expect(error.retryAfter?.inSeconds, inInclusiveRange(55, 60));
            } else {
              expect(error.retryAfter?.inSeconds, seconds);
            }
          }
          expect(calls, 2);
        },
      );
    }

    test(
      'redacts known Custom and local keys and OpenRouter patterns',
      () async {
        const echo = '$customKey/$localKey/$routerKey';
        final client = clientFor(
          VlmEndpointConfig(
            baseUrl: '$base/v1',
            model: echo,
            preset: AiProviderPreset.custom,
            apiKey: customKey,
            localApiKey: localKey,
          ),
        );
        handler = (request, body) async {
          expect(request.headers.value('Authorization'), 'Bearer $customKey');
          expect(body, isNot(contains(localKey)));
          expect(body, isNot(contains(customKey)));
          if (request.method == 'GET') {
            request.response.write('{"data":[{"id":"$echo"}]}');
          } else {
            request.response.statusCode = 404;
            request.response.write('private $echo');
          }
          await request.response.close();
        };
        final models = await client.listModels();
        expect(models.single, '[REDACTED]/[REDACTED]/[REDACTED]');
        await expectLater(
          client.generateDrafts(textPost, CancelToken()),
          throwsA(
            isA<VlmException>().having(
              (e) => e.toString(),
              'safe exception',
              allOf(
                contains('Select a VLM model'),
                isNot(contains('private')),
                isNot(contains(customKey)),
                isNot(contains(localKey)),
                isNot(contains(routerKey)),
              ),
            ),
          ),
        );
      },
    );

    test(
      'Custom vision sends frames directly and probes both root model paths',
      () async {
        final paths = <String>[];
        handler = (request, body) async {
          paths.add(request.uri.path);
          expect(request.headers.value('Authorization'), 'Bearer $customKey');
          if (request.uri.path == '/models') {
            request.response.statusCode = 404;
            await request.response.close();
          } else if (request.method == 'GET') {
            request.response.write('{"data":[{"id":"vision"}]}');
            await request.response.close();
          } else {
            expect(body, contains(base64Encode(_tinyJpeg)));
            await respond(
              request,
              '{"telegram_caption":"Visual"}',
              usage: 'unknown',
            );
          }
        };
        final client = clientFor(
          VlmEndpointConfig(
            baseUrl: '$base',
            preset: AiProviderPreset.custom,
            apiKey: customKey,
            model: 'vision',
            hybridEnabled: true,
            onHybridStep: (_, _) => fail('Vision models need no hybrid steps'),
          ),
        );
        expect(await client.listModels(), ['vision']);
        final result = await client.generateDrafts(
          VlmGenerationRequest(
            group: _photoGroup(),
            images: [_tinyJpeg],
            target: VlmGenerationTarget.singlePlatform,
            targetPlatform: PlatformKind.telegram,
          ),
          CancelToken(),
        );
        expect(result.usage!.usedHybridPipeline, isFalse);
        expect(result.usage!.totalTokens, 0);
        expect(paths, ['/models', '/v1/models', '/v1/chat/completions']);
      },
    );

    test(
      'provider failures cannot expose secrets before config resolution',
      () async {
        final client = OpenAiCompatibleVlmClient.dynamic(
          configProvider: () => throw const VlmException(
            VlmErrorCode.invalidConfig,
            '$customKey $routerKey $localKey',
          ),
        );
        addTearDown(client.dispose);
        final check = await client.testConnection();
        expect(check.ok, isFalse);
        expect(check.messageSafe, 'Could not load AI endpoint configuration');
        await expectLater(
          client.generateDrafts(textPost, CancelToken()),
          throwsA(
            isA<VlmException>().having(
              (e) => e.messageSafe,
              'safe',
              check.messageSafe,
            ),
          ),
        );
      },
    );

    group('hybrid', () {
      late HttpServer local;
      late String localUrl;
      late Future<void> Function(HttpRequest, String) localHandler;
      setUp(() async {
        local = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        localUrl = 'http://127.0.0.1:${local.port}';
        localHandler = (_, _) async => fail('Unexpected local request');
        local.listen((request) async {
          final body = await utf8.decoder.bind(request).join();
          await localHandler(request, body);
        });
      });
      tearDown(() async {
        await local.close(force: true);
      });

      OpenAiCompatibleVlmClient hybrid({
        AiProviderPreset preset = AiProviderPreset.custom,
        String? visionUrl,
        String? visionModel,
        void Function(int, int)? onStep,
      }) => clientFor(
        VlmEndpointConfig(
          baseUrl: '$base/v1',
          model: textModel,
          preset: preset,
          apiKey: preset == AiProviderPreset.custom ? customKey : routerKey,
          localApiKey: localKey,
          localBaseUrl: visionUrl ?? localUrl,
          localVisionModel: visionModel,
          supportsVision: false,
          hybridEnabled: true,
          onHybridStep: onStep,
        ),
      );

      for (final preset in [
        AiProviderPreset.custom,
        AiProviderPreset.openRouter,
      ]) {
        test(
          '$preset sends only a brief to the writer, including schema retries',
          () async {
            final events = <String>[];
            const brief = 'Warm orange light on a ridge.';
            final isRouter = preset == AiProviderPreset.openRouter;
            final client = hybrid(
              preset: preset,
              onStep: (step, total) => events.add('$step/$total'),
            );
            localHandler = (request, body) async {
              events.add('local');
              expect(request.uri.path, '/v1/chat/completions');
              expect(
                request.headers.value('Authorization'),
                'Bearer $localKey',
              );
              expect(request.headers.value('HTTP-Referer'), isNull);
              expect(request.headers.value('X-Title'), isNull);
              expect(body, contains(defaultLocalVisionModel));
              expect(body, contains('image_url'));
              expect(body, contains(base64Encode(_tinyJpeg)));
              expect(body, isNot(contains('board_autumn')));
              expect(body, isNot(contains('Fujifilm')));
              await respond(
                request,
                '<think>hidden</think><|channel>thought secret<channel|> $brief',
                usage: {
                  'prompt_tokens': 13,
                  'completion_tokens': 8,
                  if (isRouter) 'total_tokens': 24,
                },
              );
            };
            handler = (request, body) async {
              events.add('writer');
              expect(
                request.headers.value('Authorization'),
                'Bearer ${isRouter ? routerKey : customKey}',
              );
              expect(
                request.headers.value('HTTP-Referer'),
                isRouter ? 'https://finepost.app' : null,
              );
              expect(
                request.headers.value('X-Title'),
                isRouter ? 'FinePost' : null,
              );
              for (final value in [
                'image_url',
                'data:image',
                base64Encode(_tinyJpeg),
                'hidden',
                'secret',
                localKey,
              ]) {
                expect(body, isNot(contains(value)));
              }
              final decoded = jsonDecode(body) as Map;
              expect(decoded['model'], textModel);
              final messages = decoded['messages'] as List;
              expect((messages.last as Map)['content'], isA<String>());
              for (final value in [
                brief,
                '6 photos',
                'board_neon',
                'Fujifilm X-T5',
                'telegram_caption: use Russian',
                'instagram_caption',
                'pinterest_title',
              ]) {
                expect(body, contains(value));
              }
              if (events.length == 4) {
                request.response.statusCode = 422;
                await request.response.close();
                return;
              }
              await respond(
                request,
                jsonEncode({
                  'telegram_caption': 'Свет',
                  'instagram_caption': 'Light',
                  'instagram_hashtags': ['#ridge'],
                  'pinterest_title': 'Ridge',
                  'pinterest_description': 'Orange light',
                  'pinterest_hashtags': ['#sun'],
                  'suggested_board_id': 'board_neon',
                }),
                usage: {'total_tokens': 31},
              );
            };
            final result = await client.generateDrafts(
              photoPost,
              CancelToken(),
            );
            expect(events, ['1/2', 'local', '2/2', 'writer', 'writer']);
            expect(result.drafts.keys, unorderedEquals(PlatformKind.values));
            expect(
              result.drafts[PlatformKind.pinterest]!.boardId,
              'board_neon',
            );
            expect(result.hybridSceneBrief, brief);
            expect(result.usage!.usedHybridPipeline, isTrue);
            expect(result.usage!.localVisionTokens, isRouter ? 24 : 21);
            expect(result.usage!.providerPreset, preset);
            expect(result.usage!.totalTokens, 31);
            expect(result.usage!.modelUsed, textModel);
          },
        );
      }

      for (final step in [1, 2]) {
        test('cancel while Hybrid step $step is opening its POST', () async {
          final pending = _PendingHttp();
          final first = HttpClient();
          addTearDown(() => first.close(force: true));
          var calls = 0;
          localHandler = (request, body) async {
            expect(step, 2);
            expect(body, contains('image_url'));
            await respond(request, 'Forest.');
          };
          final token = CancelToken();
          final client = hybrid();
          await HttpOverrides.runZoned(() async {
            final job = expectLater(
              client.generateDrafts(photoPost, token),
              failsWith(VlmErrorCode.cancelled),
            );
            await pending.opening.future.timeout(const Duration(seconds: 3));
            token.cancel();
            await job;
            pending.release.complete(_LateRequest(pending.events));
            await Future<void>.delayed(Duration.zero);
            expect(pending.events, ['POST', 'closed', 'aborted']);
            expect(calls, step);
          }, createHttpClient: (_) => ++calls == step ? pending : first);
        });
      }

      test(
        'rejects unsafe vision routes or a blank model before any HTTP',
        () async {
          var calls = 0;
          await HttpOverrides.runZoned(
            () async {
              for (final client in [
                hybrid(visionUrl: 'https://127.0.0.1.example.org'),
                hybrid(visionUrl: 'https://example.org'),
                hybrid(visionUrl: 'ftp://127.0.0.1'),
                hybrid(visionUrl: '$localUrl?key=$localKey'),
                hybrid(visionModel: '   '),
                hybrid(visionModel: 'gemma4:31b-cloud'),
                hybrid(visionModel: 'qwen:CLOUD'),
                hybrid(visionModel: textModel),
              ]) {
                await expectLater(
                  client.generateDrafts(photoPost, CancelToken()),
                  failsWith(VlmErrorCode.invalidConfig),
                );
              }
            },
            createHttpClient: (_) {
              calls++;
              throw const SocketException('Unexpected network');
            },
          );
          expect(calls, 0);
        },
      );

      test('does not follow a redirect from vision to the writer', () async {
        localHandler = (request, _) async {
          request.response.statusCode = 307;
          request.response.headers.set('location', '$base/v1/chat/completions');
          await request.response.close();
        };
        await expectLater(
          hybrid().generateDrafts(photoPost, CancelToken()),
          failsWith(VlmErrorCode.httpError),
        );
      });

      test(
        'rejects empty, unfinished or image-bearing local descriptions',
        () async {
          for (final (text, code) in [
            ('<think>private</think>', VlmErrorCode.emptyResponse),
            ('<think>unfinished', VlmErrorCode.invalidResponse),
            ('data:image/jpeg;base64,abc', VlmErrorCode.invalidResponse),
            ('{"image_url":"unexpected"}', VlmErrorCode.invalidResponse),
          ]) {
            localHandler = (request, _) => respond(request, text);
            await expectLater(
              hybrid().generateDrafts(photoPost, CancelToken()),
              failsWith(code),
            );
          }
        },
      );

      test('caps and redacts the brief and retains video metadata', () async {
        final dir = await Directory.systemTemp.createTemp('finepost_hybrid_');
        addTearDown(() => dir.delete(recursive: true));
        final frame = await File(
          '${dir.path}/frame.jpg',
        ).writeAsBytes(_frameJpeg);
        final post = textPost.withMediaItems([
          MediaItem(
            id: 'v',
            sourcePath: 'clip.mp4',
            fileName: 'clip.mp4',
            kind: MediaKind.video,
            width: 1080,
            height: 1920,
            video: VideoMetadata(
              durationMs: 4500,
              hasAudio: true,
              keyframePaths: [frame.path],
            ),
          ),
        ]);
        localHandler = (request, body) async {
          expect(body, contains(base64Encode(_frameJpeg)));
          await respond(request, '$localKey ${"a" * 1500}');
        };
        handler = (request, body) async {
          expect(body, contains('4.5 seconds, vertical 9:16, audio present'));
          expect(body, isNot(contains(base64Encode(_frameJpeg))));
          expect(body, isNot(contains(frame.path)));
          expect(body, isNot(contains('image_url')));
          expect(body, isNot(contains(localKey)));
          expect(body, isNot(contains('a' * 1201)));
          await respond(
            request,
            '{"telegram_caption":"Clip",'
            '"instagram_caption":"Clip","pinterest_title":"Clip"}',
          );
        };
        final result = await hybrid().generateDrafts(post, CancelToken());
        expect(result.hybridSceneBrief, startsWith('[REDACTED]'));
        expect(result.hybridSceneBrief, hasLength(1200));
      });

      for (final step in [1, 2]) {
        test('cancels stalled step $step immediately', () async {
          final token = CancelToken();
          final started = Completer<void>();
          final events = <int>[];
          localHandler = (request, _) async {
            if (step == 1) {
              started.complete();
              return;
            }
            await respond(request, 'Pine forest.');
          };
          handler = (request, _) async {
            expect(step, 2);
            started.complete();
          };
          final client = hybrid(onStep: (current, _) => events.add(current));
          final job = client.generateDrafts(photoPost, token);
          await started.future.timeout(const Duration(seconds: 3));
          token.cancel();
          await expectLater(
            job.timeout(const Duration(seconds: 2)),
            failsWith(VlmErrorCode.cancelled),
          );
          expect(events, step == 1 ? [1] : [1, 2]);
        });

        test('cancellation at step $step prevents its HTTP call', () async {
          final token = CancelToken();
          if (step == 2) {
            localHandler = (request, _) => respond(request, 'Pine forest.');
          }
          final client = hybrid(
            onStep: (current, _) {
              if (current == step) token.cancel();
            },
          );
          await expectLater(
            client.generateDrafts(photoPost, token),
            failsWith(VlmErrorCode.cancelled),
          );
        });
      }
    });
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
