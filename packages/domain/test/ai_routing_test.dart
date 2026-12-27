import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

class _LegacyTester implements ServiceConnectionTester {
  @override
  Future<ConnectionCheckResult> testAi({
    required String baseUrl,
    String? apiKey,
  }) async => ConnectionCheckResult(ok: true, messageSafe: baseUrl);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ProviderTester extends _LegacyTester
    implements AiProviderConnectionTester {
  @override
  Future<ConnectionCheckResult> testAi({
    required String baseUrl,
    String? apiKey,
    AiProviderPreset preset = AiProviderPreset.local,
  }) async => ConnectionCheckResult(ok: true, messageSafe: preset.name);
}

void main() {
  const defaults = AppSettings();
  const router = AppSettings(aiProviderPreset: AiProviderPreset.openRouter);
  const custom = AppSettings(
    aiProviderPreset: AiProviderPreset.custom,
    customAiBaseUrl: 'https://inference.example:8888/v1',
    customAiModel: 'my-model',
  );
  const deepSeek = 'deepseek/deepseek-chat-v3';

  test('local defaults and inactive BYOK options are independent', () {
    final route = resolveAiRoute(defaults);
    expect(defaults.aiProviderPreset, AiProviderPreset.local);
    expect(route.activeBaseUrl, 'http://127.0.0.1:11434/v1');
    expect(route.activeModel, 'gemma4:e4b');
    expect(route.supportsVision, isTrue);
    expect(route.canUseHybrid, isFalse);
    expect(route.sendsImagesExternally(hasVisualMedia: true), isFalse);
    expect(defaults.customAiBaseUrl, 'http://127.0.0.1:8080/v1');
    expect(defaults.customAiModel, isEmpty);
    expect(defaults.aiLocalVisionModel, 'gemma4:e2b');
    expect(defaults.openRouterModel, 'google/gemini-2.5-flash');
    expect(defaults.openRouterCustomSupportsVision, isFalse);
    expect(defaults.customAiSupportsVision, isTrue);
    expect(defaults.aiHybridEnabled, isFalse);
    expect(defaults.aiCloudImagePrivacyAccepted, isFalse);
    for (final change in [
      router,
      defaults.copyWith(openRouterModel: deepSeek),
      defaults.copyWith(openRouterCustomSupportsVision: true),
      defaults.copyWith(customAiBaseUrl: ''),
      defaults.copyWith(customAiModel: 'model'),
      defaults.copyWith(customAiSupportsVision: false),
      defaults.copyWith(aiHybridEnabled: true),
      defaults.copyWith(aiLocalVisionModel: 'other'),
      defaults.copyWith(aiCloudImagePrivacyAccepted: true),
    ]) {
      expect(change, isNot(defaults));
      expect(change.copyWith(), change);
      expect(change.copyWith().hashCode, change.hashCode);
    }
  });

  test('catalog capabilities take priority over manual vision flags', () {
    const expected = {
      'google/gemini-2.5-flash': ('Gemini 2.5 Flash', true, false),
      'qwen/qwen2.5-vl-72b-instruct': ('Qwen 2.5 VL', true, false),
      'openai/gpt-4o-mini': ('GPT-4o mini', true, false),
      deepSeek: ('DeepSeek Chat V3', false, false),
      'deepseek/deepseek-reasoner': ('DeepSeek Reasoner', false, true),
    };
    expect(curatedOpenRouterModels.map((m) => m.id), expected.keys);
    for (final option in curatedOpenRouterModels) {
      expect(option.providerPreset, AiProviderPreset.openRouter);
      expect((
        option.displayName,
        option.supportsVision,
        option.isReasoning,
      ), expected[option.id]);
      expect(
        resolveModelSupportsVision(
          option.providerPreset,
          ' ${option.id} ',
          openRouterCustomSupportsVision: !option.supportsVision,
        ),
        option.supportsVision,
      );
    }
    expect(
      resolveModelSupportsVision(AiProviderPreset.openRouter, 'unknown'),
      isFalse,
    );
    expect(
      resolveModelSupportsVision(AiProviderPreset.custom, deepSeek),
      isTrue,
    );
    expect(
      resolveModelSupportsVision(AiProviderPreset.local, deepSeek),
      isTrue,
    );
  });

  test('origins use explicit ports and remote endpoints require HTTPS', () {
    expect(normalizeAiOrigin('HTTPS://A.Example/v1'), 'https://a.example:443');
    expect(normalizeAiOrigin('http://LOCALHOST/v2'), 'http://localhost:80');
    expect(normalizeAiOrigin('http://[::1]:8099/v1'), 'http://[::1]:8099');
    for (final url in [
      'https://x:0',
      'http://x:65536',
      'file:///x',
      'https://user@x',
      'https://x/%ff',
      'https://x?token=abc',
      '',
    ]) {
      expect(normalizeAiOrigin(url), isEmpty, reason: url);
    }
    for (final url in [
      'http://remote.example/v1',
      'http://127.1.2.3.invalid',
      'http://[::2]',
      'http://192.168.1.1',
    ]) {
      expect(validateAiBaseUrl(url), isFalse);
      expect(
        resolveAiRoute(custom.copyWith(customAiBaseUrl: url)).activeBaseUrl,
        isEmpty,
      );
    }
    for (final url in [
      'https://remote.example',
      'http://localhost',
      'http://[::1]',
      'http://127.123.4.5',
    ]) {
      expect(validateAiBaseUrl(url), isTrue);
    }
  });

  test(
    'OpenRouter vision is specific to the model, with safe aliases and offline Hybrid',
    () {
      final enabled = router.copyWith(
        aiHybridEnabled: true,
        openRouterModel: 'vendor/new',
        openRouterCustomSupportsVision: true,
      );
      expect(resolveAiRoute(enabled).supportsVision, isTrue);
      expect(
        resolveAiRoute(router, discoveredVision: false).supportsVision,
        isFalse,
      );
      final unknown = enabled.copyWith(openRouterModel: 'vendor/other');
      expect(resolveAiRoute(unknown).canUseHybrid, isTrue);
      expect(
        resolveAiRoute(unknown, discoveredVision: true).supportsVision,
        isTrue,
      );
      expect(
        resolveAiRoute(enabled, discoveredVision: false).canUseHybrid,
        isTrue,
      );
      for (final id in [
        'deepseek/deepseek-chat',
        'deepseek/deepseek-chat-v3.1',
        'deepseek/deepseek-r1:free',
      ]) {
        expect(
          resolveAiRoute(
            enabled.copyWith(
              openRouterModel: id,
              openRouterCustomSupportsVision: true,
            ),
          ).canUseHybrid,
          isTrue,
        );
      }
      for (final id in [
        'gemma4:31b-cloud',
        'qwen:CLOUD',
        'gemma-cloud:latest',
      ]) {
        expect(isCloudBackedLocalModel(id), isTrue);
        expect(
          resolveAiRoute(unknown.copyWith(aiLocalVisionModel: id)).canUseHybrid,
          isFalse,
        );
      }
      expect(isCloudBackedLocalModel('cloudy/local:small'), isFalse);
    },
  );

  test('loopback requires a complete address or exact localhost', () {
    for (final url in [
      ' http://LOCALHOST:9000/v1 ',
      'localhost',
      '127.1.2.3',
      'https://127.255.0.254/v1',
      'http://[::1]:8080/v1',
      '[::1]',
      '::1',
    ]) {
      expect(isLoopbackAiUrl(url), isTrue, reason: url);
    }
    for (final url in [
      '',
      'http://[',
      'https://localhost.example',
      'https://127.0.0.1.example',
      'https://127.1.2.256',
      'http://127.0.0.01',
      'https://localhost@external.example/v1',
      'https://external.example/localhost',
      'http://[::2]:9000',
      'http://10.0.0.1',
    ]) {
      expect(isLoopbackAiUrl(url), isFalse, reason: url);
    }
  });

  test('host display omits credentials, port, path, query and fragment', () {
    expect(
      aiHostDisplay('https://user:pass@api.example:9040/v1?token=x#f'),
      'api.example',
    );
    expect(aiHostDisplay('http://[::1]:8080/v1'), '::1');
    expect(aiHostDisplay('unconfigured'), 'unconfigured');
    expect(aiHostDisplay('http://user:pass@['), isEmpty);
    expect(aiHostDisplay(''), isEmpty);
  });

  test('only direct external vision routes send images for visual posts', () {
    for (final (settings, url, model, host) in [
      (
        router,
        'https://openrouter.ai/api/v1',
        defaultOpenRouterModel,
        'openrouter.ai',
      ),
      (
        custom,
        custom.customAiBaseUrl,
        custom.customAiModel,
        'inference.example',
      ),
    ]) {
      final route = resolveAiRoute(
        settings.copyWith(
          aiHybridEnabled: true,
          aiCloudImagePrivacyAccepted: true,
        ),
      );
      expect(route.activeBaseUrl, url);
      expect(route.activeModel, model);
      expect(route.externalImageHost, host);
      expect(route.canUseHybrid, isFalse);
      expect(route.sendsImagesExternally(hasVisualMedia: false), isFalse);
      expect(route.sendsImagesExternally(hasVisualMedia: true), isTrue);
    }
    for (final url in [defaultLocalLlamaServerBaseUrl, 'http://[::1]/v1', '']) {
      final route = resolveAiRoute(custom.copyWith(customAiBaseUrl: url));
      expect(route.externalImageHost, isNull);
      expect(route.sendsImagesExternally(hasVisualMedia: true), isFalse);
    }
  });

  test('text-only and hybrid routes never forward images to the writer', () {
    for (final settings in [
      router.copyWith(openRouterModel: deepSeek),
      router.copyWith(
        openRouterModel: 'other/text',
        openRouterCustomSupportsVision: false,
      ),
      custom.copyWith(customAiSupportsVision: false),
    ]) {
      final text = resolveAiRoute(settings);
      expect(text.supportsVision, isFalse);
      expect(text.canUseHybrid, isFalse);
      expect(text.sendsImagesExternally(hasVisualMedia: true), isFalse);
      final enabled = settings.copyWith(aiHybridEnabled: true);
      final hybrid = resolveAiRoute(enabled);
      expect(hybrid.canUseHybrid, isTrue);
      expect(hybrid.externalImageHost, isNull);
      expect(hybrid.sendsImagesExternally(hasVisualMedia: true), isFalse);
      expect(
        resolveAiRoute(
          enabled.copyWith(aiBaseUrl: 'https://remote.example/v1'),
        ).canUseHybrid,
        isFalse,
      );
      expect(
        resolveAiRoute(enabled.copyWith(aiLocalVisionModel: ' ')).canUseHybrid,
        isFalse,
      );
    }
  });

  test('reserved Cloud preset cannot inherit a BYOK destination', () {
    final cloud = resolveAiRoute(
      custom.copyWith(aiProviderPreset: AiProviderPreset.finePostCloud),
    );
    expect(cloud.activeBaseUrl, isEmpty);
    expect(cloud.activeModel, isEmpty);
    expect(cloud.supportsVision, isTrue);
    expect(cloud.sendsImagesExternally(hasVisualMedia: true), isFalse);
  });

  test('generation metadata is optional and usage has value equality', () {
    AiUsageMetrics metrics() => AiUsageMetrics(
      promptTokens: 10,
      completionTokens: 5,
      totalTokens: 15,
      localVisionTokens: 30,
      durationMs: 750,
      usedHybridPipeline: true,
      providerPreset: AiProviderPreset.openRouter,
      modelUsed: deepSeek,
    );
    final legacy = VlmGenerationResult(drafts: {});
    expect(legacy.usage, isNull);
    expect(legacy.hybridSceneBrief, isNull);
    final result = VlmGenerationResult(
      drafts: {},
      usage: metrics(),
      hybridSceneBrief: 'Morning fog',
    );
    expect(result.hybridSceneBrief, 'Morning fog');
    expect(result.usage, metrics());
    expect(result.usage.hashCode, metrics().hashCode);
    for (final change in const [
      AiUsageMetrics(promptTokens: 1),
      AiUsageMetrics(completionTokens: 1),
      AiUsageMetrics(totalTokens: 1),
      AiUsageMetrics(localVisionTokens: 1),
      AiUsageMetrics(durationMs: 1),
      AiUsageMetrics(usedHybridPipeline: true),
      AiUsageMetrics(providerPreset: AiProviderPreset.custom),
      AiUsageMetrics(modelUsed: 'x'),
    ]) {
      expect(change, isNot(const AiUsageMetrics()));
    }
  });

  test('provider errors preserve optional retry information', () {
    const limited = VlmException(
      VlmErrorCode.rateLimited,
      'Slow down',
      statusCode: 429,
      retryAfter: Duration(seconds: 45),
    );
    expect(limited.statusCode, 429);
    expect(limited.retryAfter, const Duration(seconds: 45));
    for (final code in [
      VlmErrorCode.insufficientCredits,
      VlmErrorCode.visionNotSupported,
    ]) {
      final error = VlmException(code, 'Unavailable');
      expect(error.retryAfter, isNull);
      expect(error.isCancelled, isFalse);
    }
  });

  test(
    'legacy and preset-aware connection testers support local calls',
    () async {
      final ServiceConnectionTester legacy = _LegacyTester();
      final AiProviderConnectionTester tester = _ProviderTester();
      expect(
        (await legacy.testAi(baseUrl: defaultLocalOllamaBaseUrl)).ok,
        isTrue,
      );
      expect(
        (await tester.testAi(baseUrl: defaultLocalOllamaBaseUrl)).messageSafe,
        'local',
      );
      expect(
        (await tester.testAi(
          baseUrl: openRouterBaseUrl,
          preset: AiProviderPreset.openRouter,
        )).messageSafe,
        'openRouter',
      );
    },
  );
}
