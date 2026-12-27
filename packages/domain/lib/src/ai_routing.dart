import 'models.dart';
import 'secret_sanitizer.dart';

enum AiProviderPreset { local, openRouter, custom, finePostCloud }

const defaultLocalOllamaBaseUrl = 'http://127.0.0.1:11434/v1';
const defaultLocalLlamaServerBaseUrl = 'http://127.0.0.1:8080/v1';
const openRouterBaseUrl = 'https://openrouter.ai/api/v1';
const defaultOpenRouterModel = 'google/gemini-2.5-flash';
const defaultLocalVisionModel = 'gemma4:e2b';

final class AiModelOption {
  const AiModelOption({
    required this.id,
    required this.displayName,
    required this.supportsVision,
    this.isReasoning = false,
    this.providerPreset = AiProviderPreset.openRouter,
  });

  final String id;
  final String displayName;
  final bool supportsVision;
  final bool isReasoning;
  final AiProviderPreset providerPreset;
}

const curatedOpenRouterModels = [
  AiModelOption(
    id: defaultOpenRouterModel,
    displayName: 'Gemini 2.5 Flash',
    supportsVision: true,
  ),
  AiModelOption(
    id: 'qwen/qwen2.5-vl-72b-instruct',
    displayName: 'Qwen 2.5 VL',
    supportsVision: true,
  ),
  AiModelOption(
    id: 'openai/gpt-4o-mini',
    displayName: 'GPT-4o mini',
    supportsVision: true,
  ),
  AiModelOption(
    id: 'deepseek/deepseek-chat-v3',
    displayName: 'DeepSeek Chat V3',
    supportsVision: false,
  ),
  AiModelOption(
    id: 'deepseek/deepseek-reasoner',
    displayName: 'DeepSeek Reasoner',
    supportsVision: false,
    isReasoning: true,
  ),
];

bool? knownOpenRouterVision(String modelId) {
  final id = modelId.trim().toLowerCase();
  if (id.startsWith('deepseek/deepseek-chat') ||
      id.startsWith('deepseek/deepseek-r') ||
      id.startsWith('deepseek/deepseek-v3')) {
    return false;
  }
  return curatedOpenRouterModels
      .where((m) => m.id == id)
      .firstOrNull
      ?.supportsVision;
}

bool resolveModelSupportsVision(
  AiProviderPreset preset,
  String modelId, {
  bool customSupportsVision = true,
  bool? openRouterCustomSupportsVision,
  bool? discoveredVision,
}) => switch (preset) {
  AiProviderPreset.local || AiProviderPreset.finePostCloud => true,
  AiProviderPreset.custom => customSupportsVision,
  AiProviderPreset.openRouter =>
    discoveredVision != false &&
        (knownOpenRouterVision(modelId) ??
            discoveredVision ??
            openRouterCustomSupportsVision ??
            false),
};

bool isCloudBackedLocalModel(String modelId) => RegExp(
  r'[:-]cloud(?:$|[:@-])',
  caseSensitive: false,
).hasMatch(modelId.trim());

final _unsafeAiText = RegExp(
  r'[\s\x00-\x1f\x7f-\x9f]|(?:^|[/.:])(?:sk-|ghp_|github_pat_|pina_|pinr_|IGAA|IGQV|EAAG|AIza|eyJ)[\w-]{12,}|(?:^|/)[a-f0-9]{32,64}(?:$|/)',
  caseSensitive: false,
);

bool _safeAiText(String value) =>
    !_unsafeAiText.hasMatch(value) && SecretSanitizer.redact(value) == value;

bool validateAiModel(String value) =>
    value.isNotEmpty &&
    value.length <= 512 &&
    _safeAiText(value) &&
    !value.contains('[REDACTED]') &&
    !RegExp(r'[?#@=&\\]|://').hasMatch(value);

Uri? _aiUri(String value) {
  if (value.isEmpty ||
      value.length > 2048 ||
      value.contains('\\') ||
      value.contains('@') ||
      !_safeAiText(value)) {
    return null;
  }
  try {
    final uri = Uri.parse(value);
    if ((uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty ||
        uri.host.contains('%') ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.port < 1 ||
        uri.port > 65535 ||
        !_safeAiText(Uri.decodeComponent(value))) {
      return null;
    }
    return uri;
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
}

String normalizeAiOrigin(String baseUrl) {
  final uri = _aiUri(baseUrl.trim());
  if (uri == null) return '';
  final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
  return '${uri.scheme}://$host:${uri.port}';
}

bool validateAiBaseUrl(String baseUrl) {
  final uri = _aiUri(baseUrl);
  return uri != null && (uri.scheme == 'https' || isLoopbackAiUrl(baseUrl));
}

bool isLoopbackAiUrl(String baseUrl) {
  final value = baseUrl.trim();
  if (value == '::1' || value == '[::1]') return true;
  final host = Uri.tryParse(value.contains('://') ? value : '//$value')?.host;
  if (host == null || host.isEmpty) return false;
  if (host == 'localhost' || host == '::1') return true;
  // A DNS name such as 127.0.0.1.example.org is not a loopback address.
  if (!host.startsWith('127.')) return false;
  try {
    // Avoid ambiguous octal forms that some socket resolvers reject.
    return Uri.parseIPv4Address(host).join('.') == host;
  } on FormatException {
    return false;
  }
}

String aiHostDisplay(String baseUrl) {
  final value = baseUrl.trim();
  final host = Uri.tryParse(value)?.host;
  if (host != null && host.isNotEmpty) return SecretSanitizer.redact(host);
  // A partially typed URL may still contain credentials.
  if (value.contains('@')) return '';
  return SecretSanitizer.redact(value.split(RegExp(r'[?#]')).first);
}

final class AiUsageMetrics {
  const AiUsageMetrics({
    this.promptTokens = 0,
    this.completionTokens = 0,
    this.totalTokens = 0,
    this.localVisionTokens = 0,
    this.durationMs = 0,
    this.usedHybridPipeline = false,
    this.providerPreset = AiProviderPreset.local,
    this.modelUsed = '',
  });

  final int promptTokens;
  final int completionTokens;
  final int totalTokens;
  final int localVisionTokens;
  final int durationMs;
  final bool usedHybridPipeline;
  final AiProviderPreset providerPreset;
  final String modelUsed;

  @override
  bool operator ==(Object other) =>
      other is AiUsageMetrics &&
      promptTokens == other.promptTokens &&
      completionTokens == other.completionTokens &&
      totalTokens == other.totalTokens &&
      localVisionTokens == other.localVisionTokens &&
      durationMs == other.durationMs &&
      usedHybridPipeline == other.usedHybridPipeline &&
      providerPreset == other.providerPreset &&
      modelUsed == other.modelUsed;

  @override
  int get hashCode => Object.hash(
    promptTokens,
    completionTokens,
    totalTokens,
    localVisionTokens,
    durationMs,
    usedHybridPipeline,
    providerPreset,
    modelUsed,
  );
}

final class AiRoute {
  const AiRoute._({
    required this.activeBaseUrl,
    required this.activeModel,
    required this.supportsVision,
    required this.canUseHybrid,
    required this.externalImageHost,
  });

  final String activeBaseUrl;
  final String activeModel;
  final bool supportsVision;
  final bool canUseHybrid;
  final String? externalImageHost;

  bool sendsImagesExternally({required bool hasVisualMedia}) =>
      hasVisualMedia && externalImageHost != null;
}

AiRoute resolveAiRoute(AppSettings settings, {bool? discoveredVision}) {
  final preset = settings.aiProviderPreset;
  final (url, model) = switch (preset) {
    AiProviderPreset.local => (settings.aiBaseUrl, settings.aiModel),
    AiProviderPreset.openRouter => (
      openRouterBaseUrl,
      settings.openRouterModel,
    ),
    AiProviderPreset.custom => (
      settings.customAiBaseUrl,
      settings.customAiModel,
    ),
    // Reserved for the managed proxy. Never substitute a BYOK endpoint.
    AiProviderPreset.finePostCloud => ('', ''),
  };
  final vision = resolveModelSupportsVision(
    preset,
    model,
    customSupportsVision: settings.customAiSupportsVision,
    openRouterCustomSupportsVision: settings.openRouterCustomSupportsVision,
    discoveredVision: discoveredVision,
  );
  final valid =
      validateAiBaseUrl(url) &&
      (preset != AiProviderPreset.local || isLoopbackAiUrl(url));
  final external = switch (preset) {
    AiProviderPreset.openRouter => true,
    AiProviderPreset.custom => url.trim().isNotEmpty && !isLoopbackAiUrl(url),
    AiProviderPreset.local || AiProviderPreset.finePostCloud => false,
  };
  return AiRoute._(
    activeBaseUrl: valid ? url : '',
    activeModel: model,
    supportsVision: vision,
    canUseHybrid:
        !vision &&
        settings.aiHybridEnabled &&
        valid &&
        validateAiModel(settings.aiLocalVisionModel) &&
        !isCloudBackedLocalModel(settings.aiLocalVisionModel) &&
        validateAiBaseUrl(settings.aiBaseUrl) &&
        isLoopbackAiUrl(settings.aiBaseUrl),
    externalImageHost: valid && vision && external ? aiHostDisplay(url) : null,
  );
}
