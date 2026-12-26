part of 'sqlite_workspace_repository.dart';

final _credential = RegExp(
  r'\b(?:[a-z_.-]*token|api[_-]?key|secret|password|app[_-]?secret|access[_-]?key(?:[_-]?id)?|signature)\s*[:=]\s*\S+|(?:^|\s)sk-[\w-]{16,}',
  caseSensitive: false,
);

Map<String, Object> _encodeSettings(AppSettings settings) {
  // Explicit allowlist. Newly introduced domain fields require an opt-in here.
  final values = <String, Object>{
    'canvasMode': settings.canvasMode.name,
    'brightness': settings.brightness.name,
    'aiBaseUrl': settings.aiBaseUrl,
    'aiModel': settings.aiModel,
    'clusteringSensitivity': settings.clusteringSensitivity,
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
  };
  for (final entry in values.entries) {
    final value = entry.value;
    if (SecretKeys.all.contains(entry.key) ||
        value is String &&
            (_redact(value) != value || _credential.hasMatch(value))) {
      throw const FormatException('Credentials must be stored in SecretVault.');
    }
  }
  if (settings.instagramAuthMode ==
          InstagramAuthMode.facebookBusinessSystemUser &&
      settings.instagramUserId.trim().isNotEmpty &&
      !RegExp(r'^\d+$').hasMatch(settings.instagramUserId.trim())) {
    throw const FormatException(
      'Unified Login Instagram account ID must contain digits only.',
    );
  }
  for (final url in [settings.aiBaseUrl, settings.r2PublicBaseUrl]) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException(
        'Expected a base URL without credentials, query or fragment.',
      );
    }
  }
  return values;
}

AppSettings _decodeSettings(Map<String, Object?> values) {
  const defaults = AppSettings();
  return AppSettings(
    canvasMode: CanvasModePreference.values.byName(
      values['canvasMode'] as String? ?? defaults.canvasMode.name,
    ),
    brightness: AppBrightnessPreference.values.byName(
      values['brightness'] as String? ?? defaults.brightness.name,
    ),
    aiBaseUrl: values['aiBaseUrl'] as String? ?? defaults.aiBaseUrl,
    aiModel: values['aiModel'] as String? ?? defaults.aiModel,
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
