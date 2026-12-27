import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_platforms/finepost_platforms.dart';
import 'package:finepost_storage/finepost_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'studio_shell_test.dart' show keyed, mount, tap;

const _tg = PlatformKind.telegram;
const _ig = PlatformKind.instagram;
const _pin = PlatformKind.pinterest;
const _deadline = Duration(seconds: 5);

// A complete 16x16 JPEG with no EXIF, suitable for the native-free upload path.
final _jpeg = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8U'
  'HRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgN'
  'DRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIy'
  'MjIyMjIyMjIyMjIyMjL/wAARCAAQABADASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAA'
  'AAAAb/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFAEBAAAAAAAAAAAAAAAAAAAABv/EABQRAQ'
  'AAAAAAAAAAAAAAAAAAAAD/2gAMAwEAAhEDEQA/AIoAaD3/2Q==',
);

Future<Directory> _temporaryDirectory() async {
  final dir = await Directory.systemTemp.createTemp('finepost_stage5_');
  addTearDown(() => dir.delete(recursive: true));
  return dir;
}

Future<StudioViewModel> _workspace(
  SqliteWorkspaceRepository repo, {
  File? photo,
  List<PlatformPublisher> publishers = const [],
  PinterestBoardCatalog? catalog,
  InMemorySecretVault? vault,
}) async {
  await repo.replaceWorkspace(
    mediaItems: [
      MediaItem(
        id: 'photo',
        sourcePath: photo?.path ?? 'frame.jpg',
        sha256: sha256.convert(_jpeg).toString(),
        fileName: 'frame.jpg',
        width: 16,
        height: 16,
        fileSizeBytes: photo?.lengthSync() ?? 51 * 1024 * 1024,
      ),
    ],
    groups: [
      PostGroup(
        id: 'group',
        title: 'Forest',
        mediaIds: const ['photo'],
        coverMediaId: 'photo',
        tgAttachOriginals: true,
        stripGps: false,
        drafts: {
          for (final kind in PlatformKind.values)
            kind: PlatformDraft(
              platform: kind,
              enabled: true,
              caption: 'Forest at dawn',
              title: 'Forest',
              boardId: kind == _pin ? 'board_minimal' : null,
            ),
        },
      ),
    ],
  );
  final vm = StudioViewModel(
    loadDemoData: false,
    repository: repo,
    secretVault: vault ?? InMemorySecretVault(),
    publishEngine: PublishEngine(
      publishers: {for (final p in publishers) p.kind: p},
    ),
    pinterestBoardCatalog: catalog,
  );
  addTearDown(vm.dispose);
  await vm.hydrate();
  return vm;
}

TelegramPublisher _telegram(Uri base) => TelegramPublisher(
  config: TelegramPublisherConfig(
    botToken: randomHexToken(16),
    channelId: '-100123',
    discussionGroupId: '-100456',
  ),
  apiBase: base,
  forwardPollTimeout: const Duration(milliseconds: 500),
  forwardPollInterval: const Duration(seconds: 1),
);

Future<HttpServer> _server() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  return server;
}

Uri _base(HttpServer server) => Uri.http('127.0.0.1:${server.port}', '/');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides? previous;
  setUpAll(() async {
    previous = HttpOverrides.current;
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
    HttpOverrides.global = previous;
  });

  test(
    'live partial retry preserves confirmed posts, cleans R2 and updates one history row',
    () async {
      final dir = await _temporaryDirectory();
      final photo = await File.fromUri(
        dir.uri.resolve('frame.jpg'),
      ).writeAsBytes(_jpeg);
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      final vault = InMemorySecretVault();
      final server = await _server();
      final base = _base(server);
      final now = DateTime.utc(2026, 1, 1);
      final igAccess = randomHexToken(16);
      final pinAccess = randomHexToken(16);
      final pinRefresh = randomHexToken(16);
      final telegramCalls = <String>[];
      final pinterestCalls = <String>[];
      final instagramCalls = <String>[];
      final uploads = <String>[];
      final deletes = <String>[];
      final polling = Completer<void>();
      var retry = false;
      const board = PinterestBoard(id: 'board_minimal', name: 'Morning light');
      server.listen((request) async {
        final path = request.uri.path;
        final route = '${request.method} $path';
        final bytes = await request.fold<List<int>>(
          [],
          (all, chunk) => all..addAll(chunk),
        );
        Object body;
        if (path.startsWith('/bot')) {
          final method = request.uri.pathSegments.last;
          telegramCalls.add(method);
          Object result = {
            'message_id': 42,
            'chat': {'id': -100123},
          };
          if (method == 'getUpdates') {
            if (!polling.isCompleted) polling.complete();
            result = [
              if (retry && !request.uri.queryParameters.containsKey('offset'))
                {
                  'update_id': 7,
                  'message': {
                    'message_id': 107,
                    'chat': {'id': -100456},
                    'is_automatic_forward': true,
                    'forward_origin': {
                      'type': 'channel',
                      'chat': {'id': -100123},
                      'message_id': 42,
                    },
                  },
                },
            ];
          } else {
            expect(latin1.decode(bytes), contains(latin1.decode(_jpeg)));
            if (method == 'sendDocument') {
              expect(latin1.decode(bytes), contains('{"message_id":107}'));
            }
          }
          body = {'ok': true, 'result': result};
        } else if (path.startsWith('/bucket/')) {
          if (request.method == 'PUT') {
            expect(bytes, _jpeg);
            uploads.add(path);
          } else {
            expect(request.method, 'DELETE');
            deletes.add(path);
          }
          body = {};
        } else if (path.startsWith('/v5/')) {
          pinterestCalls.add(route);
          if (path != '/v5/oauth/token') {
            expect(
              request.headers.value('authorization') == 'Bearer $pinAccess',
              isTrue,
            );
          }
          body = switch (route) {
            'POST /v5/oauth/token' => {
              'access_token': pinAccess,
              'refresh_token': pinRefresh,
              'expires_in': 86400,
            },
            'GET /v5/boards' => {
              'items': [
                {'id': board.id, 'name': board.name},
              ],
            },
            'POST /v5/pins' => {'id': 'pin1'},
            _ => fail('Unexpected Pinterest route'),
          };
          if (path == '/v5/pins') {
            final pin = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
            expect(pin['board_id'], board.id);
            expect(
              (pin['media_source'] as Map<String, dynamic>)['data'],
              base64Encode(_jpeg),
            );
          }
        } else {
          instagramCalls.add(route);
          if (path != '/refresh_access_token') {
            expect(
              request.headers.value('authorization') == 'Bearer $igAccess',
              isTrue,
            );
          }
          body = switch (route) {
            'GET /refresh_access_token' => {
              'access_token': igAccess,
              'expires_in': 5184000,
            },
            'GET /graph/me' => {'id': '42'},
            'POST /graph/42/media' => {'id': 'container'},
            'GET /graph/container' => {
              'status_code': retry ? 'FINISHED' : 'ERROR',
            },
            'POST /graph/42/media_publish' => {'id': 'ig1'},
            'GET /graph/ig1' => {
              'permalink': 'https://www.instagram.com/p/ig1/',
            },
            _ => fail('Unexpected Instagram route'),
          };
        }
        request.response.write(jsonEncode(body));
        await request.response.close();
      });
      late final StudioViewModel vm;
      final instagram = InstagramPublisher.dynamic(
        configProvider: () async => InstagramPublisherConfig(
          userId: '42',
          accessToken:
              await vault.read(SecretKeys.instagramAccessToken) ??
              randomHexToken(16),
          tokenExpiresAt:
              DateTime.tryParse(vm.settings.instagramSessionExpiresAt) ?? now,
        ),
        apiBase: base.resolve('graph'),
        refreshApiBase: base,
        clock: () => now,
        onTokenRefreshed: (token, expiry) =>
            vm.handleInstagramTokenRefreshed(token, expiry),
        stagingProviderFactory: () => CloudflareR2Staging(
          config: CloudflareR2Config(
            accountId: 'local',
            bucketName: 'bucket',
            publicBaseUrl: 'https://staging.invalid',
            accessKeyId: randomHexToken(16),
            secretAccessKey: randomHexToken(16),
          ),
          endpointBuilder: (_, bucket, key) => base.resolve('$bucket/$key'),
        ),
      );
      final pinterest = PinterestPublisher.dynamic(
        configProvider: () async => PinterestPublisherConfig(
          appId: '123',
          appSecret: randomHexToken(16),
          accessToken: await vault.read(SecretKeys.pinterestAccessToken) ?? '',
          refreshToken:
              await vault.read(SecretKeys.pinterestRefreshToken) ??
              randomHexToken(16),
          tokenExpiresAt: DateTime.tryParse(
            vm.settings.pinterestSessionExpiresAt,
          ),
        ),
        liveApiBase: base.resolve('v5'),
        sandboxApiBase: base.resolve('v5'),
        clock: () => now,
        onTokenRefreshed: ({required accessToken, refreshToken, expiresAt}) =>
            vm.handlePinterestTokenRefreshed(
              accessToken: accessToken,
              refreshToken: refreshToken,
              expiresAt: expiresAt,
            ),
      );
      vm = await _workspace(
        repo,
        photo: photo,
        vault: vault,
        publishers: [_telegram(base), instagram, pinterest],
        catalog: pinterest,
      );
      expect(await vm.syncPinterestBoards(), isTrue);
      await vm.flushPersistence();
      expect(vm.boards, [board]);
      expect(await repo.loadCachedBoards(), [board]);
      final first = vm.publishActiveGroup();
      await polling.future.timeout(_deadline);
      await vm.flushPersistence();
      final pending = (await repo.loadPublishHistory()).single.targets[_tg]!;
      expect(pending.remotePostId, '42');
      expect(pending.status, PublishTargetStatus.postActions);
      await first.timeout(_deadline);
      await vm.flushPersistence();
      final partial = (await repo.loadPublishHistory()).single;
      expect(partial.targets[_tg]!.status, PublishTargetStatus.partialFailed);
      expect(partial.targets[_tg]!.errorCode, 'tg_forward_timeout');
      expect(partial.targets[_tg]!.remotePostId, '42');
      expect(partial.targets[_ig]!.status, PublishTargetStatus.failed);
      expect(partial.targets[_ig]!.errorCode, 'ig_container_error');
      expect(partial.targets[_pin]!.status, PublishTargetStatus.published);
      expect(telegramCalls, ['sendPhoto', 'getUpdates']);
      expect(pinterestCalls, [
        'POST /v5/oauth/token',
        'GET /v5/boards',
        'POST /v5/pins',
      ]);
      expect(instagramCalls, [
        'GET /refresh_access_token',
        'GET /graph/me',
        'POST /graph/42/media',
        'GET /graph/container',
      ]);
      expect(uploads, hasLength(1));
      expect(deletes, uploads);
      expect(vm.historyEntries.single.isWarning, isTrue);
      expect(vm.historyEntries.single.errorSummary, isNotEmpty);
      for (final entry in {
        SecretKeys.instagramAccessToken: igAccess,
        SecretKeys.pinterestAccessToken: pinAccess,
        SecretKeys.pinterestRefreshToken: pinRefresh,
      }.entries) {
        expect(await vault.read(entry.key) == entry.value, isTrue);
      }
      final settings = await repo.loadSettings();
      expect(
        settings.instagramSessionExpiresAt,
        now.add(const Duration(days: 60)).toIso8601String(),
      );
      expect(
        settings.pinterestSessionExpiresAt,
        now.add(const Duration(days: 1)).toIso8601String(),
      );

      retry = true;
      telegramCalls.clear();
      instagramCalls.clear();
      pinterestCalls.clear();
      await vm.publishActiveGroup(retryFailedOnly: true).timeout(_deadline);
      await vm.flushPersistence();
      expect(pinterestCalls, isEmpty);
      expect(telegramCalls, ['getUpdates', 'getUpdates', 'sendDocument']);
      expect(instagramCalls, [
        'GET /graph/me',
        'POST /graph/42/media',
        'GET /graph/container',
        'POST /graph/42/media_publish',
        'GET /graph/ig1',
      ]);
      expect(uploads.toSet(), hasLength(2));
      expect(deletes, uploads);
      final done = (await repo.loadPublishHistory()).single;
      expect(done.id, partial.id);
      expect(done.overallStatus, PublishRunStatus.published);
      expect(done.targets[_tg]!.remotePostId, '42');
      expect(done.targets[_tg]!.commentStatus, CommentDeliveryStatus.delivered);
      expect(done.targets[_ig]!.remotePostId, 'ig1');
      expect(done.targets[_pin]!.remotePostId, 'pin1');
      final entry = vm.historyEntries.single;
      expect(entry.id, partial.id);
      expect(entry.isWarning, isFalse);
      expect(entry.errorSummary, isNull);
      expect(entry.targets, {
        for (final kind in PlatformKind.values)
          kind: PublishTargetStatus.published,
      });
    },
  );

  test('refresh callbacks persist only expiry metadata in SQLite', () async {
    // Inspect the actual SQLite pages, including WAL, for unrecognized keys
    // that a loadSettings round trip would silently ignore.
    final dir = await _temporaryDirectory();
    final repo = SqliteWorkspaceRepository.open(
      databasePath: dir.uri.resolve('workspace.sqlite').toFilePath(),
    );
    addTearDown(repo.close);
    final vault = InMemorySecretVault();
    final vm = await _workspace(repo, vault: vault);
    final secrets = [for (var i = 0; i < 3; i++) randomHexToken(24)];
    final igExpiry = DateTime.utc(2027, 2, 1);
    final pinExpiry = DateTime.utc(2027, 3, 1);
    await vm.handleInstagramTokenRefreshed(secrets[0], igExpiry);
    await vm.handlePinterestTokenRefreshed(
      accessToken: secrets[1],
      refreshToken: secrets[2],
      expiresAt: pinExpiry,
    );
    await vm.flushPersistence();
    final pages = StringBuffer();
    for (final file in dir.listSync().whereType<File>()) {
      pages.write(latin1.decode(await file.readAsBytes()));
    }
    final raw = pages.toString();
    expect(raw, contains(igExpiry.toIso8601String()));
    expect(raw, contains(pinExpiry.toIso8601String()));
    for (final secret in secrets) {
      expect(raw.contains(secret), isFalse);
    }
  });

  testWidgets(
    'Cancel interrupts a stalled Telegram request and enables retry',
    (tester) async {
      final server = (await tester.runAsync(_server))!;
      final telegram = _telegram(_base(server));
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      // The publisher awaits queued writes. Create that queue in the same
      // real async zone as the loopback request, outside the fake widget clock.
      final vm = (await tester.runAsync(() async {
        final model = StudioViewModel(
          repository: repo,
          loadDemoData: false,
          publishEngine: PublishEngine(publishers: {_tg: telegram}),
        )..createTextPost();
        model.setDefaultWatermark(
          const WatermarkConfig(mode: WatermarkMode.text),
        );
        await model.flushPersistence();
        return model;
      }))!;
      addTearDown(vm.dispose);
      await mount(tester, viewModel: vm);
      late Future<void> publishing;
      final method = await tester.runAsync(() async {
        final reached = Completer<String>();
        server.listen((request) async {
          await request.drain<void>();
          reached.complete(request.uri.pathSegments.last);
          // Leave the socket open until the client cancels.
        });
        publishing = vm.publishActiveGroup();
        return reached.future.timeout(_deadline);
      });
      expect(method, "sendMessage");
      await tester.pump();
      expect(vm.isPublishingActiveGroup, isTrue);
      expect(keyed('btn_cancel_publish'), findsOneWidget);
      await tester.tap(keyed('btn_cancel_publish'));
      await tester.runAsync(() => publishing.timeout(_deadline));
      await tester.pumpAndSettle();
      expect(vm.isPublishingActiveGroup, isFalse);
      expect(vm.latestNotice?.kind, StudioNoticeKind.publishCancelled);
      expect(
        vm.publishRunFor(vm.activeGroup.id)!.targets[_tg]!.remotePostId,
        isNull,
      );
      expect(keyed('btn_cancel_publish'), findsNothing);
      expect(
        tester.widget<FilledButton>(keyed('btn_publish')).onPressed,
        isNotNull,
      );
    },
  );

  group('Live Studio', () {
    // Build the persistence queue in the same async zone as the widget.
    Future<StudioViewModel> liveStudio() async {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      // Missing adapters exercise the engine's deterministic failure path.
      return (await _workspace(repo))..setPreviewChannel(_tg);
    }

    testWidgets('Telegram warns in both editor and expanded discussion', (
      tester,
    ) async {
      final vm = await liveStudio();
      await mount(tester, viewModel: vm);
      expect(keyed('tg_oversized_banner'), findsOneWidget);
      expect(keyed('telegram_discussion_tile'), findsOneWidget);
      expect(find.text('> 50 MB'), findsOneWidget);
      final skip = keyed('checkbox_skip_oversized_originals');
      expect(vm.skipOversizedTelegramOriginals, isFalse);
      await tap(tester, skip);
      expect(vm.skipOversizedTelegramOriginals, isTrue);
      await tap(tester, keyed('checkbox_tg_originals'));
      expect(keyed('tg_oversized_banner'), findsNothing);
      expect(skip, findsNothing);
      expect(find.text('> 50 MB'), findsNothing);
    });

    testWidgets(
      'Instagram folds only beyond 115 characters and toggles the full caption',
      (tester) async {
        final vm = await liveStudio();
        final prefix = 'a' * 115;
        vm
          ..setPreviewChannel(_ig)
          ..updateDraftCaption(_ig, prefix);
        await mount(tester, viewModel: vm);
        final toggle = keyed('btn_ig_caption_more');
        String caption() => tester
            .widget<Text>(keyed('instagram_preview_caption'))
            .textSpan!
            .toPlainText();
        expect(toggle, findsNothing);
        final full = '$prefix tail';
        vm.updateDraftCaption(_ig, full);
        await tester.pumpAndSettle();
        expect(caption(), endsWith(prefix));
        await tap(tester, toggle);
        expect(caption(), endsWith(full));
        await tap(tester, toggle);
        expect(caption(), endsWith(prefix));
      },
    );

    Future<void> openPinterestSettings(WidgetTester tester) async {
      await tap(tester, keyed('nav_settings'));
      await tap(tester, keyed('platform_tile_pinterest'));
      expect(keyed('secret_pin_refresh_token'), findsOneWidget);
      expect(keyed('btn_settings_sync_boards'), findsOneWidget);
    }

    testWidgets(
      'Pinterest tiers agree in editor and preview and live settings expose sync',
      (tester) async {
        final vm = await liveStudio();
        vm.setPreviewChannel(_pin);
        await mount(tester, viewModel: vm);
        void expectTier(String label) {
          for (final key in [
            'badge_preview_pin_tier',
            'badge_editor_pin_tier',
          ]) {
            expect(
              find.descendant(of: keyed(key), matching: find.text(label)),
              findsOneWidget,
            );
          }
        }

        expectTier('Trial Access');
        vm.setPinterestConfig(standardAccess: true);
        await tester.pumpAndSettle();
        expectTier('Standard Access');
        await openPinterestSettings(tester);
      },
    );

    testWidgets('live publish hides demo controls and surfaces failures', (
      tester,
    ) async {
      final vm = await liveStudio();
      await mount(tester, viewModel: vm);
      expect(keyed('checkbox_demo_ig_error'), findsNothing);
      expect(keyed('publish_error_strip'), findsNothing);
      await tap(tester, keyed('btn_publish'));
      expect(vm.latestNotice?.kind, StudioNoticeKind.publishFailed);
      expect(keyed('publish_error_strip'), findsOneWidget);
    });

    Future<void> mountScaled(WidgetTester tester, PlatformKind preview) async {
      final vm = (await liveStudio())..setPreviewChannel(preview);
      await mount(
        tester,
        viewModel: vm,
        size: const Size(960, 700),
        locale: const Locale('ru'),
        scaled: true,
      );
      final context = tester.element(keyed('btn_publish'));
      expect(Localizations.localeOf(context).languageCode, 'ru');
      expect(MediaQuery.textScalerOf(context).scale(10), 15);
    }

    for (final preview in const {
      _tg: 'telegram_discussion_tile',
      _ig: 'instagram_preview_caption',
      _pin: 'badge_preview_pin_tier',
    }.entries) {
      testWidgets(
        '960x700 Russian at 1.5x fits ${preview.key.name} with oversized warning and error strip',
        (tester) async {
          await mountScaled(tester, preview.key);
          await tap(tester, keyed('btn_publish'));
          expect(keyed(preview.value), findsOneWidget);
          expect(keyed('tg_oversized_banner'), findsOneWidget);
          expect(keyed('publish_error_strip'), findsOneWidget);
        },
      );
    }
    testWidgets('960x700 Russian at 1.5x fits expanded Pinterest settings', (
      tester,
    ) async {
      await mountScaled(tester, _tg);
      await openPinterestSettings(tester);
      await tester.ensureVisible(keyed('btn_settings_sync_boards'));
      await tester.pumpAndSettle();
    });
  });

  test(
    'recovers interrupted SQLite runs on hydrate, enforces GPS stripping, and scopes oversized consent per group',
    () async {
      final dir = await _temporaryDirectory();
      final photo = await File.fromUri(
        dir.uri.resolve('frame.jpg'),
      ).writeAsBytes(_jpeg);
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      final interrupted = PublishRun(
        id: 'run_interrupted',
        groupId: 'group',
        groupTitle: 'Forest',
        photoCount: 1,
        tgAttachOriginals: true,
        createdAt: DateTime.utc(2026, 12, 26, 10),
        targets: {
          _tg: PublishTargetState(
            platform: _tg,
            status: PublishTargetStatus.postActions,
            remotePostId: '42',
            commentStatus: CommentDeliveryStatus.pending,
            updatedAt: DateTime.utc(2026, 12, 26, 10),
          ),
          _ig: PublishTargetState(
            platform: _ig,
            status: PublishTargetStatus.staging,
            updatedAt: DateTime.utc(2026, 12, 26, 10),
          ),
        },
      );
      await repo.savePublishRun(interrupted);
      final server = await _server();
      final vm = await _workspace(
        repo,
        photo: photo,
        publishers: [_telegram(_base(server))],
      );
      await vm.flushPersistence();

      final recovered = vm.publishRunFor('group')!;
      expect(recovered.overallStatus, PublishRunStatus.partiallyPublished);
      expect(recovered.targets[_tg]!.status, PublishTargetStatus.partialFailed);
      expect(recovered.targets[_tg]!.remotePostId, '42');
      expect(recovered.targets[_tg]!.errorCode, 'interrupted');
      expect(recovered.targets[_ig]!.status, PublishTargetStatus.failed);
      expect(recovered.targets[_ig]!.errorCode, 'interrupted');

      // Per-group oversized consent isolation.
      vm.setSkipOversizedTelegramOriginals(true);
      expect(vm.skipOversizedTelegramOriginals, isTrue);
      vm.createTextPost();
      expect(vm.skipOversizedTelegramOriginals, isFalse);
      vm.selectGroup('group');
      expect(vm.skipOversizedTelegramOriginals, isTrue);

      // Recovered legacy comment retries require an immutable snapshot.
      vm.setStripGps(true);
      await vm.publishActiveGroup(retryFailedOnly: true);
      expect(vm.latestNotice?.kind, StudioNoticeKind.historyRetryUnsafe);
      expect(vm.publishRunFor('group'), recovered);
      // A fresh run still refuses GPS stripping without native MediaCoreClient.
      final freshRepo = SqliteWorkspaceRepository.inMemory();
      addTearDown(freshRepo.close);
      final fresh = await _workspace(
        freshRepo,
        photo: photo,
        publishers: [_telegram(_base(server))],
      );
      fresh.setStripGps(true);
      await fresh.publishActiveGroup();
      await fresh.flushPersistence();
      expect(
        fresh.publishRunFor('group')!.targets[_tg]!.errorCode,
        'gps_strip_unavailable',
      );
    },
  );
}
