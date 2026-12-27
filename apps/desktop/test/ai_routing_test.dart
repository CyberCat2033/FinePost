import 'dart:async';
import 'dart:io';

import 'package:finepost_desktop/l10n/app_localizations.dart';
import 'package:finepost_desktop/src/app.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_desktop/src/ui/l10n_helpers.dart';
import 'package:finepost_desktop/src/ui/studio/ai_inspector_drawer.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:finepost_storage/finepost_storage.dart'
    show InMemorySecretVault, SqliteWorkspaceRepository;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'studio_shell_test.dart' show keyed, mount, press, tap;

const _deepSeek = 'deepseek/deepseek-chat-v3';

class _Probe extends Fake implements AiProviderConnectionTester {
  final requests = <(AiProviderPreset, String, String?)>[];
  Completer<ConnectionCheckResult>? pending;

  @override
  Future<ConnectionCheckResult> testAi({
    required String baseUrl,
    String? apiKey,
    AiProviderPreset preset = AiProviderPreset.local,
  }) async {
    requests.add((preset, baseUrl, apiKey));
    return pending?.future ??
        ConnectionCheckResult(
          ok: true,
          messageSafe: '',
          discoveredModels: ['${preset.name}-model'],
        );
  }
}

class _Generator extends Fake implements VlmClient {
  var calls = 0;
  VlmException? error;

  @override
  Future<VlmGenerationResult> generateDrafts(
    VlmGenerationRequest request,
    CancelToken cancelToken,
  ) async {
    calls++;
    if (error case final e?) throw e;
    return VlmGenerationResult(
      drafts: {
        for (final entry in request.group.drafts.entries)
          entry.key: entry.value.copyWith(caption: 'Updated ${entry.key.name}'),
      },
      usage: const AiUsageMetrics(
        totalTokens: 42,
        promptTokens: 30,
        completionTokens: 12,
      ),
      hybridSceneBrief: 'Test scene',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final fonts = File(
      Platform.resolvedExecutable,
    ).uri.resolve('../../material_fonts/');
    final loader = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      loader.addFont(
        File.fromUri(
          fonts.resolve('Roboto-$weight.ttf'),
        ).readAsBytes().then(ByteData.sublistView),
      );
    }
    await loader.load();
  });

  test(
    'dynamic configuration isolates vision credentials and cancels changed routes',
    () async {
      final vm = StudioViewModel();
      addTearDown(vm.dispose);
      final reads = <String>[];
      Future<String> read(String key) async {
        reads.add(key);
        return key.endsWith('_origin') ? '' : key;
      }

      vm.setAiProviderPreset(AiProviderPreset.openRouter);
      vm.setAiHybridEnabled(true);
      final direct = await aiEndpointConfig(vm, read);
      expect(direct.apiKey, SecretKeys.openRouterApiKey);
      expect(direct.localApiKey, isNull);
      expect(direct.baseUrl, openRouterBaseUrl);
      expect(reads, [SecretKeys.openRouterApiKey]);
      vm.setOpenRouterModel(_deepSeek);
      final hybrid = await aiEndpointConfig(vm, read);
      expect(hybrid.supportsVision, isFalse);
      expect(hybrid.hybridEnabled, isTrue);
      expect(hybrid.localApiKey, SecretKeys.aiApiKey);
      expect(hybrid.localVisionModel, defaultLocalVisionModel);
      expect(hybrid.apiKey, SecretKeys.openRouterApiKey);

      for (final change in [
        () => vm.setAiBaseUrl(defaultLocalLlamaServerBaseUrl),
        () => vm.setAiLocalVisionModel('other'),
        () => vm.setAiHybridEnabled(false),
        () => vm.setOpenRouterModel(defaultOpenRouterModel),
        () => vm.setAiProviderPreset(AiProviderPreset.custom),
        () => vm.setCustomAiBaseUrl('https://example.org/v1'),
        () => vm.setCustomAiSupportsVision(false),
      ]) {
        final config = aiEndpointConfig(vm, read);
        change();
        await expectLater(
          config,
          throwsA(
            isA<VlmException>().having(
              (e) => e.code,
              'code',
              VlmErrorCode.cancelled,
            ),
          ),
        );
      }
      expect((await aiEndpointConfig(vm, read)).apiKey, isNull);
      vm.setAiProviderPreset(AiProviderPreset.finePostCloud);
      reads.clear();
      expect((await aiEndpointConfig(vm, read)).apiKey, isNull);
      expect(reads, isEmpty);
    },
  );

  test('provider probes read isolated keys and ignore stale results', () async {
    final vault = InMemorySecretVault();
    final probe = _Probe();
    final vm = StudioViewModel(secretVault: vault, connectionTester: probe);
    addTearDown(vm.dispose);
    await vm.hydrate();
    final markers = {
      for (final p in AiProviderPreset.values.take(3))
        p: UniqueKey().toString(),
    };
    for (final entry in markers.entries) {
      expect(
        await vm.saveSecret(SecretKeys.aiApiKeyFor(entry.key)!, entry.value),
        isTrue,
      );
    }
    for (final entry in markers.entries) {
      vm.setAiProviderPreset(entry.key);
      expect(vm.discoveredAiModels, isEmpty);
      expect((await vm.testAiConnection()).ok, isTrue);
      expect(probe.requests.last, (
        entry.key,
        vm.activeAiRoute.activeBaseUrl,
        entry.value,
      ));
      expect(vm.discoveredAiModels, ['${entry.key.name}-model']);
      if (entry.key != AiProviderPreset.local) {
        expect(vm.selectableAiModels, isNot(contains('gemma4:e4b')));
      }
    }
    await vm.clearSecret(SecretKeys.customAiApiKey);
    expect(vm.connectionResult(ConnectionServiceKind.ai), isNull);
    expect(
      await vault.read(SecretKeys.aiApiKey),
      markers[AiProviderPreset.local],
    );
    expect(
      await vault.read(SecretKeys.openRouterApiKey),
      markers[AiProviderPreset.openRouter],
    );
    probe.pending = Completer();
    final pending = vm.testAiConnection();
    await Future<void>.delayed(Duration.zero);
    vm.setAiProviderPreset(AiProviderPreset.finePostCloud);
    probe.pending!.complete(
      ConnectionCheckResult(
        ok: true,
        messageSafe: '',
        discoveredModels: ['stale'],
      ),
    );
    expect((await pending).ok, isFalse);
    expect(vm.discoveredAiModels, isEmpty);
    expect((await vm.testAiConnection()).ok, isFalse);
    expect(probe.requests, hasLength(4));
  });

  test(
    'image guards run before media prep, including targeted regeneration',
    () async {
      final client = _Generator();
      var loads = 0;
      final vm = StudioViewModel(
        vlmClient: client,
        demoAssetLoader: (_) async {
          loads++;
          return [1];
        },
      );
      addTearDown(vm.dispose);
      vm.setAiProviderPreset(AiProviderPreset.openRouter);
      expect(vm.activeAiRouteLabel, 'OpenRouter · Gemini 2.5 Flash');
      expect(vm.groupNeedsExternalImagePrivacyNotice(vm.activeGroup), isTrue);
      await vm.regeneratePlatformDraft(PlatformKind.telegram);
      expect(vm.aiErrorCode, VlmErrorCode.invalidConfig);
      vm.setOpenRouterModel(_deepSeek);
      await vm.regenerateHashtags(PlatformKind.instagram);
      expect(vm.aiErrorCode, VlmErrorCode.visionNotSupported);
      vm.setAiProviderPreset(AiProviderPreset.finePostCloud);
      await vm.generateAiCaptions();
      expect(vm.aiErrorCode, VlmErrorCode.invalidConfig);
      vm.applyLocalAiServerPreset('https://example.org/v1');
      await vm.generateAiCaptions();
      expect(vm.aiErrorCode, VlmErrorCode.invalidConfig);
      expect(client.calls, 0);
      expect(loads, 0);
      vm.setAiProviderPreset(AiProviderPreset.custom);
      vm.setCustomAiBaseUrl('https://example.org/v1');
      vm.setCustomAiModel('custom-vision');
      expect(vm.groupNeedsExternalImagePrivacyNotice(vm.activeGroup), isTrue);
      vm.setAiCloudImagePrivacyAccepted(true);
      await vm.generateAiCaptions();
      // An unavailable native resizer must not leak the unprocessed demo asset.
      expect(vm.aiErrorCode, VlmErrorCode.imagePrepFailed);
      expect(client.calls, 0);
      vm.setCustomAiBaseUrl(defaultLocalLlamaServerBaseUrl);
      await vm.generateAiCaptions();
      expect(vm.lastAiUsage?.totalTokens, 42);
      expect(vm.lastHybridSceneBrief, isNull);
      expect(client.calls, 1);
      expect(loads, greaterThan(0));
    },
  );

  test(
    'text-only requests need no image consent and expose quota failures',
    () async {
      final client = _Generator();
      final vm = StudioViewModel(vlmClient: client);
      addTearDown(vm.dispose);
      vm.setAiProviderPreset(AiProviderPreset.openRouter);
      vm.createTextPost();
      expect(vm.groupNeedsExternalImagePrivacyNotice(vm.activeGroup), isFalse);
      vm.setOpenRouterModel(_deepSeek);
      client.error = const VlmException(
        VlmErrorCode.rateLimited,
        '',
        retryAfter: Duration(seconds: 9),
      );
      await vm.generateAiCaptions();
      expect(vm.aiErrorCode, VlmErrorCode.rateLimited);
      expect(vm.aiRetryAfter, const Duration(seconds: 9));
      client.error = const VlmException(VlmErrorCode.insufficientCredits, '');
      await vm.generateAiCaptions();
      expect(vm.aiErrorCode, VlmErrorCode.insufficientCredits);
      expect(vm.aiRetryAfter, isNull);
      vm.clearAiError();
      expect(vm.aiErrorCode, isNull);
      expect(client.calls, 2);
    },
  );

  test(
    'demo respects vision capability and reports both hybrid steps',
    () async {
      final vm = StudioViewModel();
      addTearDown(vm.dispose);
      vm.setAiProviderPreset(AiProviderPreset.openRouter);
      vm.setOpenRouterModel(_deepSeek);
      await vm.generateAiCaptions(delay: Duration.zero);
      expect(vm.aiErrorCode, VlmErrorCode.visionNotSupported);
      expect(vm.lastAiUsage, isNull);
      vm.setAiHybridEnabled(true);
      expect(vm.activeAiRouteLabel, 'Hybrid · gemma4:e2b → DeepSeek Chat V3');
      final steps = <int>{};
      vm.addListener(() {
        if (vm.aiHybridTotalSteps == 2) steps.add(vm.aiHybridStep);
      });
      await vm.generateAiCaptions(delay: Duration.zero);
      expect(steps, {1, 2});
      expect(vm.lastAiUsage?.usedHybridPipeline, isTrue);
      expect(vm.lastHybridSceneBrief, isNotEmpty);
      expect(vm.aiHybridStep, 0);
      final run = vm.generateAiCaptions(
        delay: const Duration(milliseconds: 20),
      );
      vm.setAiLocalVisionModel('other');
      await run;
      expect(vm.latestNotice?.kind, StudioNoticeKind.aiCancelled);
      vm.createTextPost();
      await vm.generateAiCaptions(delay: Duration.zero);
      expect(vm.lastAiUsage?.usedHybridPipeline, isFalse);
      expect(vm.lastHybridSceneBrief, isNull);
    },
  );

  testWidgets(
    'G, regeneration and the Inspector share a one-time consent dialog',
    (tester) async {
      final vm = await mount(tester);
      vm.setAiProviderPreset(AiProviderPreset.openRouter);
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.keyG);
      expect(find.textContaining('openrouter.ai'), findsWidgets);
      await tap(tester, find.text('Cancel'));
      expect(vm.lastAiUsage, isNull);
      await tap(tester, keyed('btn_regen_platform'));
      await tap(tester, keyed('ai_privacy_continue'));
      await tester.pump(StudioViewModel.defaultAiDelay);
      await tester.pumpAndSettle();
      expect(vm.settings.aiCloudImagePrivacyAccepted, isTrue);
      expect(vm.lastAiUsage?.providerPreset, AiProviderPreset.openRouter);
      await tap(tester, keyed('ai_route_pill'));
      await tap(tester, keyed('ai_inspector_generate'));
      expect(keyed('ai_external_image_privacy'), findsNothing);
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.byType(AiInspectorDrawer), findsNothing);
      vm.setAiCloudImagePrivacyAccepted(false);
      await tap(tester, keyed('btn_generate_ai'));
      await tap(tester, find.text('Switch to Local'));
      await tester.pump(StudioViewModel.defaultAiDelay);
      await tester.pumpAndSettle();
      expect(vm.settings.aiProviderPreset, AiProviderPreset.local);
      expect(vm.settings.aiCloudImagePrivacyAccepted, isFalse);
    },
  );

  testWidgets(
    'Inspector enables hybrid from a guarded model and displays its results',
    (tester) async {
      final vm = await mount(tester);
      await tap(tester, keyed('btn_ai_inspector'));
      await tap(tester, keyed('ai_provider_openRouter'));
      await tap(tester, keyed('settings_openrouter_model'));
      await tap(tester, find.text('DeepSeek Chat V3').last);
      await tap(tester, keyed('ai_unblock_vision'));
      expect(vm.activeAiRoute.canUseHybrid, isTrue);
      await tap(tester, keyed('ai_inspector_generate'));
      await tester.pump(StudioViewModel.defaultAiDelay);
      await tester.pumpAndSettle();
      expect(find.text('Local scene description'), findsOneWidget);
      expect(vm.lastAiUsage?.localVisionTokens, greaterThan(0));
      await tap(tester, keyed('ai_provider_finePostCloud'));
      expect(keyed('ai_inspector_generate'), findsOneWidget);
      expect(vm.settings.aiProviderPreset, AiProviderPreset.openRouter);
      expect(vm.activeAiRoute.canUseHybrid, isTrue);
      expect(keyed('btn_test_ai'), findsNothing);
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.byType(AiInspectorDrawer), findsNothing);
    },
  );

  testWidgets('Settings uses isolated masked fields and persists consent', (
    tester,
  ) async {
    final repo = SqliteWorkspaceRepository.inMemory();
    addTearDown(repo.close);
    final vm = StudioViewModel(repository: repo);
    addTearDown(vm.dispose);
    await vm.hydrate();
    await mount(tester, viewModel: vm);
    await tap(tester, keyed('nav_settings'));
    await tap(tester, keyed('ai_provider_openRouter'));
    await tester.enterText(
      keyed('secret_openrouter_api_key'),
      UniqueKey().toString(),
    );
    await tap(tester, keyed('ai_provider_custom'));
    final custom = tester.widget<TextField>(keyed('secret_custom_ai_api_key'));
    expect(custom.obscureText, isTrue);
    expect(custom.controller!.text, isEmpty);
    await tap(tester, keyed('ai_supports_vision'));
    await tap(tester, keyed('ai_hybrid_switch'));
    await tap(tester, keyed('settings_ai_image_consent'));
    await tap(tester, keyed('ai_provider_finePostCloud'));
    expect(vm.settings.aiProviderPreset, AiProviderPreset.custom);
    expect(keyed('btn_test_ai'), findsNothing);
    await vm.flushPersistence();
    expect(
      (await repo.loadSettings()).aiProviderPreset,
      AiProviderPreset.custom,
    );
    await vm.flushPersistence();
    expect((await repo.loadSettings()).aiCloudImagePrivacyAccepted, isTrue);
    await tap(tester, keyed('ai_provider_local'));
    expect(keyed('settings_ai_url'), findsOneWidget);
    expect(keyed('settings_ai_custom_model'), findsOneWidget);
    expect(keyed('language_telegram'), findsOneWidget);
  });

  test('diagnostics use structured metadata in both locales', () {
    for (final code in ['en', 'ru']) {
      final l = lookupAppLocalizations(Locale(code));
      for (final entry in {
        'timeout': l.aiTimeout,
        'tls': l.aiTlsFailed,
        'invalidResponse': l.aiBadResponse,
        'unreachable': l.aiUnreachable,
        'missingKey': l.aiKeyRequired,
        'invalidUrl': l.aiUrlRequired,
        'unauthorized': l.aiUnauthorized,
        'rateLimited': l.aiRetryAfter(3600),
        'insufficientCredits': l.aiCredits,
        'httpError': l.aiHttpError(503),
      }.entries) {
        expect(
          aiConnectionMessage(
            l,
            ConnectionCheckResult(
              ok: false,
              messageSafe: 'HTTP 404',
              metadata: {
                'errorCode': entry.key,
                'statusCode': '503',
                'retryAfterSeconds': '3600',
              },
            ),
          ),
          entry.value,
        );
      }
    }
  });

  test(
    'demo uses platform languages and custom separators independently of UI',
    () async {
      final vm = StudioViewModel();
      addTearDown(vm.dispose);
      vm.setLocaleCode('ru');
      for (final platform in PlatformKind.values) {
        vm.setCaptionLanguage(
          platform,
          PlatformLanguageConfig(
            primaryLanguage: 'en',
            secondaryLanguage: 'ru',
            bilingualSeparator: ' ~~ ',
          ),
        );
      }
      await vm.generateAiCaptions(delay: Duration.zero);
      for (final d in vm.activeGroup.drafts.values) {
        if (d.platform != PlatformKind.telegram) {
          expect(
            d.hashtags.any((tag) => RegExp('[А-Яа-я]').hasMatch(tag)),
            isTrue,
          );
          expect(
            d.hashtags.any((tag) => RegExp('[A-Za-z]').hasMatch(tag)),
            isTrue,
          );
        }
        for (final text in [
          d.caption,
          if (d.platform == PlatformKind.pinterest) d.title,
        ]) {
          final parts = text.split(' ~~ ');
          expect(parts, hasLength(2));
          expect(parts.first, matches(RegExp('[A-Za-z]')));
          expect(parts.last, matches(RegExp('[А-Яа-я]')));
        }
      }
      vm.setCaptionLanguage(
        PlatformKind.telegram,
        PlatformLanguageConfig(primaryLanguage: 'ru'),
      );
      vm.setCaptionLanguage(
        PlatformKind.instagram,
        PlatformLanguageConfig(primaryLanguage: 'en'),
      );
      await vm.generateAiCaptions(delay: Duration.zero);
      expect(
        vm.activeGroup.drafts[PlatformKind.telegram]!.caption,
        contains('В центре внимания'),
      );
      expect(
        vm.activeGroup.drafts[PlatformKind.instagram]!.caption,
        contains('Swipe'),
      );
      expect(
        vm.activeGroup.drafts[PlatformKind.instagram]!.caption,
        isNot(contains(' ~~ ')),
      );
      vm.setAiProviderPreset(AiProviderPreset.openRouter);
      vm.setOpenRouterModel('deepseek/deepseek-chat-v3.1');
      vm.setAiHybridEnabled(true);
      vm.setAiLocalVisionModel('gemma4:31b-cloud');
      await vm.generateAiCaptions(delay: Duration.zero);
      expect(vm.aiErrorCode, VlmErrorCode.invalidConfig);
      expect(vm.lastAiUsage, isNull);
    },
  );

  testWidgets(
    'Tab and Enter open Inspector, arrows and reverse Tab traverse, Escape restores the pill',
    (tester) async {
      await mount(tester);
      bool focused(String id) {
        final focus = FocusManager.instance.primaryFocus?.context;
        if (focus == null) return false;
        final element = tester.element(keyed(id));
        var contains = focus == element;
        focus.visitAncestorElements((e) {
          if (e == element) contains = true;
          return !contains;
        });
        return contains;
      }

      for (var i = 0; i < 40 && !focused('ai_route_pill'); i++) {
        await press(tester, LogicalKeyboardKey.tab);
      }
      expect(focused('ai_route_pill'), isTrue);
      await press(tester, LogicalKeyboardKey.enter);
      expect(find.byType(AiInspectorDrawer), findsOneWidget);
      final close = FocusManager.instance.primaryFocus;
      await press(tester, LogicalKeyboardKey.tab);
      expect(focused('ai_provider_local'), isTrue);
      await press(tester, LogicalKeyboardKey.arrowRight);
      expect(focused('ai_provider_openRouter'), isTrue);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await press(tester, LogicalKeyboardKey.tab);
      expect(focused('ai_provider_local'), isTrue);
      await press(tester, LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(FocusManager.instance.primaryFocus, close);
      await press(tester, LogicalKeyboardKey.escape);
      expect(focused('ai_route_pill'), isTrue);
      await press(tester, LogicalKeyboardKey.enter);
      await tap(tester, keyed('language_telegram').last);
      expect(keyed('lang_primary_ru'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.escape);
      expect(keyed('lang_primary_ru'), findsNothing);
      expect(find.byType(AiInspectorDrawer), findsOneWidget);
      await press(tester, LogicalKeyboardKey.escape);
      expect(focused('ai_route_pill'), isTrue);
    },
  );

  testWidgets(
    'Settings defaults and Inspector overrides synchronize with platform pills and saved variants',
    (tester) async {
      final vm = await mount(tester);
      final original = vm.activeGroup.drafts[PlatformKind.telegram]!.caption;
      Future<void> common(String option) async {
        await tap(tester, keyed('caption_common_language'));
        await tap(tester, find.text(option).last);
      }

      String? selected() => tester
          .widget<DropdownButton<String>>(keyed('caption_common_language'))
          .value;
      await tap(tester, keyed('nav_settings'));
      expect(find.text('Default for new posts'), findsOneWidget);
      await common('Russian');
      for (final p in PlatformKind.values) {
        expect(vm.defaultLanguageFor(p).storageKey, 'ru');
      }
      expect(vm.settings.localeCode, 'en');
      await tap(tester, keyed('nav_studio'));
      expect(find.text('Telegram · RU'), findsWidgets);
      await tap(tester, keyed('ai_route_pill'));
      expect(find.text('This post'), findsOneWidget);
      expect(selected(), 'ru');
      await common('Bilingual EN + RU');
      for (final p in PlatformKind.values) {
        expect(vm.effectiveLanguageFor(vm.activeGroup, p).storageKey, 'en+ru');
        expect(vm.defaultLanguageFor(p).storageKey, 'ru');
      }
      await common('Per-platform');
      await tap(tester, keyed('language_telegram').last);
      await tap(tester, keyed('lang_secondary_none'));
      await press(tester, LogicalKeyboardKey.escape);
      await press(tester, LogicalKeyboardKey.escape);
      expect(selected(), 'perPlatform');
      expect(vm.activeGroup.drafts[PlatformKind.telegram]!.caption, original);
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.text('Telegram · EN'), findsWidgets);
      expect(find.text('Instagram · EN+RU'), findsWidgets);
      await tap(tester, keyed('nav_settings'));
      expect(selected(), 'ru');
      await common('English');
      expect(
        vm
            .effectiveLanguageFor(vm.activeGroup, PlatformKind.instagram)
            .storageKey,
        'en+ru',
      );
      vm.createTextPost();
      expect(
        vm
            .effectiveLanguageFor(vm.activeGroup, PlatformKind.telegram)
            .storageKey,
        'en',
      );
    },
  );

  testWidgets(
    'hashtag buttons require external photo consent on both platforms',
    (tester) async {
      final vm = await mount(tester);
      vm.setAiProviderPreset(AiProviderPreset.openRouter);
      for (final p in [PlatformKind.instagram, PlatformKind.pinterest]) {
        vm.setPreviewChannel(p);
        await tester.pumpAndSettle();
        await tap(tester, keyed('btn_regen_hashtags'));
        expect(keyed('ai_external_image_privacy'), findsOneWidget);
        await press(tester, LogicalKeyboardKey.escape);
        expect(vm.settings.aiCloudImagePrivacyAccepted, isFalse);
        expect(vm.lastAiUsage, isNull);
      }
    },
  );

  testWidgets(
    'invalid URLs block both forms and origin changes erase unsaved key text',
    (tester) async {
      final vm = StudioViewModel(secretVault: InMemorySecretVault());
      addTearDown(vm.dispose);
      vm.setAiProviderPreset(AiProviderPreset.custom);
      await mount(tester, viewModel: vm);
      for (final settings in [false, true]) {
        await tap(tester, keyed(settings ? 'nav_settings' : 'ai_route_pill'));
        final url = keyed('settings_custom_ai_url');
        final key = keyed('secret_custom_ai_api_key');
        await tester.enterText(url, 'https://a.example/v1');
        await tester.pumpAndSettle();
        await tester.enterText(key, UniqueKey().toString());
        await tap(tester, keyed('btn_save_secret_custom_ai_api_key'));
        expect(vm.hasSecret(SecretKeys.customAiApiKey), isTrue);
        await tester.enterText(key, UniqueKey().toString());
        await tester.enterText(url, 'https://b.example/v1');
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(key).controller!.text, isEmpty);
        expect(find.textContaining('Re-enter the API key'), findsOneWidget);
        await tester.enterText(url, 'http://remote.example/v1');
        await tester.pumpAndSettle();
        expect(find.textContaining('Use a valid HTTPS URL'), findsWidgets);
        expect(
          tester.widget<FilledButton>(keyed('btn_test_ai')).onPressed,
          isNull,
        );
        await tester.enterText(url, 'https://b.example/v1');
        await tester.pumpAndSettle();
        if (!settings) await press(tester, LogicalKeyboardKey.escape);
      }
    },
  );

  for (final size in [
    const Size(900, 700),
    const Size(1280, 800),
    const Size(1600, 900),
    const Size(2560, 1440),
  ]) {
    for (final code in ['en', 'ru']) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('Inspector and Settings ${size.width} $code scale $scale', (
          tester,
        ) async {
          final probe = _Probe();
          final vm = StudioViewModel(connectionTester: probe);
          addTearDown(vm.dispose);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          tester.view.physicalSize = size;
          vm.setLocaleCode(code);
          vm.setAiProviderPreset(AiProviderPreset.openRouter);
          final model = 'vendor/${'long-discovered-model-' * 8}v1';
          probe.pending = Completer()
            ..complete(
              ConnectionCheckResult(
                ok: true,
                messageSafe: '',
                discoveredModels: [model],
                metadata: {'vision:$model': 'false'},
              ),
            );
          await vm.testAiConnection();
          vm.setOpenRouterModel(model);
          expect(vm.activeAiRoute.supportsVision, isFalse);
          await tester.pumpWidget(
            MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(scale),
                disableAnimations: true,
              ),
              child: FinePostApp(viewModel: vm),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            MediaQuery.textScalerOf(
              tester.element(keyed('ai_route_pill')),
            ).scale(10),
            scale * 10,
          );
          await vm.generateAiCaptions(delay: Duration.zero);
          await tester.pumpAndSettle();
          expect(keyed('ai_error_banner'), findsWidgets);
          await tap(tester, keyed('ai_route_pill'));
          expect(keyed('ai_hybrid_mode'), findsOneWidget);
          expect(keyed('ai_supports_vision'), findsNothing);
          expect(
            tester
                .widget<DropdownButton<String>>(
                  keyed('settings_openrouter_model'),
                )
                .value,
            model,
          );
          vm.setAiHybridEnabled(true);
          final run = vm.generateAiCaptions(delay: const Duration(seconds: 2));
          await tester.pump();
          expect(vm.aiHybridStep, 1);
          await tester.ensureVisible(keyed('ai_progress_banner').last);
          await tester.pump(const Duration(seconds: 1));
          expect(vm.aiHybridStep, 2);
          expect(keyed('ai_progress_banner'), findsWidgets);
          await tester.pump(const Duration(seconds: 1));
          await run;
          await tester.pumpAndSettle();
          expect(vm.lastHybridSceneBrief, isNotEmpty);
          expect(tester.takeException(), isNull);
          await press(tester, LogicalKeyboardKey.escape);
          for (final settings in [false, true]) {
            await tap(
              tester,
              keyed(settings ? 'nav_settings' : 'ai_route_pill'),
            );
            for (final preset in AiProviderPreset.values) {
              await tap(tester, keyed('ai_provider_${preset.name}'));
              if (preset == AiProviderPreset.custom) {
                vm.setCustomAiBaseUrl(
                  'https://${'long-host-' * 5}.${'staging-' * 6}.example/v1',
                );
                vm.setCustomAiModel(model);
                await tester.pumpAndSettle();
                expect(find.textContaining('staging-'), findsWidgets);
              }
              expect(keyed('caption_common_language'), findsOneWidget);
              expect(tester.takeException(), isNull);
            }
            if (!settings) await press(tester, LogicalKeyboardKey.escape);
          }
        });
      }
    }
  }
}
