import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:finepost_ai_client/finepost_ai_client.dart';
import 'package:finepost_desktop/src/app.dart';
import 'package:finepost_desktop/src/services/service_connection_tester.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_storage/finepost_storage.dart'
    show SqliteWorkspaceRepository, InMemorySecretVault;
import 'package:flutter_test/flutter_test.dart';
// Inspect the actual settings rows through the storage adapter's dependency.
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart';

String _marker() => 'opaque${Random.secure().nextInt(1 << 32)}test';

class _Vault implements SecretVault {
  final store = InMemorySecretVault();
  final reading = Completer<void>();
  final writing = Completer<void>();
  Completer<void>? holdRead;
  Completer<void>? holdWrite;

  @override
  String get backendName => 'Test';
  @override
  Future<bool> containsKey(String key) => store.containsKey(key);
  @override
  Future<void> delete(String key) => store.delete(key);
  @override
  Future<String?> read(String key) async {
    final value = await store.read(key);
    if (holdRead case final wait?) {
      holdRead = null;
      reading.complete();
      await wait.future;
    }
    return value;
  }

  @override
  Future<void> write(String key, String value) async {
    if (key == SecretKeys.customAiApiKey && holdWrite != null) {
      writing.complete();
      await holdWrite!.future;
    }
    await store.write(key, value);
  }

  Future<String> secret(String key) async => await read(key) ?? '';
}

class _Probe extends Fake implements AiProviderConnectionTester {
  final calls = <(AiProviderPreset, String?)>[];
  final reply = Completer<ConnectionCheckResult>();
  @override
  Future<ConnectionCheckResult> testAi({
    required String baseUrl,
    String? apiKey,
    AiProviderPreset preset = AiProviderPreset.local,
  }) {
    calls.add((preset, apiKey));
    return reply.future;
  }
}

Future<String> _serve(
  Future<void> Function(HttpRequest, String) respond,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((r) async {
    final body = await utf8.decoder.bind(r).join();
    await respond(r, body);
    await r.response.close();
  });
  return 'http://127.0.0.1:${server.port}/v1';
}

void _answer(HttpRequest request, String content) {
  request.response.write(
    jsonEncode({
      'choices': [
        {
          'message': {'content': content},
        },
      ],
    }),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final previous = HttpOverrides.current;
  setUpAll(() => HttpOverrides.global = null);
  tearDownAll(() => HttpOverrides.global = previous);

  for (final preset in [AiProviderPreset.local, AiProviderPreset.custom]) {
    test(
      '$preset binds probe and generation authorization across real loopback origins and restart',
      () async {
        final vault = _Vault();
        final events = <(String, String, String?)>[];
        Future<String> origin(String name) => _serve((r, body) async {
          events.add((name, r.method, r.headers.value('Authorization')));
          if (r.method == 'GET') {
            r.response.write('{"data":[],"models":[]}');
          } else {
            expect(body, isNot(contains('image_url')));
            _answer(r, '{"telegram_caption":"Updated"}');
          }
        });
        final a = await origin('A');
        final b = await origin('B');
        final marker = _marker();
        final key = SecretKeys.aiApiKeyFor(preset)!;
        final dir = Directory.systemTemp.createTempSync('finepost-ai-origin-');
        addTearDown(() => dir.deleteSync(recursive: true));
        final path = '${dir.path}/test.sqlite';
        final repo = SqliteWorkspaceRepository.open(databasePath: path);
        addTearDown(repo.close);
        Future<StudioViewModel> load() async {
          late final StudioViewModel vm;
          final client = OpenAiCompatibleVlmClient.dynamic(
            configProvider: () => aiEndpointConfig(vm, vault.secret),
          );
          addTearDown(client.dispose);
          vm = StudioViewModel(
            secretVault: vault,
            repository: repo,
            vlmClient: client,
            connectionTester: LiveServiceConnectionTester(),
          );
          addTearDown(vm.dispose);
          await vm.hydrate();
          return vm;
        }

        var vm = await load();
        vm.setAiProviderPreset(preset);
        vm.setCustomAiModel('writer');
        void change(String url) => preset == AiProviderPreset.local
            ? vm.setAiBaseUrl(url)
            : vm.setCustomAiBaseUrl(url);
        change(a);
        vm.createTextPost();
        expect(await vm.saveSecret(key, marker), isTrue);
        await vm.flushPersistence();
        vm = await load();
        expect(vm.hasSecret(key), isTrue);
        Future<void> check(String name, String? credential) async {
          events.clear();
          expect((await vm.testAiConnection()).ok, isTrue);
          await vm.regeneratePlatformDraft(PlatformKind.telegram);
          expect(vm.aiErrorCode, isNull);
          expect(events.map((e) => e.$2), [
            'GET',
            if (preset == AiProviderPreset.local) 'GET',
            'POST',
          ]);
          expect(
            events.every((e) => e.$1 == name && e.$3 == credential),
            isTrue,
          );
        }

        change('$a/other');
        await check('A', 'Bearer $marker');
        change(b);
        expect(vm.hasSecret(key), isFalse);
        expect(vm.requiresAiRebinding(key), isTrue);
        await check('B', null);
        final next = _marker();
        expect(await vm.saveSecret(key, next), isTrue);
        await check('B', 'Bearer $next');
        change(a);
        await check('A', null);
        final before = vm.settings;
        for (final value in [marker, next]) {
          vm.setAiModel(value);
          vm.setOpenRouterModel('vendor/$value');
          vm.setCustomAiModel(value);
          vm.setAiLocalVisionModel('prefix-$value');
          vm.setAiBaseUrl('http://localhost:9000/$value');
          vm.setCustomAiBaseUrl('https://models.example/$value/v1');
          expect(vm.settings, before);
          expect(vm.latestNotice?.arg1?.contains(value), isNot(true));
        }
        for (final value in [
          'tabs\there',
          'invalid id',
          'bad\u0000control',
          'github_pat_${'x' * 24}',
        ]) {
          vm.setCustomAiModel(value);
          expect(vm.settings, before);
        }
        change('http://remote.invalid/v1');
        expect(vm.settings, before);
        expect((await vm.testAiConnection()).ok, isFalse);
        await vm.generateAiCaptions();
        expect(vm.aiErrorCode, VlmErrorCode.invalidConfig);
        await vm.flushPersistence();
        final db = sqlite3.open(path);
        addTearDown(db.dispose);
        final rows = db.select('SELECT key,value_json FROM app_settings');
        expect(rows, isNotEmpty);
        for (final row in rows) {
          expect(SecretKeys.isSecretKey(row['key'] as String), isFalse);
          expect(
            [marker, next].any((row['value_json'] as String).contains),
            isFalse,
          );
        }
      },
    );
  }

  test(
    'unbound legacy Local works only at the default origin, including Hybrid',
    () async {
      final vault = _Vault();
      final value = _marker();
      await vault.write(SecretKeys.aiApiKey, value);
      await vault.write(SecretKeys.customAiApiKey, value);
      final vm = StudioViewModel(secretVault: vault);
      addTearDown(vm.dispose);
      await vm.hydrate();
      expect(
        (await aiEndpointConfig(vm, vault.secret)).apiKey == value,
        isTrue,
      );
      vm.setAiProviderPreset(AiProviderPreset.custom);
      vm.setCustomAiSupportsVision(false);
      vm.setAiHybridEnabled(true);
      final hybrid = await aiEndpointConfig(vm, vault.secret);
      expect(hybrid.apiKey, isNull);
      expect(hybrid.localApiKey == value, isTrue);
      for (final url in [
        'http://127.0.0.1:8080/v1',
        'http://localhost:11434',
        'https://127.0.0.1:11434',
      ]) {
        vm.setAiBaseUrl(url);
        expect((await aiEndpointConfig(vm, vault.secret)).localApiKey, isNull);
      }
      vm.setCustomAiModel(value);
      expect(vm.settings.customAiModel, isEmpty);
    },
  );

  test(
    'a delayed write cannot pair a new binding with an old key or follow a changed URL',
    () async {
      final vault = _Vault();
      final vm = StudioViewModel(secretVault: vault);
      addTearDown(vm.dispose);
      vm.setAiProviderPreset(AiProviderPreset.custom);
      vm.setCustomAiBaseUrl('https://old.example/v1');
      await vm.saveSecret(SecretKeys.customAiApiKey, _marker());
      vm.setCustomAiBaseUrl('https://A.example/v1');
      vault.holdWrite = Completer();
      final saving = vm.saveSecret(SecretKeys.customAiApiKey, _marker());
      await vault.writing.future;
      expect((await aiEndpointConfig(vm, vault.secret)).apiKey, isNull);
      vm.setCustomAiBaseUrl('https://b.example/v1');
      vault.holdWrite!.complete();
      expect(await saving, isFalse);
      expect(vm.hasSecret(SecretKeys.customAiApiKey), isFalse);
      expect((await aiEndpointConfig(vm, vault.secret)).apiKey, isNull);
    },
  );

  test(
    'a generation waiting on the Vault discards a rotated credential',
    () async {
      final vault = _Vault();
      final vm = StudioViewModel(secretVault: vault);
      addTearDown(vm.dispose);
      await vm.saveSecret(SecretKeys.aiApiKey, _marker());
      final wait = Completer<void>();
      vault.holdRead = wait;
      final pending = aiEndpointConfig(vm, vault.secret);
      await vault.reading.future;
      await vm.saveSecret(SecretKeys.aiApiKey, _marker());
      wait.complete();
      await expectLater(
        pending,
        throwsA(
          isA<VlmException>().having((e) => e.isCancelled, 'cancelled', true),
        ),
      );
    },
  );

  for (final rotate in [false, true]) {
    test(
      'stalled probe is invalidated independently on ${rotate ? "credential change" : "provider switch"}',
      () async {
        final vault = _Vault();
        final probe = _Probe();
        final vm = StudioViewModel(secretVault: vault, connectionTester: probe);
        addTearDown(vm.dispose);
        await vm.saveSecret(SecretKeys.aiApiKey, _marker());
        final stalled = Completer<void>();
        vault.holdRead = stalled;
        final first = vm.testAiConnection();
        await vault.reading.future;
        final replacement = _marker();
        if (rotate) {
          await vm.saveSecret(SecretKeys.aiApiKey, replacement);
        } else {
          vm.setAiProviderPreset(AiProviderPreset.openRouter);
        }
        expect(vm.isTestingConnection(ConnectionServiceKind.ai), isFalse);
        final second = vm.testAiConnection();
        stalled.complete();
        expect((await first).ok, isFalse);
        expect(vm.isTestingConnection(ConnectionServiceKind.ai), isTrue);
        probe.reply.complete(
          ConnectionCheckResult(
            ok: true,
            messageSafe: '',
            discoveredModels: ['fresh'],
          ),
        );
        expect((await second).ok, isTrue);
        expect(probe.calls, hasLength(1));
        expect(probe.calls.single.$2 == (rotate ? replacement : null), isTrue);
        expect(vm.discoveredAiModels, ['fresh']);
      },
    );
  }

  test(
    'previously stored opaque credentials are removed from AI metadata on hydration',
    () async {
      final vault = _Vault();
      final value = _marker();
      await vault.write(SecretKeys.openRouterApiKey, value);
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      await repo.saveSettings(
        AppSettings(
          aiModel: value,
          customAiBaseUrl: 'https://example.test/$value',
        ),
      );
      final vm = StudioViewModel(repository: repo, secretVault: vault);
      addTearDown(vm.dispose);
      await vm.hydrate();
      expect(vm.settings.aiModel, isEmpty);
      expect(vm.settings.customAiBaseUrl, isEmpty);
      expect((await repo.loadSettings()).aiModel, isEmpty);
      expect((await repo.loadSettings()).customAiBaseUrl, isEmpty);
    },
  );

  testWidgets(
    'a Vault timeout releases Test Connection and never dispatches later',
    (tester) async {
      final vault = _Vault();
      final probe = _Probe();
      final vm = StudioViewModel(secretVault: vault, connectionTester: probe);
      addTearDown(vm.dispose);
      final stalled = Completer<void>();
      vault.holdRead = stalled;
      final check = vm.testAiConnection();
      await tester.pump();
      await tester.pump(const Duration(seconds: 9));
      expect((await check).metadata['errorCode'], 'timeout');
      expect(vm.isTestingConnection(ConnectionServiceKind.ai), isFalse);
      stalled.complete();
      await tester.pump();
      expect(probe.calls, isEmpty);
    },
  );

  test(
    'Hybrid integration cancels EXIF at prep or Step 1, resets after Step 2 error and invalidates stale results',
    () async {
      final events = <String>[];
      final holdPrep = Completer<void>();
      final holdVision = Completer<void>();
      final started = Completer<void>();
      final writing = Completer<void>();
      final holdWriter = Completer<void>();
      var stale = false;
      var failCopy = true;
      final vision = await _serve((r, body) async {
        events.add('vision');
        expect(body, contains('image_url'));
        expect(body, isNot(contains('EXIF')));
        if (!started.isCompleted) started.complete();
        await holdVision.future;
        _answer(r, 'A blue lake.');
      });
      final writer = await _serve((r, body) async {
        events.add('writer');
        expect(body, isNot(contains('image_url')));
        expect(body, contains('A blue lake.'));
        expect(body, isNot(contains('Optional camera EXIF')));
        if (stale) {
          writing.complete();
          await holdWriter.future;
          _answer(r, '{"telegram_caption":"Stale"}');
        } else if (failCopy) {
          r.response.statusCode = 429;
          r.response.headers.set('retry-after', '3600');
        } else {
          _answer(r, '{"telegram_caption":"Lake view"}');
        }
      });
      late final StudioViewModel vm;
      final client = OpenAiCompatibleVlmClient.dynamic(
        configProvider: () => aiEndpointConfig(vm, (_) async => ''),
      );
      addTearDown(client.dispose);
      vm = StudioViewModel(
        vlmClient: client,
        demoAssetLoader: (_) async {
          await holdPrep.future;
          return [255, 216, 255, 224, 1, 2, 3, 4];
        },
      );
      addTearDown(vm.dispose);
      vm.setAiBaseUrl(vision);
      vm.setAiProviderPreset(AiProviderPreset.custom);
      vm.setCustomAiBaseUrl(writer);
      vm.setCustomAiModel('writer');
      vm.setCustomAiSupportsVision(false);
      vm.setAiHybridEnabled(true);
      final steps = <int>{};
      vm.addListener(() {
        if (vm.aiHybridTotalSteps == 2) steps.add(vm.aiHybridStep);
      });
      Future<void> run() => vm.regeneratePlatformDraft(PlatformKind.telegram);
      void idle({VlmErrorCode? error}) {
        expect(vm.aiStage, AiGenerationStage.idle);
        expect(vm.aiLoading, isFalse);
        expect(vm.aiActiveGroupId, isEmpty);
        expect(vm.aiActiveGroupTitle, isEmpty);
        expect(vm.aiActivePlatform, isNull);
        expect(vm.aiActiveTarget, VlmGenerationTarget.allPlatforms);
        expect(vm.aiPrepDone, 0);
        expect(vm.aiPrepTotal, 0);
        expect(vm.aiHybridStep, 0);
        expect(vm.aiHybridTotalSteps, 0);
        expect(vm.aiErrorCode, error);
        expect(vm.aiErrorMessage, error == null ? isNull : isNotEmpty);
        expect(
          vm.aiRetryAfter,
          error == null ? isNull : const Duration(hours: 1),
        );
      }

      vm.setIncludeExifInAi(true);
      final prep = run();
      expect(vm.aiStage, AiGenerationStage.preparingImages);
      vm.setIncludeExifInAi(false);
      holdPrep.complete();
      await prep;
      idle();
      expect(events, isEmpty);
      vm.setIncludeExifInAi(true);
      final pending = run();
      await started.future.timeout(const Duration(seconds: 4));
      expect(vm.aiHybridStep, 1);
      vm.setIncludeExifInAi(false);
      await pending.timeout(const Duration(seconds: 2));
      holdVision.complete();
      idle();
      expect(events, ['vision']);
      expect(vm.lastHybridSceneBrief, isNull);
      await run();
      idle(error: VlmErrorCode.rateLimited);
      expect(events, ['vision', 'vision', 'writer']);
      expect(steps, {1, 2});
      expect(vm.lastAiUsage, isNull);
      failCopy = false;
      await run();
      idle();
      expect(vm.lastAiUsage?.usedHybridPipeline, isTrue);
      expect(vm.lastHybridSceneBrief, 'A blue lake.');
      vm.selectGroup('g2');
      expect(vm.lastAiUsage, isNull);
      expect(vm.lastHybridSceneBrief, isNull);
      vm.selectGroup('g1');
      expect(vm.lastHybridSceneBrief, 'A blue lake.');
      stale = true;
      final delayed = run();
      await writing.future.timeout(const Duration(seconds: 3));
      vm.selectPhoto('g1', 'p2');
      vm.setActivePhotoAsCover();
      holdWriter.complete();
      await delayed;
      expect(
        vm.activeGroup.drafts[PlatformKind.telegram]!.caption,
        'Lake view',
      );
      expect(vm.lastHybridSceneBrief, isNull);
      vm.setCustomAiModel('other');
      expect(vm.lastAiUsage, isNull);
    },
  );
}
