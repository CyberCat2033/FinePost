import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:finepost_desktop/src/app.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_desktop/src/ui/l10n_helpers.dart';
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
    InstagramAuthMode authMode = InstagramAuthMode.instagramLogin,
  }) async {
    probes.add('${authMode.name}:$userId');
    if (pending != null) return pending!.future;
    if (accessToken.isEmpty) {
      return ConnectionCheckResult(
        ok: false,
        messageSafe: 'Missing token',
        metadata: const {'code': 'ig_token_required'},
      );
    }
    return ConnectionCheckResult(
      ok: true,
      messageSafe: 'Account checked',
      metadata: {
        'instagramUserId':
            authMode == InstagramAuthMode.facebookBusinessSystemUser
            ? userId
            : '456',
        'username': 'photo',
        if (authMode == InstagramAuthMode.facebookBusinessSystemUser)
          'authMode': authMode.name,
      },
    );
  }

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

final class _DelayedVault extends Fake implements SecretVault {
  final values = <String, String>{};
  final readStarted = Completer<String>();
  final writeStarted = Completer<String>();
  final resumeRead = Completer<void>();
  final resumeWrite = Completer<void>();

  @override
  Future<String?> read(String key) async {
    readStarted.complete(key);
    await resumeRead.future;
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (!writeStarted.isCompleted) writeStarted.complete(key);
    await resumeWrite.future;
    values[key] = value;
  }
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
      final loginToken = _marker();
      final systemUserToken = _marker();
      final opaqueId =
          'opaque${_marker().replaceAll(RegExp('[^a-zA-Z0-9]'), '')}';
      Future<void> checkFiles() async {
        for (final path in [database, '$database-wal', encrypted]) {
          final file = File(path);
          if (path.endsWith('-wal') && !await file.exists()) continue;
          final contents = latin1.decode(await file.readAsBytes());
          expect(
            [
              token,
              secret,
              loginToken,
              systemUserToken,
              opaqueId,
            ].any(contents.contains),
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
      expect(
        await vm.saveSecret(SecretKeys.instagramAccessToken, loginToken),
        isTrue,
      );
      expect(vm.settings.instagramSessionExpiresAt, isNotEmpty);
      vm.setInstagramConfig(
        authMode: InstagramAuthMode.facebookBusinessSystemUser,
      );
      expect(vm.settings.instagramSessionExpiresAt, isEmpty);
      expect(
        await vm.saveSecret(
          SecretKeys.instagramSystemUserAccessToken,
          systemUserToken,
        ),
        isTrue,
      );
      expect(vm.settings.instagramSessionExpiresAt, isEmpty);
      final expected = vm.settings;
      vm.setInstagramConfig(userId: opaqueId);
      expect(vm.settings, expected);
      await vm.flushPersistence();
      expect((await repo.loadSettings()).instagramUserId, '83');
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
      expect(
        restored.settings.instagramAuthMode,
        InstagramAuthMode.facebookBusinessSystemUser,
      );
      expect(restored.settings.instagramSessionExpiresAt, isEmpty);
      final ig = restored.defaultAccountFor(PlatformKind.instagram)!;
      expect(
        ig.instagramAuthMode,
        InstagramAuthMode.facebookBusinessSystemUser,
      );
      expect(ig.sessionExpiresAt, isEmpty);
      for (final mode in InstagramAuthMode.values) {
        final key = SecretKeys.instagramTokenForAccount(ig.id, mode);
        expect(restored.hasSecret(key), isTrue);
        expect(
          await vault.read(key) ==
              (mode == InstagramAuthMode.instagramLogin
                  ? loginToken
                  : systemUserToken),
          isTrue,
        );
        expect(
          await vault.containsKey(SecretKeys.instagramTokenFor(mode)),
          isFalse,
        );
      }
      final scoped = SecretKeys.telegramBotTokenFor(
        StudioViewModel.defaultTelegramBotId,
      );
      expect(restored.hasSecret(scoped), isTrue);
      expect(restored.hasSecret(SecretKeys.r2SecretAccessKey), isTrue);
      expect(await vault.read(scoped) == token, isTrue);
      expect(await vault.containsKey(SecretKeys.telegramBotToken), isFalse);
      expect(await vault.read(SecretKeys.r2SecretAccessKey) == secret, isTrue);
      await checkFiles();
      restored.createTextPost();
      expect(restored.activeGroup.id, isNot(run.groupId));
      await restored.publishActiveGroup(delay: Duration.zero);
      await restored.flushPersistence();
      expect(await reopened.loadPublishHistory(), hasLength(2));
    },
  );

  test(
    'Instagram Login sets a 55-day expiry and ignores stale refreshes',
    () async {
      final key = SecretKeys.instagramAccessTokenFor(
        StudioViewModel.defaultInstagramAccountId,
      );
      const service = ConnectionServiceKind.instagram;
      const unified = InstagramAuthMode.facebookBusinessSystemUser;
      final vault = InMemorySecretVault();
      final tester = _Tester();
      final vm = StudioViewModel(secretVault: vault, connectionTester: tester);
      addTearDown(vm.dispose);
      await vm.hydrate();
      final token = _marker();
      const lifetime = Duration(days: 55);
      final earliest = DateTime.now().toUtc().add(lifetime);
      expect(
        await vm.saveSecret(SecretKeys.instagramAccessToken, token),
        isTrue,
      );
      final expiry = DateTime.parse(vm.settings.instagramSessionExpiresAt);
      expect(expiry.isBefore(earliest), isFalse);
      expect(expiry.isAfter(DateTime.now().toUtc().add(lifetime)), isFalse);

      final original = vm.secretGeneration(service);
      vm.setInstagramConfig(userId: '123');
      final changed = vm.secretGeneration(service);
      expect(changed, original + 1);
      vm.setInstagramConfig(userId: ' 123 ', appId: 'app');
      expect(vm.secretGeneration(service), changed);
      await vm.handleInstagramTokenRefreshed(
        _marker(),
        null,
        expectedGeneration: original,
      );
      expect(await vault.read(key) == token, isTrue);
      expect(vm.settings.instagramSessionExpiresAt, expiry.toIso8601String());

      vm.setInstagramConfig(authMode: unified, userId: '123');
      expect(vm.secretGeneration(service), changed + 1);
      await vm.handleInstagramTokenRefreshed(_marker(), expiry);
      expect(vm.settings.instagramSessionExpiresAt, isEmpty);
      expect(await vault.read(key) == token, isTrue);
      expect((await vm.testInstagramConnection()).ok, isFalse);
      expect(tester.probes.single, '${unified.name}:123');
      await vm.saveSecret(SecretKeys.instagramSystemUserAccessToken, _marker());
      expect((await vm.testInstagramConnection()).ok, isTrue);
      expect(vm.settings.instagramUserId, '123');

      vm.setInstagramConfig(authMode: InstagramAuthMode.instagramLogin);
      await vm.handleInstagramTokenRefreshed(
        _marker(),
        expiry,
        expectedGeneration: changed,
      );
      expect(await vault.read(key) == token, isTrue);
      expect(vm.settings.instagramSessionExpiresAt, isEmpty);
    },
  );

  for (final mode in InstagramAuthMode.values) {
    test('Switching away from ${mode.name} never reuses its token', () async {
      final vm = StudioViewModel(
        secretVault: InMemorySecretVault(),
        connectionTester: _Tester(),
      );
      addTearDown(vm.dispose);
      vm.setInstagramConfig(authMode: mode, userId: '456');
      await vm.saveSecret(SecretKeys.instagramTokenFor(mode), _marker());
      expect((await vm.testInstagramConnection()).ok, isTrue);
      final other = InstagramAuthMode.values.singleWhere(
        (value) => value != mode,
      );
      vm.setInstagramConfig(authMode: other);
      expect(vm.connectionResult(ConnectionServiceKind.instagram), isNull);
      expect(vm.hasSecret(SecretKeys.instagramTokenFor(other)), isFalse);
      final result = await vm.testInstagramConnection();
      expect(result.ok, isFalse);
      expect(result.metadata['code'], 'ig_token_required');
      vm.setInstagramConfig(authMode: mode);
      expect((await vm.testInstagramConnection()).ok, isTrue);
    });
  }

  test('Mode change cancels a pending vault read before probing', () async {
    final vault = _DelayedVault();
    final tester = _Tester();
    final vm = StudioViewModel(secretVault: vault, connectionTester: tester);
    addTearDown(vm.dispose);
    vault.values[SecretKeys.instagramAccessTokenFor(
          StudioViewModel.defaultInstagramAccountId,
        )] =
        _marker();
    vm.setInstagramConfig(userId: 'legacy-id');
    final probe = vm.testInstagramConnection();
    expect(
      await vault.readStarted.future,
      SecretKeys.instagramAccessTokenFor(
        StudioViewModel.defaultInstagramAccountId,
      ),
    );
    vm.setInstagramConfig(
      authMode: InstagramAuthMode.facebookBusinessSystemUser,
    );
    expect(vm.settings.instagramUserId, 'legacy-id');
    expect(vm.settings.instagramAuthMode, InstagramAuthMode.instagramLogin);
    vm.setInstagramConfig(
      authMode: InstagramAuthMode.facebookBusinessSystemUser,
      userId: '123',
    );
    vault.resumeRead.complete();
    expect((await probe).ok, isFalse);
    expect(tester.probes, isEmpty);
    expect(vm.connectionResult(ConnectionServiceKind.instagram), isNull);
  });

  test(
    'Delayed legacy save and queued refresh cannot configure Unified Login',
    () async {
      final vault = _DelayedVault();
      final vm = StudioViewModel(secretVault: vault);
      addTearDown(vm.dispose);
      final original = _marker();
      final saving = vm.saveSecret(SecretKeys.instagramAccessToken, original);
      expect(
        await vault.writeStarted.future,
        SecretKeys.instagramAccessTokenFor(
          StudioViewModel.defaultInstagramAccountId,
        ),
      );
      final refresh = vm.handleInstagramTokenRefreshed(
        _marker(),
        DateTime.utc(2027),
      );
      vm.setInstagramConfig(
        authMode: InstagramAuthMode.facebookBusinessSystemUser,
        userId: '456',
      );
      vault.resumeWrite.complete();
      expect(await saving, isTrue);
      await refresh;
      expect(
        vault.values[SecretKeys.instagramAccessTokenFor(
              StudioViewModel.defaultInstagramAccountId,
            )] ==
            original,
        isTrue,
      );
      expect(vm.hasSecret(SecretKeys.instagramSystemUserAccessToken), isFalse);
      expect(vm.settings.instagramSessionExpiresAt, isEmpty);
      await vm.saveSecret(SecretKeys.instagramSystemUserAccessToken, _marker());
      expect(vm.settings.instagramSessionExpiresAt, isEmpty);
    },
  );

  test('A missing Vault cannot advance token expiry', () async {
    final vm = StudioViewModel();
    addTearDown(vm.dispose);
    await vm.handleInstagramTokenRefreshed(_marker(), DateTime.utc(2027));
    expect(vm.settings.instagramSessionExpiresAt, isEmpty);
  });

  test(
    'Legacy discovery invalidates old refreshes and respects later edits',
    () async {
      const service = ConnectionServiceKind.instagram;
      final key = SecretKeys.instagramAccessTokenFor(
        StudioViewModel.defaultInstagramAccountId,
      );
      final tester = _Tester();
      final vault = InMemorySecretVault();
      final vm = StudioViewModel(secretVault: vault, connectionTester: tester);
      addTearDown(vm.dispose);
      final original = _marker();
      await vm.saveSecret(SecretKeys.instagramAccessToken, original);
      final generation = vm.secretGeneration(service);
      expect((await vm.testInstagramConnection()).ok, isTrue);
      expect(vm.settings.instagramUserId, '456');
      expect(vm.secretGeneration(service), generation + 1);
      await vm.handleInstagramTokenRefreshed(
        _marker(),
        null,
        expectedGeneration: generation,
      );
      expect(await vault.read(key) == original, isTrue);

      vm.setInstagramConfig(userId: '123');
      final mismatch = await vm.testInstagramConnection();
      expect(mismatch.ok, isFalse);
      expect(mismatch.metadata, {'code': 'ig_account_mismatch'});
      expect(vm.settings.instagramUserId, '123');
      expect(vm.connectionResult(service)?.ok, isFalse);
      tester.pending = Completer<ConnectionCheckResult>();
      final check = vm.testInstagramConnection();
      await Future<void>.delayed(Duration.zero);
      expect(tester.probes, hasLength(3));
      vm.setInstagramConfig(userId: '789');
      tester.pending!.complete(
        ConnectionCheckResult(
          ok: true,
          messageSafe: 'Checked',
          metadata: const {'instagramUserId': '123'},
        ),
      );
      expect((await check).ok, isFalse);
      expect(vm.settings.instagramUserId, '789');
      expect(vm.connectionResult(service), isNull);
    },
  );

  testWidgets('Russian Settings shows Unified Login success and revocation', (
    tester,
  ) async {
    const service = ConnectionServiceKind.instagram;
    final vm = StudioViewModel(
      secretVault: InMemorySecretVault(),
      connectionTester: _Tester(),
    );
    addTearDown(vm.dispose);
    await vm.hydrate();
    vm.setInstagramConfig(
      authMode: InstagramAuthMode.facebookBusinessSystemUser,
      userId: '456',
    );
    await vm.saveSecret(SecretKeys.instagramSystemUserAccessToken, _marker());
    vm.setNavigationPage(AppSection.settings);
    await mount(tester, viewModel: vm, locale: const Locale('ru'));
    final tile = keyed('platform_tile_instagram');
    final l = tester.element(tile).l10n;
    await tap(tester, tile);
    await tap(tester, keyed('btn_test_instagram'));
    expect(
      find.text('Аккаунт @photo подключён через Unified Login'),
      findsOneWidget,
    );
    expect(
      find.descendant(of: tile, matching: find.text(l.settingsStatusConnected)),
      findsOneWidget,
    );
    final generation = vm.secretGeneration(service);
    vm.markInstagramTokenRevoked(expectedGeneration: generation - 1);
    expect(vm.connectionResult(service)?.ok, isTrue);
    vm.markInstagramTokenRevoked(expectedGeneration: generation);
    await tester.pumpAndSettle();
    expect(vm.connectionResult(service)?.ok, isFalse);
    expect(
      find.text(
        'Доступ к Instagram отозван. Подключись заново с новым токеном.',
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: tile, matching: find.text(l.settingsStatusConnected)),
      findsNothing,
    );
    expect(
      find.descendant(of: tile, matching: find.text(l.settingsStatusError)),
      findsOneWidget,
    );
  });

  for (final (size, language) in [
    (const Size(900, 700), 'ru'),
    (const Size(2560, 1440), 'en'),
  ]) {
    testWidgets('Instagram mode and account status at 2x $size $language', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final vm = StudioViewModel(secretVault: InMemorySecretVault());
      addTearDown(vm.dispose);
      await vm.hydrate();
      await vm.saveSecret(SecretKeys.instagramAccessToken, _marker());
      vm.setNavigationPage(AppSection.settings);
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: const TextScaler.linear(2),
            disableAnimations: true,
          ),
          child: FinePostApp(viewModel: vm, locale: Locale(language)),
        ),
      );
      await tester.pumpAndSettle();
      final tile = keyed('platform_tile_instagram');
      final l = tester.element(tile).l10n;
      Finder status(String label) =>
          find.descendant(of: tile, matching: find.text(label));
      expect(status(l.settingsStatusConfigured), findsOneWidget);
      await tap(tester, tile);
      final switcher = keyed('settings_ig_mode_switcher');
      Finder mode(String label) =>
          find.descendant(of: switcher, matching: find.text(label));
      expect(keyed('settings_ig_app_id'), findsOneWidget);
      expect(keyed('secret_ig_app_secret'), findsOneWidget);
      final loginField = keyed('secret_ig_token_instagramLogin');
      await tester.enterText(loginField, _marker());
      await tap(tester, mode(l.settingsIgModeUnified));
      expect(vm.settings.instagramAuthMode, InstagramAuthMode.instagramLogin);
      expect(find.text(l.igAccountIdRequired), findsOneWidget);
      expect(keyed('settings_ig_app_id'), findsNothing);
      expect(keyed('secret_ig_app_secret'), findsNothing);
      expect(status(l.settingsStatusNotConfigured), findsOneWidget);
      final account = keyed('settings_ig_user_id');
      expect(
        tester.widget<TextField>(account).decoration!.helperText,
        l.settingsIgAccountIdUnifiedHint,
      );
      await tester.enterText(account, '1234');
      await tester.pumpAndSettle();
      expect(
        vm.settings.instagramAuthMode,
        InstagramAuthMode.facebookBusinessSystemUser,
      );
      final unifiedField = keyed('secret_ig_token_facebookBusinessSystemUser');
      final field = tester.widget<TextField>(unifiedField);
      expect(field.decoration!.labelText, l.settingsIgSystemUserTokenLabel);
      expect(field.controller!.text, isEmpty);
      expect(status(l.settingsStatusNotConfigured), findsOneWidget);
      await vm.saveSecret(SecretKeys.instagramSystemUserAccessToken, _marker());
      await tester.pumpAndSettle();
      expect(status(l.settingsStatusConfigured), findsOneWidget);
      await vm.clearSecret(SecretKeys.instagramSystemUserAccessToken);
      await tester.pumpAndSettle();
      expect(status(l.settingsStatusNotConfigured), findsOneWidget);
      Focus.of(tester.element(mode(l.settingsIgModeLogin))).requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(vm.settings.instagramAuthMode, InstagramAuthMode.instagramLogin);
      expect(status(l.settingsStatusConfigured), findsOneWidget);
      expect(tester.widget<TextField>(loginField).controller!.text, isEmpty);
      expect(keyed('secret_ig_app_secret'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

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
      await tap(
        tester,
        find.descendant(
          of: keyed('settings_language_switcher'),
          matching: find.text('Russian'),
        ),
      );
      expect(vm.settings.localeCode, 'ru');
      await tap(
        tester,
        find.descendant(
          of: keyed('settings_language_switcher'),
          matching: find.text('Английский'),
        ),
      );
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
      final botKey = SecretKeys.telegramBotTokenFor(
        vm.defaultAccountFor(PlatformKind.telegram)!.id,
      );
      expect(await vault.read(botKey) == token, isTrue);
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
      expect(await vault.containsKey(botKey), isFalse);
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
      vm.setPinterestConfig(standardAccess: true);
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
