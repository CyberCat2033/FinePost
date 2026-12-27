part of 'sqlite_workspace_repository.dart';

// Only the updater writes these keys, independently of AppSettings.
const _updateKeys = "'autoCheckUpdates','notifyUpdates','appUpdateState'";

final _rawCredential = RegExp(
  r'^(?:[0-9a-fA-F]{32,64}$|IGAA|IGQV|EAAG|pina_|pinr_|ghp_|github_pat_)',
);

final _r2AccountId = RegExp(r'^[0-9a-f]{32}$');
final _r2SecretPrefix = RegExp(
  r'^(?:IG|EAA|botToken|Bearer\b|ghp_|github_pat_|pina_|pinr_)',
  caseSensitive: false,
);

final _credential = RegExp(
  r'\b(?:[a-z_.-]*token|api[_-]?key|secret|password|app[_-]?secret|access[_-]?key(?:[_-]?id)?|signature)\s*[:=]\s*(\S+)'
  r'|\b(?:sk-|pina_|pinr_|IGAA|IGQ|EAA)[\w-]{16,}'
  r'|\b\d{6,12}:[\w-]{20,}',
  caseSensitive: false,
);

String? _checkedMetadata(String? value) {
  if (_redact(value) != value) {
    throw const FormatException('Credentials must be stored in SecretVault.');
  }
  return value;
}

void _validateInstagramId(InstagramAuthMode mode, String id) {
  if (mode == InstagramAuthMode.facebookBusinessSystemUser &&
      !RegExp(r'^\d+$').hasMatch(id)) {
    throw const FormatException(
      'Unified Login Instagram account ID must contain digits only.',
    );
  }
}

bool _validBaseUrl(String value) {
  final uri = Uri.tryParse(value);
  return uri != null &&
      uri.userInfo.isEmpty &&
      !uri.hasQuery &&
      !uri.hasFragment;
}

Map<String, Object> _encodeSettings(AppSettings settings) {
  _checkedMetadata(settings.videoExport.ffmpegPath);
  _checkedMetadata(settings.videoExport.ffprobePath);
  _checkedMetadata(settings.defaultWatermark.text);
  _checkedMetadata(settings.defaultWatermark.logoPath);
  for (final config in settings.defaultCaptionLanguages.values) {
    _checkedMetadata(config.bilingualSeparator);
  }
  // Explicit allowlist. Newly introduced domain fields require an opt-in here.
  final values = <String, Object>{
    'canvasMode': settings.canvasMode.name,
    'brightness': settings.brightness.name,
    'aiBaseUrl': settings.aiBaseUrl,
    'aiModel': settings.aiModel,
    'aiProviderPreset': settings.aiProviderPreset.name,
    'openRouterModel': settings.openRouterModel,
    'openRouterCustomSupportsVision': settings.openRouterCustomSupportsVision,
    // Older versions wrote true by default, without an explicit model opt-in.
    if (settings.openRouterCustomSupportsVision)
      'openRouterVisionModel': settings.openRouterModel,
    'customAiBaseUrl': settings.customAiBaseUrl,
    'customAiModel': settings.customAiModel,
    'customAiSupportsVision': settings.customAiSupportsVision,
    'aiHybridEnabled': settings.aiHybridEnabled,
    'aiLocalVisionModel': settings.aiLocalVisionModel,
    'aiCloudImagePrivacyAccepted': settings.aiCloudImagePrivacyAccepted,
    'clusteringSensitivity': settings.clusteringSensitivity,
    'defaultWatermark': settings.defaultWatermark.toJson(),
    'videoExport': settings.videoExport.toJson(),
    'defaultCaptionLanguages': {
      for (final entry in settings.defaultCaptionLanguages.entries)
        entry.key.name: entry.value.toJson(),
    },
    'cullBlurThreshold': settings.cullBlurThreshold,
    'cullBurstHammingThreshold': settings.cullBurstHammingThreshold,
    'defaultStripGps': settings.defaultStripGps,
    'defaultIncludeExifInAi': settings.defaultIncludeExifInAi,
    'defaultTgAttachOriginals': settings.defaultTgAttachOriginals,
    'stagingProvider': settings.stagingProvider.name,
    'pinterestDefaultAllPhotos': settings.pinterestDefaultAllPhotos,
    'localeCode': settings.localeCode,
    'telegramChannelId': settings.telegramChannelId,
    'telegramDiscussionGroupId': settings.telegramDiscussionGroupId,
    'instagramUserId': settings.instagramUserId,
    'instagramAppId': settings.instagramAppId,
    'instagramAuthMode': settings.instagramAuthMode.name,
    'r2AccountId': settings.r2AccountId,
    'r2BucketName': settings.r2BucketName,
    'r2PublicBaseUrl': settings.r2PublicBaseUrl,
    'cloudflaredBinaryPath': settings.cloudflaredBinaryPath,
    'pinterestAppId': settings.pinterestAppId,
    'pinterestStandardAccess': settings.pinterestStandardAccess,
    'instagramSessionExpiresAt': settings.instagramSessionExpiresAt,
    'pinterestSessionExpiresAt': settings.pinterestSessionExpiresAt,
    'activePresetId': ?settings.activePresetId,
  };
  for (final entry in values.entries) {
    if (SecretKeys.isSecretKey(entry.key)) {
      throw const FormatException('Credentials must be stored in SecretVault.');
    }
    if (entry.value case final String value) {
      if (entry.key == 'r2AccountId') {
        // Only this public identifier may look like a 32-digit hex secret.
        if (_r2AccountId.hasMatch(value)) continue;
        if (_r2SecretPrefix.hasMatch(value.trim())) {
          throw const FormatException(
            'Credentials must be stored in SecretVault.',
          );
        }
      }
      _checkedMetadata(value);
    }
  }
  if (settings.instagramUserId.isNotEmpty) {
    _validateInstagramId(settings.instagramAuthMode, settings.instagramUserId);
  }
  if (!_validBaseUrl(settings.r2PublicBaseUrl) ||
      [
        settings.aiBaseUrl,
        settings.customAiBaseUrl,
      ].any((url) => url.isNotEmpty && !validateAiBaseUrl(url))) {
    throw const FormatException('Invalid or insecure base URL.');
  }
  for (final id in [
    settings.aiModel,
    settings.openRouterModel,
    settings.customAiModel,
    settings.aiLocalVisionModel,
  ]) {
    if (id.isNotEmpty && !validateAiModel(id)) {
      throw const FormatException('Invalid AI model ID.');
    }
  }
  return values;
}

AppSettings _decodeSettings(Map<String, Object?> values) {
  const defaults = AppSettings();
  String aiString(String key, String fallback, {bool baseUrl = false}) {
    final value = values[key];
    if (value is! String ||
        _redact(value) != value ||
        (value.isNotEmpty &&
            !(baseUrl ? validateAiBaseUrl(value) : validateAiModel(value)))) {
      return fallback;
    }
    return value;
  }

  bool aiFlag(String key, bool fallback) {
    final value = values[key];
    return value is bool ? value : fallback;
  }

  final languages = values['defaultCaptionLanguages'];
  final blur = _number(values['cullBlurThreshold']);
  final hamming = values['cullBurstHammingThreshold'];
  final activePresetId = values['activePresetId'] as String?;
  return AppSettings(
    activePresetId: activePresetId == '' ? null : activePresetId,
    videoExport:
        _decodeObject(values['videoExport'], VideoExportSettings.fromJson) ??
        defaults.videoExport,
    defaultWatermark:
        _decodeObject(values['defaultWatermark'], WatermarkConfig.fromJson) ??
        defaults.defaultWatermark,
    defaultCaptionLanguages: Map.unmodifiable({
      if (languages is Map<String, Object?>)
        for (final platform in PlatformKind.values)
          platform: ?_decodeObject(
            languages[platform.name],
            PlatformLanguageConfig.fromJson,
          ),
    }),
    cullBlurThreshold: blur != null && blur >= 0
        ? blur
        : defaults.cullBlurThreshold,
    cullBurstHammingThreshold: hamming is int && hamming >= 0 && hamming <= 64
        ? hamming
        : defaults.cullBurstHammingThreshold,
    canvasMode: CanvasModePreference.values.byName(
      values['canvasMode'] as String? ?? defaults.canvasMode.name,
    ),
    brightness: AppBrightnessPreference.values.byName(
      values['brightness'] as String? ?? defaults.brightness.name,
    ),
    aiBaseUrl: aiString('aiBaseUrl', defaults.aiBaseUrl, baseUrl: true),
    aiModel: aiString('aiModel', defaults.aiModel),
    aiProviderPreset:
        AiProviderPreset.values
            .where((preset) => preset.name == values['aiProviderPreset'])
            .firstOrNull ??
        defaults.aiProviderPreset,
    openRouterModel: aiString('openRouterModel', defaults.openRouterModel),
    openRouterCustomSupportsVision:
        values['openRouterVisionModel'] == values['openRouterModel'] &&
        aiFlag(
          'openRouterCustomSupportsVision',
          defaults.openRouterCustomSupportsVision,
        ),
    customAiBaseUrl: aiString(
      'customAiBaseUrl',
      defaults.customAiBaseUrl,
      baseUrl: true,
    ),
    customAiModel: aiString('customAiModel', defaults.customAiModel),
    customAiSupportsVision: aiFlag(
      'customAiSupportsVision',
      defaults.customAiSupportsVision,
    ),
    aiHybridEnabled: aiFlag('aiHybridEnabled', defaults.aiHybridEnabled),
    aiLocalVisionModel: aiString(
      'aiLocalVisionModel',
      defaults.aiLocalVisionModel,
    ),
    aiCloudImagePrivacyAccepted: aiFlag(
      'aiCloudImagePrivacyAccepted',
      defaults.aiCloudImagePrivacyAccepted,
    ),
    clusteringSensitivity:
        values['clusteringSensitivity'] as double? ??
        defaults.clusteringSensitivity,
    defaultStripGps:
        values['defaultStripGps'] as bool? ?? defaults.defaultStripGps,
    defaultIncludeExifInAi:
        values['defaultIncludeExifInAi'] as bool? ??
        defaults.defaultIncludeExifInAi,
    defaultTgAttachOriginals:
        values['defaultTgAttachOriginals'] as bool? ??
        defaults.defaultTgAttachOriginals,
    stagingProvider: StagingProviderKind.values.byName(
      values['stagingProvider'] as String? ?? defaults.stagingProvider.name,
    ),
    pinterestDefaultAllPhotos:
        values['pinterestDefaultAllPhotos'] as bool? ??
        defaults.pinterestDefaultAllPhotos,
    localeCode: values['localeCode'] as String? ?? defaults.localeCode,
    telegramChannelId:
        values['telegramChannelId'] as String? ?? defaults.telegramChannelId,
    telegramDiscussionGroupId:
        values['telegramDiscussionGroupId'] as String? ??
        defaults.telegramDiscussionGroupId,
    instagramUserId:
        values['instagramUserId'] as String? ?? defaults.instagramUserId,
    instagramAppId:
        values['instagramAppId'] as String? ?? defaults.instagramAppId,
    instagramAuthMode: InstagramAuthMode.values.byName(
      values['instagramAuthMode'] as String? ?? defaults.instagramAuthMode.name,
    ),
    r2AccountId: values['r2AccountId'] as String? ?? defaults.r2AccountId,
    r2BucketName: values['r2BucketName'] as String? ?? defaults.r2BucketName,
    r2PublicBaseUrl:
        values['r2PublicBaseUrl'] as String? ?? defaults.r2PublicBaseUrl,
    cloudflaredBinaryPath:
        values['cloudflaredBinaryPath'] as String? ??
        defaults.cloudflaredBinaryPath,
    pinterestAppId:
        values['pinterestAppId'] as String? ?? defaults.pinterestAppId,
    pinterestStandardAccess:
        values['pinterestStandardAccess'] as bool? ??
        defaults.pinterestStandardAccess,
    instagramSessionExpiresAt:
        values['instagramSessionExpiresAt'] as String? ??
        defaults.instagramSessionExpiresAt,
    pinterestSessionExpiresAt:
        values['pinterestSessionExpiresAt'] as String? ??
        defaults.pinterestSessionExpiresAt,
  );
}
