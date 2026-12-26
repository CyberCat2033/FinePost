import 'package:meta/meta.dart';

enum PlatformKind { telegram, instagram, pinterest }

enum InstagramCropMode { original, crop4x5, crop1x1, fitWhite, fitBlur }

enum CaptionStylePreset {
  editorial,
  minimal,
  storytelling,
  photojournalism,
  custom,
}

enum CanvasModePreference { neutral, dynamicMaterialYou }

enum AppBrightnessPreference { dark, light, system }

enum StagingProviderKind { cloudflareR2, cloudflaredTunnel }

// Omitted nullable fields keep their value. An explicit null clears them.
enum _Field { omitted }

T? _replace<T>(Object? value, T? current) =>
    identical(value, _Field.omitted) ? current : value as T?;

@immutable
abstract class _Value {
  const _Value();

  List<Object?> get _fields;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! _Value || other.runtimeType != runtimeType) return false;
    final a = _fields;
    final b = other._fields;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(runtimeType, Object.hashAll(_fields));
}

final class ExifSummary extends _Value {
  const ExifSummary({
    this.cameraModel,
    this.lensModel,
    this.focalLengthMm,
    this.aperture,
    this.iso,
    this.hasGps = false,
  });

  final String? cameraModel;
  final String? lensModel;
  final double? focalLengthMm;
  final double? aperture;
  final int? iso;
  final bool hasGps;

  ExifSummary copyWith({
    Object? cameraModel = _Field.omitted,
    Object? lensModel = _Field.omitted,
    Object? focalLengthMm = _Field.omitted,
    Object? aperture = _Field.omitted,
    Object? iso = _Field.omitted,
    bool? hasGps,
  }) => ExifSummary(
    cameraModel: _replace(cameraModel, this.cameraModel),
    lensModel: _replace(lensModel, this.lensModel),
    focalLengthMm: _replace(focalLengthMm, this.focalLengthMm),
    aperture: _replace(aperture, this.aperture),
    iso: _replace(iso, this.iso),
    hasGps: hasGps ?? this.hasGps,
  );

  @override
  List<Object?> get _fields => [
    cameraModel,
    lensModel,
    focalLengthMm,
    aperture,
    iso,
    hasGps,
  ];
}

final class MediaItem extends _Value {
  MediaItem({
    required this.id,
    required this.sourcePath,
    required this.fileName,
    this.fileSizeBytes = 0,
    this.width = 0,
    this.height = 0,
    this.capturedAt,
    this.exif = const ExifSummary(),
    this.sha256,
    this.pHash,
    this.thumbnailPath,
    List<double>? embedding,
    this.embeddingModel,
    this.dominantColorHex,
    this.isDuplicate = false,
    this.duplicateNote,
    this.artAssetPath,
  }) : embedding = embedding == null ? null : List.unmodifiable(embedding);

  final String id;
  final String sourcePath;
  final String fileName;
  final int fileSizeBytes;
  final int width;
  final int height;
  final DateTime? capturedAt;
  final ExifSummary exif;
  final String? sha256;
  final String? pHash;
  final String? thumbnailPath;

  /// L2-normalized by the media adapter.
  final List<double>? embedding;
  final String? embeddingModel;
  final String? dominantColorHex;
  final bool isDuplicate;
  final String? duplicateNote;
  final String? artAssetPath;

  MediaItem copyWith({
    String? id,
    String? sourcePath,
    String? fileName,
    int? fileSizeBytes,
    int? width,
    int? height,
    Object? capturedAt = _Field.omitted,
    ExifSummary? exif,
    Object? sha256 = _Field.omitted,
    Object? pHash = _Field.omitted,
    Object? thumbnailPath = _Field.omitted,
    Object? embedding = _Field.omitted,
    Object? embeddingModel = _Field.omitted,
    Object? dominantColorHex = _Field.omitted,
    bool? isDuplicate,
    Object? duplicateNote = _Field.omitted,
    Object? artAssetPath = _Field.omitted,
  }) => MediaItem(
    id: id ?? this.id,
    sourcePath: sourcePath ?? this.sourcePath,
    fileName: fileName ?? this.fileName,
    fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
    width: width ?? this.width,
    height: height ?? this.height,
    capturedAt: _replace(capturedAt, this.capturedAt),
    exif: exif ?? this.exif,
    sha256: _replace(sha256, this.sha256),
    pHash: _replace(pHash, this.pHash),
    thumbnailPath: _replace(thumbnailPath, this.thumbnailPath),
    embedding: _replace(embedding, this.embedding),
    embeddingModel: _replace(embeddingModel, this.embeddingModel),
    dominantColorHex: _replace(dominantColorHex, this.dominantColorHex),
    isDuplicate: isDuplicate ?? this.isDuplicate,
    duplicateNote: _replace(duplicateNote, this.duplicateNote),
    artAssetPath: _replace(artAssetPath, this.artAssetPath),
  );

  @override
  List<Object?> get _fields => [
    id,
    sourcePath,
    fileName,
    fileSizeBytes,
    width,
    height,
    capturedAt,
    exif,
    sha256,
    pHash,
    thumbnailPath,
    embeddingModel,
    dominantColorHex,
    isDuplicate,
    duplicateNote,
    artAssetPath,
    embedding?.length,
    ...?embedding,
  ];
}

String _displayName(List<String> candidates) {
  for (final candidate in candidates) {
    final name = candidate.trim();
    if (name.isNotEmpty) return name;
  }
  return '';
}

final class PlatformAccount extends _Value {
  const PlatformAccount({
    required this.id,
    required this.platform,
    this.label = '',
    this.handle = '',
    this.externalId = '',
    this.appId = '',
    this.standardAccess = false,
    this.sessionExpiresAt = '',
    this.isDefault = false,
    this.sortOrder = 0,
  });

  final String id;
  final PlatformKind platform;
  final String label;
  final String handle;
  final String externalId;
  final String appId;
  final bool standardAccess;
  final String sessionExpiresAt;
  final bool isDefault;
  final int sortOrder;

  String get displayName => _displayName([label, handle, externalId, id]);

  PlatformAccount copyWith({
    String? id,
    PlatformKind? platform,
    String? label,
    String? handle,
    String? externalId,
    String? appId,
    bool? standardAccess,
    String? sessionExpiresAt,
    bool? isDefault,
    int? sortOrder,
  }) => PlatformAccount(
    id: id ?? this.id,
    platform: platform ?? this.platform,
    label: label ?? this.label,
    handle: handle ?? this.handle,
    externalId: externalId ?? this.externalId,
    appId: appId ?? this.appId,
    standardAccess: standardAccess ?? this.standardAccess,
    sessionExpiresAt: sessionExpiresAt ?? this.sessionExpiresAt,
    isDefault: isDefault ?? this.isDefault,
    sortOrder: sortOrder ?? this.sortOrder,
  );

  @override
  List<Object?> get _fields => [
    id,
    platform,
    label,
    handle,
    externalId,
    appId,
    standardAccess,
    sessionExpiresAt,
    isDefault,
    sortOrder,
  ];
}

final class TelegramChannel extends _Value {
  const TelegramChannel({
    required this.id,
    required this.accountId,
    required this.channelId,
    this.label = '',
    this.discussionGroupId = '',
    this.isDefault = false,
    this.sortOrder = 0,
  });

  final String id;
  final String accountId;
  final String channelId;
  final String label;
  final String discussionGroupId;
  final bool isDefault;
  final int sortOrder;

  String get displayName => _displayName([label, channelId, id]);
  bool get hasDiscussionGroup => discussionGroupId.trim().isNotEmpty;

  TelegramChannel copyWith({
    String? id,
    String? accountId,
    String? channelId,
    String? label,
    String? discussionGroupId,
    bool? isDefault,
    int? sortOrder,
  }) => TelegramChannel(
    id: id ?? this.id,
    accountId: accountId ?? this.accountId,
    channelId: channelId ?? this.channelId,
    label: label ?? this.label,
    discussionGroupId: discussionGroupId ?? this.discussionGroupId,
    isDefault: isDefault ?? this.isDefault,
    sortOrder: sortOrder ?? this.sortOrder,
  );

  @override
  List<Object?> get _fields => [
    id,
    accountId,
    channelId,
    label,
    discussionGroupId,
    isDefault,
    sortOrder,
  ];
}

final class AccountPreset extends _Value {
  const AccountPreset({
    required this.id,
    required this.name,
    this.telegramChannelId,
    this.instagramAccountId,
    this.pinterestAccountId,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final String? telegramChannelId;
  final String? instagramAccountId;
  final String? pinterestAccountId;
  final int sortOrder;

  AccountPreset copyWith({
    String? id,
    String? name,
    Object? telegramChannelId = _Field.omitted,
    Object? instagramAccountId = _Field.omitted,
    Object? pinterestAccountId = _Field.omitted,
    int? sortOrder,
  }) => AccountPreset(
    id: id ?? this.id,
    name: name ?? this.name,
    telegramChannelId: _replace(telegramChannelId, this.telegramChannelId),
    instagramAccountId: _replace(instagramAccountId, this.instagramAccountId),
    pinterestAccountId: _replace(pinterestAccountId, this.pinterestAccountId),
    sortOrder: sortOrder ?? this.sortOrder,
  );

  @override
  List<Object?> get _fields => [
    id,
    name,
    telegramChannelId,
    instagramAccountId,
    pinterestAccountId,
    sortOrder,
  ];
}

final class PlatformDraft extends _Value {
  PlatformDraft({
    required this.platform,
    this.accountId,
    this.telegramChannelId,
    this.enabled = false,
    this.caption = '',
    this.title = '',
    List<String> hashtags = const [],
    this.boardId,
    this.pinterestAllPhotos = false,
  }) : hashtags = List.unmodifiable(hashtags);

  final PlatformKind platform;
  final String? accountId;
  final String? telegramChannelId;
  final bool enabled;
  final String caption;
  final String title;
  final List<String> hashtags;
  final String? boardId;
  final bool pinterestAllPhotos;

  PlatformDraft copyWith({
    PlatformKind? platform,
    Object? accountId = _Field.omitted,
    Object? telegramChannelId = _Field.omitted,
    bool? enabled,
    String? caption,
    String? title,
    List<String>? hashtags,
    Object? boardId = _Field.omitted,
    bool? pinterestAllPhotos,
  }) => PlatformDraft(
    platform: platform ?? this.platform,
    accountId: _replace(accountId, this.accountId),
    telegramChannelId: _replace(telegramChannelId, this.telegramChannelId),
    enabled: enabled ?? this.enabled,
    caption: caption ?? this.caption,
    title: title ?? this.title,
    hashtags: hashtags ?? this.hashtags,
    boardId: _replace(boardId, this.boardId),
    pinterestAllPhotos: pinterestAllPhotos ?? this.pinterestAllPhotos,
  );

  @override
  List<Object?> get _fields => [
    platform,
    accountId,
    telegramChannelId,
    enabled,
    caption,
    title,
    boardId,
    pinterestAllPhotos,
    ...hashtags,
  ];
}

final class PostGroup extends _Value {
  PostGroup({
    required this.id,
    this.title = '',
    List<String> mediaIds = const [],
    this.coverMediaId,
    this.isManualLocked = false,
    this.sortOrder = 0,
    this.capturedAt,
    this.stylePreset = CaptionStylePreset.editorial,
    this.contextHint = '',
    this.tgAttachOriginals = false,
    this.igCropMode = InstagramCropMode.original,
    this.stripGps = true,
    this.includeExifInAi = false,
    Map<PlatformKind, PlatformDraft> drafts = const {},
    this.paletteSeed,
  }) : mediaIds = List.unmodifiable(mediaIds),
       drafts = Map.unmodifiable(drafts);

  final String id;
  final String title;
  final List<String> mediaIds;
  final String? coverMediaId;
  final bool isManualLocked;
  final int sortOrder;
  final DateTime? capturedAt;
  final CaptionStylePreset stylePreset;
  final String contextHint;
  final bool tgAttachOriginals;
  final InstagramCropMode igCropMode;
  final bool stripGps;
  final bool includeExifInAi;
  final Map<PlatformKind, PlatformDraft> drafts;
  final String? paletteSeed;

  PostGroup copyWith({
    String? id,
    String? title,
    List<String>? mediaIds,
    Object? coverMediaId = _Field.omitted,
    bool? isManualLocked,
    int? sortOrder,
    Object? capturedAt = _Field.omitted,
    CaptionStylePreset? stylePreset,
    String? contextHint,
    bool? tgAttachOriginals,
    InstagramCropMode? igCropMode,
    bool? stripGps,
    bool? includeExifInAi,
    Map<PlatformKind, PlatformDraft>? drafts,
    Object? paletteSeed = _Field.omitted,
  }) => PostGroup(
    id: id ?? this.id,
    title: title ?? this.title,
    mediaIds: mediaIds ?? this.mediaIds,
    coverMediaId: _replace(coverMediaId, this.coverMediaId),
    isManualLocked: isManualLocked ?? this.isManualLocked,
    sortOrder: sortOrder ?? this.sortOrder,
    capturedAt: _replace(capturedAt, this.capturedAt),
    stylePreset: stylePreset ?? this.stylePreset,
    contextHint: contextHint ?? this.contextHint,
    tgAttachOriginals: tgAttachOriginals ?? this.tgAttachOriginals,
    igCropMode: igCropMode ?? this.igCropMode,
    stripGps: stripGps ?? this.stripGps,
    includeExifInAi: includeExifInAi ?? this.includeExifInAi,
    drafts: drafts ?? this.drafts,
    paletteSeed: _replace(paletteSeed, this.paletteSeed),
  );

  @override
  List<Object?> get _fields => [
    id,
    title,
    coverMediaId,
    isManualLocked,
    sortOrder,
    capturedAt,
    stylePreset,
    contextHint,
    tgAttachOriginals,
    igCropMode,
    stripGps,
    includeExifInAi,
    paletteSeed,
    for (final platform in PlatformKind.values) drafts[platform],
    ...mediaIds,
  ];
}

final class PinterestBoard extends _Value {
  const PinterestBoard({
    required this.id,
    required this.name,
    this.accountId,
    this.description = '',
    this.privacy = '',
  });

  final String id;
  final String name;
  final String? accountId;
  final String description;
  final String privacy;

  PinterestBoard copyWith({
    String? id,
    String? name,
    Object? accountId = _Field.omitted,
    String? description,
    String? privacy,
  }) => PinterestBoard(
    id: id ?? this.id,
    name: name ?? this.name,
    accountId: _replace(accountId, this.accountId),
    description: description ?? this.description,
    privacy: privacy ?? this.privacy,
  );

  @override
  List<Object?> get _fields => [id, name, accountId, description, privacy];
}

final class AppSettings extends _Value {
  const AppSettings({
    this.canvasMode = CanvasModePreference.neutral,
    this.brightness = AppBrightnessPreference.dark,
    this.aiBaseUrl = 'http://127.0.0.1:11434/v1',
    this.aiModel = 'gemma4:e4b',
    this.clusteringSensitivity = 0.72,
    this.defaultStripGps = true,
    this.defaultIncludeExifInAi = false,
    this.defaultTgAttachOriginals = false,
    this.stagingProvider = StagingProviderKind.cloudflareR2,
    this.pinterestDefaultAllPhotos = false,
    this.localeCode = 'en',
    this.telegramChannelId = '',
    this.telegramDiscussionGroupId = '',
    this.instagramUserId = '',
    this.instagramAppId = '',
    this.r2AccountId = '',
    this.r2BucketName = '',
    this.r2PublicBaseUrl = '',
    this.cloudflaredBinaryPath = '',
    this.pinterestAppId = '',
    this.pinterestStandardAccess = false,
    this.instagramSessionExpiresAt = '',
    this.pinterestSessionExpiresAt = '',
    this.activePresetId,
  }) : assert(clusteringSensitivity >= 0 && clusteringSensitivity <= 1);

  final CanvasModePreference canvasMode;
  final AppBrightnessPreference brightness;
  final String aiBaseUrl;
  final String aiModel;
  final double clusteringSensitivity;
  final bool defaultStripGps;
  final bool defaultIncludeExifInAi;
  final bool defaultTgAttachOriginals;
  final StagingProviderKind stagingProvider;
  final bool pinterestDefaultAllPhotos;
  final String localeCode;
  final String telegramChannelId;
  final String telegramDiscussionGroupId;
  final String instagramUserId;
  final String instagramAppId;
  final String r2AccountId;
  final String r2BucketName;
  final String r2PublicBaseUrl;
  final String cloudflaredBinaryPath;
  final String pinterestAppId;
  final bool pinterestStandardAccess;
  final String instagramSessionExpiresAt;
  final String pinterestSessionExpiresAt;
  final String? activePresetId;

  AppSettings copyWith({
    CanvasModePreference? canvasMode,
    AppBrightnessPreference? brightness,
    String? aiBaseUrl,
    String? aiModel,
    double? clusteringSensitivity,
    bool? defaultStripGps,
    bool? defaultIncludeExifInAi,
    bool? defaultTgAttachOriginals,
    StagingProviderKind? stagingProvider,
    bool? pinterestDefaultAllPhotos,
    String? localeCode,
    String? telegramChannelId,
    String? telegramDiscussionGroupId,
    String? instagramUserId,
    String? instagramAppId,
    String? r2AccountId,
    String? r2BucketName,
    String? r2PublicBaseUrl,
    String? cloudflaredBinaryPath,
    String? pinterestAppId,
    bool? pinterestStandardAccess,
    String? instagramSessionExpiresAt,
    String? pinterestSessionExpiresAt,
    Object? activePresetId = _Field.omitted,
  }) => AppSettings(
    canvasMode: canvasMode ?? this.canvasMode,
    brightness: brightness ?? this.brightness,
    aiBaseUrl: aiBaseUrl ?? this.aiBaseUrl,
    aiModel: aiModel ?? this.aiModel,
    clusteringSensitivity: clusteringSensitivity ?? this.clusteringSensitivity,
    defaultStripGps: defaultStripGps ?? this.defaultStripGps,
    defaultIncludeExifInAi:
        defaultIncludeExifInAi ?? this.defaultIncludeExifInAi,
    defaultTgAttachOriginals:
        defaultTgAttachOriginals ?? this.defaultTgAttachOriginals,
    stagingProvider: stagingProvider ?? this.stagingProvider,
    pinterestDefaultAllPhotos:
        pinterestDefaultAllPhotos ?? this.pinterestDefaultAllPhotos,
    localeCode: localeCode ?? this.localeCode,
    telegramChannelId: telegramChannelId ?? this.telegramChannelId,
    telegramDiscussionGroupId:
        telegramDiscussionGroupId ?? this.telegramDiscussionGroupId,
    instagramUserId: instagramUserId ?? this.instagramUserId,
    instagramAppId: instagramAppId ?? this.instagramAppId,
    r2AccountId: r2AccountId ?? this.r2AccountId,
    r2BucketName: r2BucketName ?? this.r2BucketName,
    r2PublicBaseUrl: r2PublicBaseUrl ?? this.r2PublicBaseUrl,
    cloudflaredBinaryPath: cloudflaredBinaryPath ?? this.cloudflaredBinaryPath,
    pinterestAppId: pinterestAppId ?? this.pinterestAppId,
    pinterestStandardAccess:
        pinterestStandardAccess ?? this.pinterestStandardAccess,
    instagramSessionExpiresAt:
        instagramSessionExpiresAt ?? this.instagramSessionExpiresAt,
    pinterestSessionExpiresAt:
        pinterestSessionExpiresAt ?? this.pinterestSessionExpiresAt,
    activePresetId: _replace(activePresetId, this.activePresetId),
  );

  @override
  List<Object?> get _fields => [
    canvasMode,
    brightness,
    aiBaseUrl,
    aiModel,
    clusteringSensitivity,
    defaultStripGps,
    defaultIncludeExifInAi,
    defaultTgAttachOriginals,
    stagingProvider,
    pinterestDefaultAllPhotos,
    localeCode,
    telegramChannelId,
    telegramDiscussionGroupId,
    instagramUserId,
    instagramAppId,
    r2AccountId,
    r2BucketName,
    r2PublicBaseUrl,
    cloudflaredBinaryPath,
    pinterestAppId,
    pinterestStandardAccess,
    instagramSessionExpiresAt,
    pinterestSessionExpiresAt,
    activePresetId,
  ];
}

enum PublishTargetStatus {
  draft,
  queued,
  preparingMedia,
  staging,
  publishing,
  postActions,
  published,
  partialFailed,
  failed;

  bool get isInFlight => switch (this) {
    queued || preparingMedia || staging || publishing || postActions => true,
    _ => false,
  };

  bool get canRetry => this == failed || this == partialFailed;
}

enum CommentDeliveryStatus { notApplicable, pending, delivered, failed }

enum PublishRunStatus {
  draft,
  inProgress,
  published,
  partiallyPublished,
  failed,
}

final class PublishTargetState extends _Value {
  const PublishTargetState({
    required this.platform,
    this.accountId,
    this.destinationId,
    this.destinationLabel,
    this.destinationAddress,
    this.boardId,
    this.standardAccess,
    this.status = PublishTargetStatus.draft,
    this.remotePostId,
    this.remoteUrl,
    this.commentStatus = CommentDeliveryStatus.notApplicable,
    this.errorCode,
    this.errorMessageSafe,
    this.attemptCount = 1,
    this.detail,
    required this.updatedAt,
  });

  final PlatformKind platform;
  final String? accountId;
  final String? destinationId;
  final String? destinationLabel;
  final String? destinationAddress;
  final String? boardId;
  final bool? standardAccess;
  final PublishTargetStatus status;
  final String? remotePostId;
  final String? remoteUrl;
  final CommentDeliveryStatus commentStatus;
  final String? errorCode;
  final String? errorMessageSafe;
  final int attemptCount;
  final String? detail;
  final DateTime updatedAt;

  PublishTargetState copyWith({
    PlatformKind? platform,
    Object? accountId = _Field.omitted,
    Object? destinationId = _Field.omitted,
    Object? destinationLabel = _Field.omitted,
    Object? destinationAddress = _Field.omitted,
    Object? boardId = _Field.omitted,
    Object? standardAccess = _Field.omitted,
    PublishTargetStatus? status,
    Object? remotePostId = _Field.omitted,
    Object? remoteUrl = _Field.omitted,
    CommentDeliveryStatus? commentStatus,
    Object? errorCode = _Field.omitted,
    Object? errorMessageSafe = _Field.omitted,
    int? attemptCount,
    Object? detail = _Field.omitted,
    DateTime? updatedAt,
  }) => PublishTargetState(
    platform: platform ?? this.platform,
    accountId: _replace(accountId, this.accountId),
    destinationId: _replace(destinationId, this.destinationId),
    destinationLabel: _replace(destinationLabel, this.destinationLabel),
    destinationAddress: _replace(destinationAddress, this.destinationAddress),
    boardId: _replace(boardId, this.boardId),
    standardAccess: _replace(standardAccess, this.standardAccess),
    status: status ?? this.status,
    remotePostId: _replace(remotePostId, this.remotePostId),
    remoteUrl: _replace(remoteUrl, this.remoteUrl),
    commentStatus: commentStatus ?? this.commentStatus,
    errorCode: _replace(errorCode, this.errorCode),
    errorMessageSafe: _replace(errorMessageSafe, this.errorMessageSafe),
    attemptCount: attemptCount ?? this.attemptCount,
    detail: _replace(detail, this.detail),
    updatedAt: updatedAt ?? this.updatedAt,
  );

  @override
  List<Object?> get _fields => [
    platform,
    accountId,
    destinationId,
    destinationLabel,
    destinationAddress,
    boardId,
    standardAccess,
    status,
    remotePostId,
    remoteUrl,
    commentStatus,
    errorCode,
    errorMessageSafe,
    attemptCount,
    detail,
    updatedAt,
  ];
}

final class PublishRun extends _Value {
  PublishRun({
    required this.id,
    required this.groupId,
    this.groupTitle = '',
    this.photoCount = 0,
    this.tgAttachOriginals = false,
    required Map<PlatformKind, PublishTargetState> targets,
    required this.createdAt,
    this.completedAt,
  }) : targets = Map.unmodifiable(targets);

  final String id;
  final String groupId;
  final String groupTitle;
  final int photoCount;
  final bool tgAttachOriginals;
  final Map<PlatformKind, PublishTargetState> targets;
  final DateTime createdAt;
  final DateTime? completedAt;

  PublishRunStatus get overallStatus {
    final statuses = targets.values.map((target) => target.status);
    if (statuses.any((status) => status.isInFlight)) {
      return PublishRunStatus.inProgress;
    }
    if (statuses.every((status) => status == PublishTargetStatus.draft)) {
      return PublishRunStatus.draft;
    }
    if (statuses.every((status) => status == PublishTargetStatus.published)) {
      return PublishRunStatus.published;
    }
    if (statuses.contains(PublishTargetStatus.published) ||
        statuses.contains(PublishTargetStatus.partialFailed)) {
      return PublishRunStatus.partiallyPublished;
    }
    return PublishRunStatus.failed;
  }

  PublishRun copyWith({
    String? id,
    String? groupId,
    String? groupTitle,
    int? photoCount,
    bool? tgAttachOriginals,
    Map<PlatformKind, PublishTargetState>? targets,
    DateTime? createdAt,
    Object? completedAt = _Field.omitted,
  }) => PublishRun(
    id: id ?? this.id,
    groupId: groupId ?? this.groupId,
    groupTitle: groupTitle ?? this.groupTitle,
    photoCount: photoCount ?? this.photoCount,
    tgAttachOriginals: tgAttachOriginals ?? this.tgAttachOriginals,
    targets: targets ?? this.targets,
    createdAt: createdAt ?? this.createdAt,
    completedAt: _replace(completedAt, this.completedAt),
  );

  @override
  List<Object?> get _fields => [
    id,
    groupId,
    groupTitle,
    photoCount,
    tgAttachOriginals,
    createdAt,
    completedAt,
    for (final platform in PlatformKind.values) targets[platform],
  ];
}
