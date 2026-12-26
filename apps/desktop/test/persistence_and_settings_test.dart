import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:finepost_desktop/src/app.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_storage/finepost_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'studio_shell_test.dart' show keyed, mount, tap;

String _marker() {
  final random = Random.secure();
  return base64Url.encode(List.generate(24, (_) => random.nextInt(256)));
}

final class _Tester implements ServiceConnectionTester {
  final probes = <String>[];
  Completer<ConnectionCheckResult>? pending;

  @override
  Future<ConnectionCheckResult> testAi({
    required String baseUrl,
    String? apiKey,
  }) async {
    if (pending != null) return pending!.future;
    return ConnectionCheckResult(
      ok: true,
      messageSafe: 'Models available',
      discoveredModels: ['local-vlm', 'gemma4:e4b', 'local-vlm'],
    );
  }

  @override
  Future<ConnectionCheckResult> testTelegram({
    required String botToken,
    String channelId = '',
  }) async => ConnectionCheckResult(
    ok: botToken.isNotEmpty && channelId == '@photos',
    messageSafe: 'Channel checked',
    metadata: {'discussionGroupId': '-12345'},
  );

  @override
  Future<ConnectionCheckResult> testInstagram({
    required String accessToken,
    String userId = '',
  }) async => ConnectionCheckResult(
    ok: accessToken.isNotEmpty,
    messageSafe: 'Account checked',
    metadata: {'instagramUserId': '456'},
  );

  @override
  Future<ConnectionCheckResult> testCloudflared({
    String binaryPath = '',
  }) async {
    probes.add('cloudflared');
    return ConnectionCheckResult(ok: true, messageSafe: 'Version found');
  }

  @override
  Future<ConnectionCheckResult> testR2({
    required String accountId,
    required String bucketName,
    required String publicBaseUrl,
    required String accessKeyId,
    required String secretAccessKey,
  }) async {
    probes.add('r2');
    return ConnectionCheckResult(ok: true, messageSafe: 'Bucket checked');
  }

  @override
  Future<ConnectionCheckResult> testPinterest({
    String accessToken = '',
    String appId = '',
    String appSecret = '',
    bool standardAccess = false,
  }) async => throw StateError(accessToken);
}

final class _FailingWrite extends Fake implements WorkspaceRepository {
  final saved = <AppSettings>[];

  @override
  Future<void> saveSettings(AppSettings settings) async {
    if (settings.localeCode == 'ru') throw StateError(_marker());
    saved.add(settings);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Match the desktop shell tests' real font metrics for scaled layouts.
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

  test(
    'SQLite and encrypted vault survive restart without plaintext credentials',
    () async {
      final dir = await Directory.systemTemp.createTemp('finepost-restart-');
      addTearDown(() => dir.delete(recursive: true));
      final database = p.join(dir.path, 'workspace.sqlite');
      final encrypted = p.join(dir.path, 'vault.enc');
      EncryptedFileSecretVault openVault() => EncryptedFileSecretVault(
        vaultPath: encrypted,
        keyPath: p.join(dir.path, 'vault.key'),
      );

      final token = _marker();
      final secret = _marker();
      Future<void> checkFiles() async {
        for (final path in [database, '$database-wal', encrypted]) {
          final file = File(path);
          if (path.endsWith('-wal') && !await file.exists()) continue;
          final contents = latin1.decode(await file.readAsBytes());
          expect(
            contents.contains(token) || contents.contains(secret),
            isFalse,
            reason: p.basename(path),
          );
        }
      }

      final repo = SqliteWorkspaceRepository.open(databasePath: database);
      addTearDown(repo.close);
      final vm = StudioViewModel(
        repository: repo,
        secretVaultFactory: () async => openVault(),
      );
      await vm.hydrate();
      expect(vm.isHydrated, isTrue);
      expect(vm.isDemoWorkspace, isTrue);
      vm
        ..setCanvasMode(CanvasModePreference.dynamicMaterialYou)
        ..setBrightness(AppBrightnessPreference.light)
        ..setLocaleCode('ru')
        ..setAiBaseUrl('http://localhost:9000/v1')
        ..setAiModel('custom-vlm')
        ..setDefaultStripGps(false)
        ..setDefaultIncludeExifInAi(true)
        ..setDefaultTgAttachOriginals(true)
        ..setPinterestDefaultAllPhotos(true)
        ..setPinterestConfig(appId: 'pin', standardAccess: true)
        ..setInstagramConfig(appId: 'ig', userId: '83')
        ..setTelegramConfig(channelId: '@photos', discussionGroupId: '-12345')
        ..setR2Config(
          accountId: 'account',
          bucketName: 'media',
          publicBaseUrl: 'https://photos.example',
        )
        ..setStagingProvider(StagingProviderKind.cloudflaredTunnel)
        ..setCloudflaredBinaryPath('/usr/bin/cloudflared');
      final expected = vm.settings;
      expect(
        await vm.saveSecret(SecretKeys.telegramBotToken, ' $token '),
        isTrue,
      );
      expect(await vm.saveSecret(SecretKeys.r2SecretAccessKey, secret), isTrue);
      expect(vm.settings, expected);
      await vm.flushPersistence();
      expect(await repo.loadGroups(), isEmpty);
      vm.createTextPost();
      expect(vm.activeGroup.stripGps, isFalse);
      expect(vm.activeGroup.includeExifInAi, isTrue);
      expect(
        vm.activeGroup.drafts[PlatformKind.pinterest]!.pinterestAllPhotos,
        isTrue,
      );
      vm.updateDraftCaption(PlatformKind.telegram, 'Edited announcement');
      await vm.publishActiveGroup(delay: Duration.zero);
      await vm.flushPersistence();
      final groups = vm.groups;
      final run = vm.publishRunFor(vm.activeGroup.id)!;
      await checkFiles(); // Include uncheckpointed WAL pages.
      vm.dispose();
      await repo.close();

      final reopened = SqliteWorkspaceRepository.open(databasePath: database);
      addTearDown(reopened.close);
      final vault = openVault();
      final restored = StudioViewModel(
        repository: reopened,
        secretVault: vault,
      );
      addTearDown(restored.dispose);
      await restored.hydrate();
      expect(restored.settings, expected);
      // The storage adapter reads timestamps back in UTC.
      expect(restored.groups, [
        for (final group in groups)
          group.copyWith(capturedAt: group.capturedAt?.toUtc()),
      ]);
      expect(restored.isDemoWorkspace, isFalse);
      expect(
        restored.activeGroup.drafts[PlatformKind.telegram]!.caption,
        'Edited announcement',
      );
      final history = restored.historyEntries.single;
      expect(history.id, run.id);
      expect(history.title, run.groupTitle);
      expect(history.photoCount, 0);
      expect(history.targets, {
        PlatformKind.telegram: PublishTargetStatus.published,
      });
      expect(
        restored.publishRunFor(run.groupId)!.overallStatus,
        PublishRunStatus.published,
      );
      expect(restored.hasSecret(SecretKeys.telegramBotToken), isTrue);
      expect(restored.hasSecret(SecretKeys.r2SecretAccessKey), isTrue);
      expect(await vault.read(SecretKeys.telegramBotToken) == token, isTrue);
      expect(await vault.read(SecretKeys.r2SecretAccessKey) == secret, isTrue);
      await checkFiles();
      restored.createTextPost();
      expect(restored.activeGroup.id, isNot(run.groupId));
      await restored.publishActiveGroup(delay: Duration.zero);
      await restored.flushPersistence();
      expect(await reopened.loadPublishHistory(), hasLength(2));
    },
  );

  testWidgets(
    'Settings uses the vault, switches language and checks AI, Telegram and both staging providers',
    (tester) async {
      final repo = SqliteWorkspaceRepository.inMemory();
      final vault = InMemorySecretVault();
      final probes = _Tester();
      final vm = StudioViewModel(
        repository: repo,
        secretVault: vault,
        connectionTester: probes,
      );
      addTearDown(repo.close);
      addTearDown(vm.dispose);
      await vm.hydrate();
      await mount(tester, viewModel: vm);
      expect(find.byType(FinePostApp), findsOneWidget);
      Future<void> click(String id) => tap(tester, keyed(id));
      Future<void> dismissNotice() async {
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
      }

      await click('nav_settings');
      expect(find.text('SQLite ready'), findsOneWidget);
      await click('switch_default_exif_ai');
      await click('switch_default_pinterest_all');
      expect(vm.settings.defaultIncludeExifInAi, isTrue);
      expect(vm.settings.pinterestDefaultAllPhotos, isTrue);
      await tap(tester, find.text('Russian'));
      expect(vm.settings.localeCode, 'ru');
      await tap(tester, find.text('Английский'));
      expect(vm.settings.localeCode, 'en');
      await click('btn_test_ai');
      expect(find.text('Connected'), findsOneWidget);
      expect(vm.selectableAiModels, [
        ...StudioViewModel.availableAiModels,
        'local-vlm',
      ]);
      await dismissNotice();
      await click('settings_ai_model');
      await tester.tap(find.text('local-vlm').last);
      await tester.pumpAndSettle();
      expect(vm.settings.aiModel, 'local-vlm');
      await click('platform_tile_telegram');
      final token = _marker();
      final before = vm.settings;
      await tester.enterText(keyed('secret_tg_bot_token'), token);
      await tester.pumpAndSettle();
      await click('btn_save_secret_tg_bot_token');
      expect(await vault.read(SecretKeys.telegramBotToken) == token, isTrue);
      expect(vm.settings, before);
      expect(find.text('Saved'), findsOneWidget);
      expect(
        tester.widget<TextField>(keyed('secret_tg_bot_token')).controller!.text,
        isEmpty,
      );
      expect(find.textContaining(token), findsNothing);
      await dismissNotice();
      await tester.enterText(keyed('settings_tg_channel'), '@photos');
      await tester.pumpAndSettle();
      await click('btn_test_telegram');
      expect(vm.settings.telegramDiscussionGroupId, '-12345');
      expect(
        tester
            .widget<TextField>(keyed('settings_tg_discussion'))
            .controller!
            .text,
        '-12345',
      );
      expect(
        find.descendant(
          of: keyed('platform_tile_telegram'),
          matching: find.text('Connected'),
        ),
        findsOneWidget,
      );
      await dismissNotice();
      for (final provider in ['cloudflared Quick Tunnel', 'Cloudflare R2']) {
        await click('settings_staging_provider');
        await tester.tap(find.textContaining(provider).last);
        await tester.pumpAndSettle();
        expect(
          keyed(
            provider.startsWith('cloudflared')
                ? 'settings_cloudflared_path'
                : 'settings_r2_bucket',
          ),
          findsOneWidget,
        );
        expect(vm.connectionResult(ConnectionServiceKind.staging), isNull);
        await click('btn_test_staging');
        expect(vm.connectionResult(ConnectionServiceKind.staging)?.ok, isTrue);
        await dismissNotice();
      }
      expect(probes.probes, ['cloudflared', 'r2']);
      await click('btn_clear_secret_tg_bot_token');
      expect(vm.connectionResult(ConnectionServiceKind.telegram), isNull);
      expect(await vault.containsKey(SecretKeys.telegramBotToken), isFalse);
      await vm.flushPersistence();
      expect(await repo.loadSettings(), vm.settings);
    },
  );

  testWidgets(
    'Tab, Space and Enter operate Settings without exposing saved values',
    (tester) async {
      final vault = InMemorySecretVault();
      final vm = StudioViewModel(secretVault: vault);
      addTearDown(vm.dispose);
      await vm.hydrate();
      await mount(tester, viewModel: vm);
      await tap(tester, keyed('nav_settings'));
      // Traverse the input, its show/hide control and the save button.
      final field = keyed('secret_ai_api_key');
      await tester.ensureVisible(field);
      await tester.enterText(field, _marker());
      await tester.pumpAndSettle();
      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }

      await press(LogicalKeyboardKey.tab);
      await press(LogicalKeyboardKey.space);
      expect(tester.widget<TextField>(field).obscureText, isFalse);
      await press(LogicalKeyboardKey.tab);
      await press(LogicalKeyboardKey.enter);
      expect(vm.hasSecret(SecretKeys.aiApiKey), isTrue);
      expect(tester.widget<TextField>(field).obscureText, isTrue);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      final replacement = _marker();
      await tester.enterText(field, replacement);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(await vault.read(SecretKeys.aiApiKey) == replacement, isTrue);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    },
  );

  for (final size in [
    const Size(960, 700),
    const Size(1280, 800),
    const Size(1600, 900),
  ]) {
    testWidgets(
      'Settings in Russian at 1.5x with expanded platforms at $size',
      (tester) async {
        final vm = StudioViewModel(
          initialSettings: const AppSettings(localeCode: 'ru'),
          secretVault: InMemorySecretVault(),
        );
        addTearDown(vm.dispose);
        await vm.hydrate();
        await mount(tester, size: size, scaled: true, viewModel: vm);
        await tap(tester, keyed('nav_settings'));
        expect(
          MediaQuery.textScalerOf(
            tester.element(keyed('settings_defaults_card')),
          ).scale(10),
          15,
        );
        for (final platform in PlatformKind.values) {
          await tap(tester, keyed('platform_tile_${platform.name}'));
          expect(keyed('btn_test_${platform.name}'), findsOneWidget);
        }
        await tester.ensureVisible(keyed('settings_siglip_card'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  test(
    'retry after restart keeps the run snapshot and records only newly published hashes',
    () async {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      final dir = await Directory.systemTemp.createTemp('finepost_retry_');
      addTearDown(() => dir.delete(recursive: true));
      final a = await File(p.join(dir.path, 'a.jpg')).writeAsBytes([1]);
      final b = await File(p.join(dir.path, 'b.jpg')).writeAsBytes([2]);
      const board = PinterestBoard(id: 'cached', name: 'Cached');
      await repo.saveCachedBoards([board]);
      final group = PostGroup(
        id: 'g_manual_41',
        title: 'Two frames',
        mediaIds: ['m_19', 'm_73'],
        coverMediaId: 'm_73',
        isManualLocked: true,
        tgAttachOriginals: true,
        drafts: {
          for (final p in PlatformKind.values)
            p: PlatformDraft(platform: p, enabled: true),
        },
      );
      await repo.replaceWorkspace(
        mediaItems: [
          MediaItem(
            id: 'm_19',
            sourcePath: a.path,
            fileName: 'a.jpg',
            sha256: sha256.convert([1]).toString(),
          ),
          MediaItem(
            id: 'm_73',
            sourcePath: b.path,
            fileName: 'b.jpg',
            pHash: '1234567890abcdef',
          ),
        ],
        groups: [group],
      );
      final vm = StudioViewModel(repository: repo);
      await vm.hydrate();
      expect(vm.boards, [board]);
      expect(vm.boardById(null), board);
      expect(vm.selectedPhotoId, 'm_73');
      await vm.publishActiveGroup(delay: Duration.zero);
      await vm.flushPersistence();
      vm.dispose();
      final initial = (await repo.loadPublishHistory()).single;
      expect(initial.overallStatus, PublishRunStatus.partiallyPublished);
      // Telegram published both photos (2); cover-only Pinterest pinned only m_73 (1).
      final initialHashes = await repo.loadPublishedHashes();
      expect(initialHashes, hasLength(3));
      expect(
        initialHashes
            .where((r) => r.platform == PlatformKind.pinterest)
            .map((r) => r.pHash)
            .toList(),
        ['1234567890abcdef'],
      );

      final restored = StudioViewModel(repository: repo);
      addTearDown(restored.dispose);
      await restored.hydrate();
      restored.setTgOriginals(false);
      await restored.publishActiveGroup(
        retryFailedOnly: true,
        delay: Duration.zero,
      );
      await restored.flushPersistence();
      final retry = (await repo.loadPublishHistory()).single;
      expect(retry.id, initial.id);
      expect(retry.groupTitle, group.title);
      expect(retry.photoCount, 2);
      expect(retry.tgAttachOriginals, isTrue);
      expect(retry.overallStatus, PublishRunStatus.published);
      expect(
        retry.targets[PlatformKind.telegram],
        initial.targets[PlatformKind.telegram],
      );
      // Instagram retry added the 2 newly published hashes (3 + 2 = 5).
      expect(await repo.loadPublishedHashes(), hasLength(5));
      restored.splitGroupAtActivePhoto();
      expect(restored.activeGroup.id, 'g_manual_42');
      await restored.flushPersistence();
      expect(await repo.loadGroups(), restored.groups);
    },
  );

  test(
    'failed or outdated probes cannot leak secrets or overwrite fresh settings',
    () async {
      final tester = _Tester();
      final vault = InMemorySecretVault();
      final vm = StudioViewModel(secretVault: vault, connectionTester: tester);
      addTearDown(vm.dispose);
      await vm.hydrate();
      final marker = _marker();
      expect(
        await vm.saveSecret(SecretKeys.pinterestAccessToken, marker),
        isTrue,
      );
      final failure = await vm.testPinterestConnection();
      expect(failure.ok, isFalse);
      expect(failure.messageSafe.contains(marker), isFalse);
      expect(vm.latestNotice!.kind, StudioNoticeKind.connectionFailed);
      expect(vm.latestNotice!.arg1, isNull);
      await vm.saveSecret(SecretKeys.instagramAccessToken, _marker());
      await vm.testInstagramConnection();
      expect(vm.settings.instagramUserId, '456');
      tester.pending = Completer<ConnectionCheckResult>();
      final check = vm.testAiConnection();
      expect(vm.isTestingConnection(ConnectionServiceKind.ai), isTrue);
      vm.setAiBaseUrl('http://localhost:9001/v1');
      tester.pending!.complete(
        ConnectionCheckResult(
          ok: true,
          messageSafe: 'Old server',
          discoveredModels: ['old'],
        ),
      );
      await check;
      expect(vm.isTestingConnection(ConnectionServiceKind.ai), isFalse);
      expect(vm.connectionResult(ConnectionServiceKind.ai), isNull);
      expect(vm.discoveredAiModels, isEmpty);
    },
  );

  test(
    'vault initialization failure leaves workspace persistence available',
    () async {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      final vm = StudioViewModel(
        repository: repo,
        secretVaultFactory: () => throw StateError(_marker()),
      );
      addTearDown(vm.dispose);
      await vm.hydrate();
      expect(vm.latestNotice!.kind, StudioNoticeKind.persistenceError);
      expect(vm.secretVaultBackendName, isNull);
      vm.updateDraftCaption(PlatformKind.telegram, 'First edit');
      expect(vm.isDemoWorkspace, isFalse);
      final original = vm.settings;
      vm.setAiBaseUrl('https://localhost/?token=${_marker()}');
      expect(vm.settings, original);
      vm.setR2Config(publicBaseUrl: 'https://user:${_marker()}@example.org');
      expect(vm.settings, original);
      vm.setAiBaseUrl('https://localhost/v1');
      vm.updateDraftCaption(PlatformKind.telegram, 'Last edit');
      await vm.flushPersistence();
      expect((await repo.loadMediaItems()).length, 7);
      expect(
        (await repo.loadGroups()).first.drafts[PlatformKind.telegram]!.caption,
        'Last edit',
      );
      expect((await repo.loadSettings()).aiBaseUrl, 'https://localhost/v1');
    },
  );
  test(
    'a failed write does not break the queue or expose the exception',
    () async {
      final repo = _FailingWrite();
      final vm = StudioViewModel(repository: repo);
      addTearDown(vm.dispose);
      vm.setLocaleCode('ru');
      vm.setLocaleCode('en');
      await vm.flushPersistence();
      expect(vm.latestNotice!.kind, StudioNoticeKind.persistenceError);
      expect(vm.latestNotice!.arg1, isNull);
      expect(repo.saved.single.localeCode, 'en');
    },
  );
}
