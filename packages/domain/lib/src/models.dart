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

enum InstagramAuthMode { instagramLogin, facebookBusinessSystemUser }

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

final class PlatformDraft extends _Value {
  PlatformDraft({
    required this.platform,
    this.enabled = false,
    this.caption = '',
    this.title = '',
    List<String> hashtags = const [],
    this.boardId,
    this.pinterestAllPhotos = false,
  }) : hashtags = List.unmodifiable(hashtags);

  final PlatformKind platform;
  final bool enabled;
  final String caption;
  final String title;
  final List<String> hashtags;
  final String? boardId;
  final bool pinterestAllPhotos;

  PlatformDraft copyWith({
    PlatformKind? platform,
    bool? enabled,
    String? caption,
    String? title,
    List<String>? hashtags,
    Object? boardId = _Field.omitted,
    bool? pinterestAllPhotos,
  }) => PlatformDraft(
    platform: platform ?? this.platform,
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
    this.description = '',
    this.privacy = '',
  });

  final String id;
  final String name;
  final String description;
  final String privacy;

  PinterestBoard copyWith({
    String? id,
    String? name,
    String? description,
    String? privacy,
  }) => PinterestBoard(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    privacy: privacy ?? this.privacy,
  );

  @override
  List<Object?> get _fields => [id, name, description, privacy];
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
    this.instagramAuthMode = InstagramAuthMode.instagramLogin,
    this.r2AccountId = '',
    this.r2BucketName = '',
    this.r2PublicBaseUrl = '',
    this.cloudflaredBinaryPath = '',
    this.pinterestAppId = '',
    this.pinterestStandardAccess = false,
    this.instagramSessionExpiresAt = '',
    this.pinterestSessionExpiresAt = '',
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
  final InstagramAuthMode instagramAuthMode;
  final String r2AccountId;
  final String r2BucketName;
  final String r2PublicBaseUrl;
  final String cloudflaredBinaryPath;
  final String pinterestAppId;
  final bool pinterestStandardAccess;
  final String instagramSessionExpiresAt;
  final String pinterestSessionExpiresAt;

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
    InstagramAuthMode? instagramAuthMode,
    String? r2AccountId,
    String? r2BucketName,
    String? r2PublicBaseUrl,
    String? cloudflaredBinaryPath,
    String? pinterestAppId,
    bool? pinterestStandardAccess,
    String? instagramSessionExpiresAt,
    String? pinterestSessionExpiresAt,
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
    instagramAuthMode: instagramAuthMode ?? this.instagramAuthMode,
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
    instagramAuthMode,
    r2AccountId,
    r2BucketName,
    r2PublicBaseUrl,
    cloudflaredBinaryPath,
    pinterestAppId,
    pinterestStandardAccess,
    instagramSessionExpiresAt,
    pinterestSessionExpiresAt,
  ];
}

final class PublishedMediaSnapshot extends _Value {
  const PublishedMediaSnapshot({
    required this.mediaId,
    required this.fileName,
    required this.sourcePath,
    this.previewPath,
    this.artAssetPath,
    this.width = 0,
    this.height = 0,
    this.sha256,
    this.position = 0,
  });

  final String mediaId;
  final String fileName;
  final String sourcePath;
  final String? previewPath;
  final String? artAssetPath;
  final int width;
  final int height;
  final String? sha256;
  final int position;

  @override
  List<Object?> get _fields => [
    mediaId,
    fileName,
    sourcePath,
    previewPath,
    artAssetPath,
    width,
    height,
    sha256,
    position,
  ];
}

final class PublishedTargetSnapshot extends _Value {
  PublishedTargetSnapshot({
    required this.platform,
    this.caption = '',
    this.title = '',
    List<String> hashtags = const [],
    this.boardId,
    this.boardName,
    this.pinterestAllPhotos = false,
    this.tgAttachOriginals = false,
    this.igCropMode = InstagramCropMode.original,
  }) : hashtags = List.unmodifiable(hashtags);

  final PlatformKind platform;
  final String caption;
  final String title;
  final List<String> hashtags;
  final String? boardId;
  final String? boardName;
  final bool pinterestAllPhotos;
  final bool tgAttachOriginals;
  final InstagramCropMode igCropMode;

  @override
  List<Object?> get _fields => [
    platform,
    caption,
    title,
    boardId,
    boardName,
    pinterestAllPhotos,
    tgAttachOriginals,
    igCropMode,
    ...hashtags,
  ];
}

final class PublishedPostSnapshot extends _Value {
  PublishedPostSnapshot({
    required this.runId,
    this.groupTitle = '',
    this.paletteSeed,
    required this.capturedAt,
    List<PublishedMediaSnapshot> media = const [],
    Map<PlatformKind, PublishedTargetSnapshot> targets = const {},
  }) : media = List.unmodifiable(media),
       targets = Map.unmodifiable(targets);

  final String runId;
  final String groupTitle;
  final String? paletteSeed;
  final DateTime capturedAt;
  final List<PublishedMediaSnapshot> media;
  final Map<PlatformKind, PublishedTargetSnapshot> targets;

  @override
  List<Object?> get _fields => [
    runId,
    groupTitle,
    paletteSeed,
    capturedAt,
    for (final platform in PlatformKind.values) targets[platform],
    ...media,
  ];
}

enum MetricAvailability {
  available,
  unsupported,
  permissionDenied,
  sandbox,
  failed,
  notSynced,
}

final class PlatformMetricsSnapshot extends _Value {
  const PlatformMetricsSnapshot({
    required this.platform,
    required this.availability,
    required this.capturedAt,
    this.batchId,
    this.views,
    this.reach,
    this.likes,
    this.comments,
    this.saves,
    this.shares,
    this.clicks,
    this.outboundClicks,
    this.subscribers,
    this.noteSafe,
    this.errorCode,
  });

  final PlatformKind platform;
  final MetricAvailability availability;
  final DateTime capturedAt;
  final String? batchId;
  final int? views;
  final int? reach;
  final int? likes;
  final int? comments;
  final int? saves;
  final int? shares;
  final int? clicks;
  final int? outboundClicks;
  final int? subscribers;
  final String? noteSafe;
  final String? errorCode;

  int? get primaryExposure => views ?? reach;

  bool get hasAnyMetric =>
      primaryExposure != null ||
      likes != null ||
      comments != null ||
      saves != null ||
      shares != null ||
      clicks != null ||
      outboundClicks != null ||
      subscribers != null;

  @override
  List<Object?> get _fields => [
    platform,
    availability,
    capturedAt,
    batchId,
    views,
    reach,
    likes,
    comments,
    saves,
    shares,
    clicks,
    outboundClicks,
    subscribers,
    noteSafe,
    errorCode,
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
  PublishTargetState({
    required this.platform,
    this.status = PublishTargetStatus.draft,
    this.remotePostId,
    this.destinationId,
    this.isSandbox,
    List<String> remotePostIds = const <String>[],
    this.remoteUrl,
    this.commentStatus = CommentDeliveryStatus.notApplicable,
    this.errorCode,
    this.errorMessageSafe,
    this.attemptCount = 1,
    this.detail,
    required this.updatedAt,
  }) : remotePostIds = List.unmodifiable(remotePostIds);

  final PlatformKind platform;
  final PublishTargetStatus status;
  final String? remotePostId;
  final String? destinationId;
  final bool? isSandbox;
  final List<String> remotePostIds;
  final String? remoteUrl;
  final CommentDeliveryStatus commentStatus;
  final String? errorCode;
  final String? errorMessageSafe;
  final int attemptCount;
  final String? detail;
  final DateTime updatedAt;

  bool get isSandboxTier => isSandbox ?? (detail == 'pin_published_trial');

  List<String> get effectiveRemotePostIds {
    if (remotePostIds.isNotEmpty || remotePostId == null) return remotePostIds;
    return List.unmodifiable(
      remotePostId!
          .split(',')
          .map((id) => id.trim())
          .where((id) => id.isNotEmpty),
    );
  }

  PublishTargetState copyWith({
    PlatformKind? platform,
    PublishTargetStatus? status,
    Object? remotePostId = _Field.omitted,
    Object? destinationId = _Field.omitted,
    Object? isSandbox = _Field.omitted,
    List<String>? remotePostIds,
    Object? remoteUrl = _Field.omitted,
    CommentDeliveryStatus? commentStatus,
    Object? errorCode = _Field.omitted,
    Object? errorMessageSafe = _Field.omitted,
    int? attemptCount,
    Object? detail = _Field.omitted,
    DateTime? updatedAt,
  }) => PublishTargetState(
    platform: platform ?? this.platform,
    status: status ?? this.status,
    remotePostId: _replace(remotePostId, this.remotePostId),
    destinationId: _replace(destinationId, this.destinationId),
    isSandbox: _replace(isSandbox, this.isSandbox),
    remotePostIds: remotePostIds ?? this.remotePostIds,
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
    status,
    remotePostId,
    remoteUrl,
    commentStatus,
    errorCode,
    errorMessageSafe,
    attemptCount,
    detail,
    updatedAt,
    destinationId,
    isSandbox,
    ...remotePostIds,
  ];
}

final class PublishRun extends _Value {
  PublishRun({
    required this.id,
    required this.groupId,
    this.groupTitle = '',
    this.photoCount = 0,
    this.coverPreviewPath,
    this.coverArtAssetPath,
    this.paletteSeed,
    this.tgAttachOriginals = false,
    required Map<PlatformKind, PublishTargetState> targets,
    required this.createdAt,
    this.completedAt,
  }) : targets = Map.unmodifiable(targets);

  final String id;
  final String groupId;
  final String groupTitle;
  final int photoCount;
  final String? coverPreviewPath;
  final String? coverArtAssetPath;
  final String? paletteSeed;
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
    Object? coverPreviewPath = _Field.omitted,
    Object? coverArtAssetPath = _Field.omitted,
    Object? paletteSeed = _Field.omitted,
    bool? tgAttachOriginals,
    Map<PlatformKind, PublishTargetState>? targets,
    DateTime? createdAt,
    Object? completedAt = _Field.omitted,
  }) => PublishRun(
    id: id ?? this.id,
    groupId: groupId ?? this.groupId,
    groupTitle: groupTitle ?? this.groupTitle,
    photoCount: photoCount ?? this.photoCount,
    coverPreviewPath: _replace(coverPreviewPath, this.coverPreviewPath),
    coverArtAssetPath: _replace(coverArtAssetPath, this.coverArtAssetPath),
    paletteSeed: _replace(paletteSeed, this.paletteSeed),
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
    coverPreviewPath,
    coverArtAssetPath,
    paletteSeed,
    tgAttachOriginals,
    createdAt,
    completedAt,
    for (final platform in PlatformKind.values) targets[platform],
  ];
}
