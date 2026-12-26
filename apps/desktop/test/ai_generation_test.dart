import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:finepost_ai_client/finepost_ai_client.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_media_core/finepost_media_core.dart';
import 'package:finepost_storage/finepost_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'studio_shell_test.dart' show keyed, mount, tap;

const _tinyJpeg = <int>[0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46];

final class _FakePrepMediaCore implements MediaCoreClient {
  final List<String> preparedPaths = <String>[];
  final List<int> requestedMaxEdges = <int>[];

  @override
  bool get isNativeAvailable => true;

  @override
  String get engineVersion => 'fake-vlm-prep';

  @override
  Future<List<int>> prepareVlmImage(
    String sourcePath, {
    int maxEdge = 768,
    int jpegQuality = 82,
  }) async {
    preparedPaths.add(sourcePath);
    requestedMaxEdges.add(maxEdge);
    return _tinyJpeg;
  }

  @override
  Future<List<MediaProbeResult>> importBatch(
    MediaImportRequest request, {
    CancelToken? cancelToken,
    void Function(int done, int total)? onProgress,
  }) async => <MediaProbeResult>[
    for (var i = 0; i < request.sourcePaths.length; i++)
      MediaProbeResult(
        sourcePath: request.sourcePaths[i],
        fileName: p.basename(request.sourcePaths[i]),
        width: 2400,
        height: 1600,
        capturedAt: DateTime(2026, 11, 10, 17, i),
        exif: const ExifSummary(
          cameraModel: 'Fujifilm X-T5',
          lensModel: '35mm f/1.4',
          focalLengthMm: 35,
          aperture: 1.4,
          iso: 160,
          hasGps: true,
        ),
        embedding: const <double>[1.0, 0.0, 0.0, 0.0],
      ),
  ];

  @override
  Future<List<double>?> computeEmbedding(
    String sourcePath, {
    String? siglipModelPath,
  }) async => const <double>[1.0, 0.0, 0.0, 0.0];

  @override
  Future<MediaExportResult> exportForPlatform(MediaExportRequest request) {
    throw UnimplementedError();
  }

  @override
  Future<SiglipModelStatus> getSiglipStatus() async => const SiglipModelStatus(
    state: SiglipModelState.notDownloaded,
    modelId: 'siglip-test',
  );

  @override
  Future<SiglipModelStatus> downloadSiglipModel({
    CancelToken? cancelToken,
    void Function(int downloaded, int? total)? onProgress,
  }) async => getSiglipStatus();

  @override
  void dispose() {}
}

(int, int)? _readJpegDimensions(List<int> bytes) {
  if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) return null;
  var i = 2;
  while (i + 9 < bytes.length) {
    if (bytes[i] != 0xFF) {
      i++;
      continue;
    }
    final marker = bytes[i + 1];
    if (marker == 0xD9 || marker == 0xDA) break;
    if (marker == 0x00 ||
        marker == 0x01 ||
        (marker >= 0xD0 && marker <= 0xD8)) {
      i += 2;
      continue;
    }
    final length = (bytes[i + 2] << 8) | bytes[i + 3];
    if (length < 2 || i + 2 + length > bytes.length) break;
    final isSof =
        (marker >= 0xC0 && marker <= 0xC3) ||
        (marker >= 0xC5 && marker <= 0xC7) ||
        (marker >= 0xC9 && marker <= 0xCB) ||
        (marker >= 0xCD && marker <= 0xCF);
    if (isSof && i + 9 < bytes.length) {
      final height = (bytes[i + 5] << 8) | bytes[i + 6];
      final width = (bytes[i + 7] << 8) | bytes[i + 8];
      return (width, height);
    }
    i += 2 + length;
  }
  return null;
}

final class _ControlledVlmClient implements VlmClient {
  late Future<VlmGenerationResult> Function(
    VlmGenerationRequest request,
    CancelToken cancelToken,
  )
  onGenerate;

  @override
  Future<List<String>> listModels() async => const <String>['gemma4:e4b'];

  @override
  Future<ConnectionCheckResult> testConnection() async =>
      ConnectionCheckResult(ok: true, messageSafe: 'Connected');

  @override
  Future<VlmGenerationResult> generateDrafts(
    VlmGenerationRequest request,
    CancelToken cancelToken,
  ) => onGenerate(request, cancelToken);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides? previousHttpOverrides;
  setUpAll(() async {
    previousHttpOverrides = HttpOverrides.current;
    // Re-enable real loopback HttpClient for the local mock VLM HttpServer.
    HttpOverrides.global = null;
    final fonts = File(
      Platform.resolvedExecutable,
    ).uri.resolve('../../material_fonts/');
    final loader = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      final file = File.fromUri(fonts.resolve('Roboto-$weight.ttf'));
      loader.addFont(
        file.readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
      );
    }
    await loader.load();
  });
  tearDownAll(() {
    HttpOverrides.global = previousHttpOverrides;
  });

  group('Stage 4 end-to-end VLM pipeline', () {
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

    test(
      'selects up to 4 representative frames <=768px, persists AI drafts, and supports targeted regeneration',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('fp_ai_e2e_');
        addTearDown(() => tempDir.delete(recursive: true));
        final paths = <String>[];
        for (var i = 0; i < 6; i++) {
          final filePath = p.normalize(p.join(tempDir.path, 'frame_$i.jpg'));
          await File(filePath).writeAsBytes(_tinyJpeg);
          paths.add(filePath);
        }

        final seenPayloads = <Map<String, Object?>>[];
        handler = (request, body) async {
          final payload = jsonDecode(body) as Map<String, Object?>;
          seenPayloads.add(payload);
          final schema =
              ((payload['response_format']
                          as Map<String, Object?>)['json_schema']
                      as Map<String, Object?>)['schema']
                  as Map<String, Object?>;
          final required = (schema['required'] as List<Object?>).cast<String>();

          final Map<String, Object?> reply;
          if (required.contains('telegram_caption') &&
              required.contains('instagram_caption')) {
            reply = <String, Object?>{
              'telegram_caption': 'Full TG draft from local VLM.',
              'instagram_caption': 'Full IG draft from local VLM.',
              'instagram_hashtags': <String>['#golden', '#ridge'],
              'pinterest_title': 'Golden Ridge Sunset',
              'pinterest_description': 'Warm sunset across the pine trail.',
              'pinterest_hashtags': <String>['#autumn', '#pine'],
              'suggested_board_id': 'board_neon',
            };
          } else if (required.contains('instagram_caption')) {
            reply = <String, Object?>{
              'instagram_caption': 'Regenerated IG caption only.',
              'instagram_hashtags': <String>['#regenerated', '#igonly'],
            };
          } else {
            reply = <String, Object?>{
              'pinterest_hashtags': <String>['#newpin1', '#newpin2'],
            };
          }

          request.response.write(
            jsonEncode(<String, Object?>{
              'model': 'gemma4:e4b',
              'choices': <Object?>[
                <String, Object?>{
                  'message': <String, Object?>{'content': jsonEncode(reply)},
                },
              ],
            }),
          );
          await request.response.close();
        };

        final repo = SqliteWorkspaceRepository.inMemory();
        addTearDown(repo.close);
        await repo.saveCachedBoards(StudioViewModel.defaultBoards);
        final mediaCore = _FakePrepMediaCore();
        final vlmClient = OpenAiCompatibleVlmClient(
          baseUrl: '$base/v1',
          model: 'gemma4:e4b',
        );
        addTearDown(vlmClient.dispose);

        final vm = StudioViewModel(
          repository: repo,
          mediaCore: mediaCore,
          vlmClient: vlmClient,
          loadDemoData: false,
        );
        addTearDown(vm.dispose);
        await vm.hydrate();

        await vm.importPaths(paths);
        expect(vm.groups, hasLength(1));
        expect(vm.activeGroup.mediaIds, hasLength(6));
        vm
          ..setIncludeExifInAi(true)
          ..setContextHint('Sunset hike');

        // 1. Full generation: picks 4 representative frames out of 6.
        await vm.generateAiCaptions();
        await vm.flushPersistence();

        expect(mediaCore.preparedPaths, [
          paths[0],
          paths[1],
          paths[3],
          paths[5],
        ]);
        expect(mediaCore.requestedMaxEdges, everyElement(768));

        final g = vm.activeGroup;
        expect(
          g.drafts[PlatformKind.telegram]!.caption,
          'Full TG draft from local VLM.',
        );
        expect(
          g.drafts[PlatformKind.instagram]!.caption,
          'Full IG draft from local VLM.',
        );
        expect(g.drafts[PlatformKind.instagram]!.hashtags, [
          '#golden',
          '#ridge',
        ]);
        expect(g.drafts[PlatformKind.pinterest]!.title, 'Golden Ridge Sunset');
        expect(g.drafts[PlatformKind.pinterest]!.hashtags, [
          '#autumn',
          '#pine',
        ]);
        expect(g.drafts[PlatformKind.pinterest]!.boardId, 'board_neon');

        final persisted = (await repo.loadGroups()).single;
        expect(persisted.drafts[PlatformKind.pinterest]!.hashtags, [
          '#autumn',
          '#pine',
        ]);
        expect(persisted.drafts[PlatformKind.pinterest]!.boardId, 'board_neon');

        // 2. Single-platform regeneration (Instagram only): TG & Pinterest intact.
        await vm.regeneratePlatformDraft(PlatformKind.instagram);
        expect(
          vm.activeGroup.drafts[PlatformKind.telegram]!.caption,
          'Full TG draft from local VLM.',
        );
        expect(
          vm.activeGroup.drafts[PlatformKind.instagram]!.caption,
          'Regenerated IG caption only.',
        );
        expect(vm.activeGroup.drafts[PlatformKind.instagram]!.hashtags, [
          '#regenerated',
          '#igonly',
        ]);
        expect(
          vm.activeGroup.drafts[PlatformKind.pinterest]!.title,
          'Golden Ridge Sunset',
        );
        expect(vm.latestNotice?.kind, StudioNoticeKind.aiPlatformUpdated);

        // 3. Hashtags-only regeneration (Pinterest): title/desc/board intact!
        await vm.regenerateHashtags(PlatformKind.pinterest);
        final pin = vm.activeGroup.drafts[PlatformKind.pinterest]!;
        expect(pin.title, 'Golden Ridge Sunset');
        expect(pin.caption, 'Warm sunset across the pine trail.');
        expect(pin.boardId, 'board_neon');
        expect(pin.hashtags, ['#newpin1', '#newpin2']);
        expect(vm.latestNotice?.kind, StudioNoticeKind.aiHashtagsUpdated);
        expect(seenPayloads, hasLength(3));
      },
    );

    test(
      'switching active group mid-generation applies AI result only to original group',
      () async {
        final started = Completer<void>();
        final release = Completer<void>();
        handler = (request, _) async {
          started.complete();
          await release.future;
          request.response.write(
            jsonEncode(<String, Object?>{
              'choices': <Object?>[
                <String, Object?>{
                  'message': <String, Object?>{
                    'content': jsonEncode(<String, Object?>{
                      'telegram_caption': 'Applied strictly to Group 1',
                      'instagram_caption': 'IG Group 1',
                      'instagram_hashtags': <String>['#g1'],
                      'pinterest_title': 'Pin Group 1',
                      'pinterest_description': 'Pin desc 1',
                      'pinterest_hashtags': <String>['#p1'],
                      'suggested_board_id': 'board_autumn',
                    }),
                  },
                },
              ],
            }),
          );
          await request.response.close();
        };

        final vlmClient = OpenAiCompatibleVlmClient(
          baseUrl: '$base/v1',
          model: 'gemma4:e4b',
        );
        addTearDown(vlmClient.dispose);

        final vm = StudioViewModel(
          vlmClient: vlmClient,
          demoAssetLoader: (_) async => _tinyJpeg,
        );
        addTearDown(vm.dispose);

        final g2Before = vm.groups[1].drafts[PlatformKind.telegram]!.caption;
        final future = vm.generateAiCaptions();
        await started.future;

        vm.selectGroup('g2');
        expect(vm.activeGroup.id, 'g2');

        release.complete();
        await future;

        expect(
          vm.groups
              .singleWhere((g) => g.id == 'g1')
              .drafts[PlatformKind.telegram]!
              .caption,
          'Applied strictly to Group 1',
        );
        expect(
          vm.groups
              .singleWhere((g) => g.id == 'g2')
              .drafts[PlatformKind.telegram]!
              .caption,
          g2Before,
        );
      },
    );

    test(
      'preserves concurrent manual edits, cancels on endpoint change, and omits demo boards in real workspace',
      () async {
        final started = Completer<void>();
        final release = Completer<void>();
        String? capturedPrompt;
        handler = (request, body) async {
          final parsed = jsonDecode(body) as Map<String, Object?>;
          final parts =
              ((parsed['messages'] as List<Object?>)[1]
                      as Map<String, Object?>)['content']
                  as List<Object?>;
          capturedPrompt =
              (parts.last as Map<String, Object?>)['text'] as String;
          if (!started.isCompleted) started.complete();
          await release.future;
          request.response.write(
            jsonEncode(<String, Object?>{
              'choices': <Object?>[
                <String, Object?>{
                  'message': <String, Object?>{
                    'content': jsonEncode(<String, Object?>{
                      'telegram_caption': 'AI Telegram update',
                      'instagram_caption': 'AI Instagram should NOT overwrite',
                      'instagram_hashtags': <String>['#aitag'],
                      'pinterest_title': 'AI Pin Title',
                      'pinterest_description': 'AI Pin Desc',
                      'pinterest_hashtags': <String>['#pinai'],
                      'suggested_board_id': 'board_neon',
                    }),
                  },
                },
              ],
            }),
          );
          await request.response.close();
        };

        final tempDir = await Directory.systemTemp.createTemp('fp_ai_guard_');
        addTearDown(() => tempDir.delete(recursive: true));
        final filePath = p.normalize(p.join(tempDir.path, 'real.jpg'));
        await File(filePath).writeAsBytes(_tinyJpeg);

        final repo = SqliteWorkspaceRepository.inMemory();
        addTearDown(repo.close);
        final vlmClient = OpenAiCompatibleVlmClient(
          baseUrl: '$base/v1',
          model: 'gemma4:e4b',
        );
        addTearDown(vlmClient.dispose);

        final vm = StudioViewModel(
          repository: repo,
          mediaCore: _FakePrepMediaCore(),
          vlmClient: vlmClient,
          loadDemoData: false,
        );
        addTearDown(vm.dispose);
        await vm.hydrate();
        await vm.importPaths(<String>[filePath]);

        // Start AI generation, then manually edit Instagram caption while AI is in flight.
        final future = vm.generateAiCaptions();
        await started.future;
        vm.updateDraftCaption(PlatformKind.instagram, 'Manual user IG edit');
        release.complete();
        await future;

        // Real workspace with empty cached_boards must NOT send fictional demo boards.
        expect(capturedPrompt, isNotNull);
        expect(capturedPrompt, isNot(contains('board_neon')));
        expect(capturedPrompt, isNot(contains('board_autumn')));

        // Manual IG edit is preserved while untouched TG/Pinterest/hashtags update.
        expect(
          vm.activeGroup.drafts[PlatformKind.instagram]!.caption,
          'Manual user IG edit',
        );
        expect(vm.activeGroup.drafts[PlatformKind.instagram]!.hashtags, [
          '#aitag',
        ]);
        expect(
          vm.activeGroup.drafts[PlatformKind.telegram]!.caption,
          'AI Telegram update',
        );

        // Changing AI endpoint mid-flight cancels the active generation immediately.
        final secondStarted = Completer<void>();
        final secondHold = Completer<void>();
        addTearDown(() {
          if (!secondHold.isCompleted) secondHold.complete();
        });
        handler = (request, _) async {
          if (!secondStarted.isCompleted) secondStarted.complete();
          await secondHold.future;
        };
        final second = vm.generateAiCaptions();
        await secondStarted.future;
        expect(vm.aiLoading, isTrue);
        vm.setAiBaseUrl('http://127.0.0.1:19999/v1');
        await second;
        expect(vm.aiLoading, isFalse);
        expect(vm.latestNotice?.kind, StudioNoticeKind.aiCancelled);
      },
    );

    test(
      'native Rust media_core prepares real photo and demo PNG <=768px in memory and streams to mock VLM',
      () async {
        final native = NativeMediaCoreClient.open();
        addTearDown(native.dispose);
        expect(
          native.isNativeAvailable,
          isTrue,
          reason: 'Expected compiled native/media_core library to be loadable',
        );
        final tempDir = await Directory.systemTemp.createTemp('fp_native_vlm_');
        addTearDown(() => tempDir.delete(recursive: true));
        final demoSource = File(
          p.join(Directory.current.path, 'assets', 'demo', 'autumn1.png'),
        );
        final copied = File(p.join(tempDir.path, 'autumn1.png'));
        await copied.writeAsBytes(await demoSource.readAsBytes());

        List<int>? receivedImageBytes;
        handler = (request, body) async {
          final parsed = jsonDecode(body) as Map<String, Object?>;
          final parts =
              ((parsed['messages'] as List<Object?>)[1]
                      as Map<String, Object?>)['content']
                  as List<Object?>;
          final dataUrl =
              ((parts[0] as Map<String, Object?>)['image_url']
                      as Map<String, Object?>)['url']
                  as String;
          expect(dataUrl, startsWith('data:image/jpeg;base64,'));
          receivedImageBytes = base64Decode(
            dataUrl.substring('data:image/jpeg;base64,'.length),
          );
          request.response.write(
            '{"choices":[{"message":{"content":"{\\"telegram_caption\\":\\"Native FFI ok\\"}"}}]}',
          );
          await request.response.close();
        };

        final vlmClient = OpenAiCompatibleVlmClient(
          baseUrl: '$base/v1',
          model: 'gemma4:e4b',
        );
        addTearDown(vlmClient.dispose);

        final vm = StudioViewModel(
          mediaCore: native,
          vlmClient: vlmClient,
          thumbnailCacheDir: p.join(tempDir.path, 'thumbs'),
          loadDemoData: false,
        );
        addTearDown(vm.dispose);

        await vm.importPaths(<String>[copied.path]);
        await vm.regeneratePlatformDraft(PlatformKind.telegram);

        expect(receivedImageBytes, isNotNull);
        final dims = _readJpegDimensions(receivedImageBytes!);
        expect(dims, isNotNull);
        expect(dims!.$1, lessThanOrEqualTo(768));
        expect(dims.$2, lessThanOrEqualTo(768));
        expect(
          vm.activeGroup.drafts[PlatformKind.telegram]!.caption,
          'Native FFI ok',
        );

        // Also verify 800x600 demo asset is resized <=768px JPEG via native media_core.
        receivedImageBytes = null;
        final demoVm = StudioViewModel(
          mediaCore: native,
          vlmClient: vlmClient,
          demoAssetLoader: (_) => demoSource.readAsBytes(),
        );
        addTearDown(demoVm.dispose);
        await demoVm.regeneratePlatformDraft(PlatformKind.telegram);
        expect(receivedImageBytes, isNotNull);
        final demoDims = _readJpegDimensions(receivedImageBytes!);
        expect(demoDims, isNotNull);
        expect(demoDims!.$1, lessThanOrEqualTo(768));
        expect(demoDims.$2, lessThanOrEqualTo(768));
      },
    );

    testWidgets(
      'Studio UI supports progress banner, Cancel button, Escape cancel, error banner, and targeted regen',
      (tester) async {
        final vlmClient = _ControlledVlmClient();
        const secretKey = 'sk-secret-do-not-leak-ui';

        Future<VlmGenerationResult> hangUntilCancelled(
          VlmGenerationRequest _,
          CancelToken cancelToken,
        ) async {
          await cancelToken.onCancel;
          throw const VlmException(
            VlmErrorCode.cancelled,
            'Generation cancelled',
          );
        }

        vlmClient.onGenerate = hangUntilCancelled;

        final vm = StudioViewModel(
          vlmClient: vlmClient,
          demoAssetLoader: (_) async => _tinyJpeg,
        );
        addTearDown(vm.dispose);

        await mount(tester, viewModel: vm, size: const Size(1280, 800));

        // 1. Start generation -> shows progress banner + Cancel button.
        final genBtn = keyed('btn_generate_ai');
        await tester.ensureVisible(genBtn);
        await tester.pumpAndSettle();
        await tester.tap(genBtn);
        await tester.pump();

        expect(vm.aiLoading, isTrue);
        expect(keyed('ai_progress_banner'), findsOneWidget);
        expect(keyed('btn_cancel_ai'), findsOneWidget);

        // Cancel via UI button.
        await tester.tap(keyed('btn_cancel_ai'));
        await tester.pumpAndSettle();

        expect(vm.aiLoading, isFalse);
        expect(keyed('ai_progress_banner'), findsNothing);
        expect(vm.latestNotice?.kind, StudioNoticeKind.aiCancelled);

        // 2. Error banner shows sanitized error and can be dismissed.
        vlmClient.onGenerate = (_, _) async => throw VlmException(
          VlmErrorCode.httpError,
          SecretSanitizer.redact(
            'AI server returned HTTP 500 ($secretKey)',
            knownSecrets: const <String>[secretKey],
          ),
          statusCode: 500,
        );
        await tester.tap(genBtn);
        await tester.pumpAndSettle();

        expect(keyed('ai_error_banner'), findsOneWidget);
        expect(find.textContaining('500'), findsWidgets);
        expect(find.textContaining(secretKey), findsNothing);
        await tap(tester, keyed('btn_dismiss_ai_error'));
        expect(keyed('ai_error_banner'), findsNothing);

        // 3. Switch to Pinterest tab, verify targeted regen + hashtags field + live preview.
        VlmGenerationRequest? lastRequest;
        vlmClient.onGenerate = (request, _) async {
          lastRequest = request;
          return VlmGenerationResult(
            drafts: <PlatformKind, PlatformDraft>{
              PlatformKind.pinterest: PlatformDraft(
                platform: PlatformKind.pinterest,
                hashtags: const <String>['#autumnpin', '#fineart'],
              ),
            },
          );
        };
        await tap(
          tester,
          find.descendant(
            of: keyed('channel_switcher_editor'),
            matching: find.text('Pinterest'),
          ),
        );
        expect(keyed('btn_regen_platform'), findsOneWidget);
        expect(keyed('btn_regen_hashtags'), findsOneWidget);
        expect(keyed('input_pin_hashtags'), findsOneWidget);

        await tap(tester, keyed('btn_regen_hashtags'));
        expect(lastRequest?.target, VlmGenerationTarget.hashtagsOnly);
        expect(lastRequest?.targetPlatform, PlatformKind.pinterest);
        expect(vm.activeGroup.drafts[PlatformKind.pinterest]!.hashtags, [
          '#autumnpin',
          '#fineart',
        ]);
        expect(find.text('#autumnpin #fineart'), findsWidgets);

        // 4. Switch to Telegram tab: hashtags-only button is hidden (not applicable).
        await tap(
          tester,
          find.descendant(
            of: keyed('channel_switcher_editor'),
            matching: find.text('Telegram'),
          ),
        );
        expect(keyed('btn_regen_platform'), findsOneWidget);
        expect(keyed('btn_regen_hashtags'), findsNothing);

        // 5. Escape cancels an active generation when no text input is focused.
        vlmClient.onGenerate = hangUntilCancelled;
        await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
        await tester.pump();
        expect(vm.aiLoading, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(vm.aiLoading, isFalse);
        expect(vm.latestNotice?.kind, StudioNoticeKind.aiCancelled);
      },
    );

    testWidgets(
      'AI progress and error banners + Pinterest regen controls fit Russian 1.5x at 960x700',
      (tester) async {
        final vlmClient = _ControlledVlmClient()
          ..onGenerate = (_, cancelToken) async {
            await cancelToken.onCancel;
            throw const VlmException(
              VlmErrorCode.cancelled,
              'Generation cancelled',
            );
          };

        final vm = StudioViewModel(
          initialSettings: const AppSettings(localeCode: 'ru'),
          vlmClient: vlmClient,
          demoAssetLoader: (_) async => _tinyJpeg,
        );
        addTearDown(vm.dispose);

        await mount(
          tester,
          size: const Size(960, 700),
          locale: const Locale('ru'),
          scaled: true,
          viewModel: vm,
        );
        await tap(
          tester,
          find.descendant(
            of: keyed('channel_switcher_editor'),
            matching: find.text('Pinterest'),
          ),
        );
        final genBtn = keyed('btn_generate_ai');
        await tester.ensureVisible(genBtn);
        await tester.pumpAndSettle();
        await tester.tap(genBtn);
        await tester.pump();
        expect(keyed('ai_progress_banner'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(keyed('btn_cancel_ai'));
        await tester.pumpAndSettle();

        vlmClient.onGenerate = (_, _) async => throw const VlmException(
          VlmErrorCode.httpError,
          'AI server returned HTTP 503',
          statusCode: 503,
        );
        await tester.tap(genBtn);
        await tester.pumpAndSettle();
        expect(keyed('ai_error_banner'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
