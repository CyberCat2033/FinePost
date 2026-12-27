import 'dart:async';

import 'ai_routing.dart';
import 'burst_culler.dart';
import 'duplicate_detector.dart';
import 'models.dart';
import 'multilingual.dart';
import 'scheduling.dart';
import 'video.dart';
import 'watermark.dart';

abstract interface class CancelToken {
  factory CancelToken() = _CancelToken;

  bool get isCancelled;
  Future<void> get onCancel;
  void cancel();
}

final class _CancelToken implements CancelToken {
  final _cancelled = Completer<void>();

  @override
  bool get isCancelled => _cancelled.isCompleted;

  @override
  Future<void> get onCancel => _cancelled.future;

  @override
  void cancel() {
    if (!isCancelled) _cancelled.complete();
  }
}

final class ConnectionCheckResult {
  ConnectionCheckResult({
    required this.ok,
    required this.messageSafe,
    this.accessTier,
    List<String> discoveredModels = const <String>[],
    Map<String, String> metadata = const <String, String>{},
  }) : discoveredModels = List.unmodifiable(discoveredModels),
       metadata = Map.unmodifiable(metadata);

  final bool ok;
  final String messageSafe;
  final String? accessTier;
  final List<String> discoveredModels;
  bool? visionFor(String model) =>
      bool.tryParse(metadata['vision:$model'] ?? '');
  final Map<String, String> metadata;
}

abstract interface class ServiceConnectionTester {
  Future<ConnectionCheckResult> testAi({
    required String baseUrl,
    String? apiKey,
  });
  Future<ConnectionCheckResult> testTelegram({
    required String botToken,
    String channelId = '',
  });
  Future<ConnectionCheckResult> testInstagram({
    required String accessToken,
    String userId = '',
    InstagramAuthMode authMode = InstagramAuthMode.instagramLogin,
  });
  Future<ConnectionCheckResult> testR2({
    required String accountId,
    required String bucketName,
    required String publicBaseUrl,
    required String accessKeyId,
    required String secretAccessKey,
  });
  Future<ConnectionCheckResult> testCloudflared({String binaryPath = ''});
  Future<ConnectionCheckResult> testPinterest({
    String accessToken = '',
    String appId = '',
    String appSecret = '',
    bool standardAccess = false,
  });
}

/// Opt-in signature for provider-aware probes. Existing implementations of
/// [ServiceConnectionTester] can keep their original override.
abstract interface class AiProviderConnectionTester
    implements ServiceConnectionTester {
  @override
  Future<ConnectionCheckResult> testAi({
    required String baseUrl,
    String? apiKey,
    AiProviderPreset preset = AiProviderPreset.local,
  });
}

final class PublishJob {
  PublishJob({
    required this.runId,
    required PostGroup group,
    required List<MediaItem> mediaItems,
    required Map<PlatformKind, PublishTargetState> targets,
    this.skipOversizedTelegramOriginals = false,
    bool hadMediaBeforeCulling = false,
  }) : hadMediaBeforeCulling = hadMediaBeforeCulling || mediaItems.isNotEmpty,
       group = _activeGroup(group, mediaItems),
       mediaItems = List.unmodifiable(activeMediaItems(mediaItems)),
       targets = Map.unmodifiable({
         for (final entry in targets.entries)
           if (entry.value.status == PublishTargetStatus.queued)
             entry.key: entry.value,
       });

  // Keep the publisher's cover and membership consistent without changing the draft.
  static PostGroup _activeGroup(PostGroup group, List<MediaItem> items) {
    final excluded = {
      for (final item in items)
        if (item.isCulled) item.id,
    };
    if (excluded.isEmpty) return group;
    final ids = group.mediaIds.where((id) => !excluded.contains(id)).toList();
    return group.copyWith(
      mediaIds: ids,
      coverMediaId: excluded.contains(group.coverMediaId)
          ? ids.firstOrNull
          : group.coverMediaId,
    );
  }

  final String runId;
  final PostGroup group;
  final List<MediaItem> mediaItems;
  final bool hadMediaBeforeCulling;
  final bool skipOversizedTelegramOriginals;

  /// Only queued targets are dispatched. A remotePostId means post-actions only.
  final Map<PlatformKind, PublishTargetState> targets;
}

/// Original callback shape, accepted by adapters for existing listeners.
typedef LegacyPublishProgressCallback =
    void Function(
      PublishTargetStatus status, {
      String? detail,
      String? destinationId,
      String? remotePostId,
      List<String>? remotePostIds,
      bool? isSandbox,
      String? remoteUrl,
      CommentDeliveryStatus? commentStatus,
    });

typedef PublishProgressCallback =
    void Function(
      PublishTargetStatus status, {
      String? detail,
      String? destinationId,
      String? intermediateUploadId,
      bool clearIntermediateUploadId,
      String? remotePostId,
      List<String>? remotePostIds,
      bool? isSandbox,
      String? remoteUrl,
      CommentDeliveryStatus? commentStatus,
    });

final class PlatformPublishResult {
  const PlatformPublishResult({
    required this.platform,
    required this.status,
    this.destinationId,
    this.intermediateUploadId,
    this.remotePostId,
    this.isSandbox,
    this.remotePostIds = const <String>[],
    this.remoteUrl,
    this.commentStatus = CommentDeliveryStatus.notApplicable,
    this.detail,
    this.errorCode,
    this.errorMessageSafe,
  });

  final PlatformKind platform;
  final PublishTargetStatus status;
  final String? destinationId;
  final String? intermediateUploadId;
  final String? remotePostId;
  final bool? isSandbox;
  final List<String> remotePostIds;
  final String? remoteUrl;
  final CommentDeliveryStatus commentStatus;
  final String? detail;
  final String? errorCode;
  final String? errorMessageSafe;
}

abstract interface class PlatformPublisher {
  PlatformKind get kind;
  Future<ConnectionCheckResult> testConnection();
  Future<PlatformPublishResult> publish(
    PublishJob job,
    CancelToken cancelToken, {
    covariant LegacyPublishProgressCallback? onProgress,
  });
}

final class AnalyticsFetchRequest {
  const AnalyticsFetchRequest({
    required this.run,
    required this.target,
    this.accountId,
    this.snapshot,
  });

  final PublishRun run;
  final PublishTargetState target;
  final String? accountId;
  final PublishedPostSnapshot? snapshot;
}

abstract interface class PlatformAnalyticsProvider {
  PlatformKind get kind;
  Future<PlatformMetricsSnapshot> fetchMetrics(
    AnalyticsFetchRequest request,
    CancelToken cancelToken,
  );
}

abstract interface class PinterestBoardCatalog {
  Future<List<PinterestBoard>> listBoards({
    String? accountId,
    CancelToken? cancelToken,
  });
}

final class StagedMediaHandle {
  const StagedMediaHandle({required this.publicUrl, required this.cleanupKey});

  final Uri publicUrl;
  final String cleanupKey;
}

abstract interface class MediaStagingProvider {
  StagingProviderKind get kind;
  Future<StagedMediaHandle> stageFile(String path, CancelToken cancelToken);
  Future<void> deleteStaged(StagedMediaHandle handle);
  Future<void> dispose();
}

enum VlmGenerationTarget { allPlatforms, singlePlatform, hashtagsOnly }

enum VlmErrorCode {
  cancelled,
  invalidConfig,
  unreachable,
  timeout,
  unauthorized,
  modelNotFound,
  httpError,
  invalidResponse,
  emptyResponse,
  imagePrepFailed,
  rateLimited,
  insufficientCredits,
  visionNotSupported,
}

final class VlmException implements Exception {
  const VlmException(
    this.code,
    this.messageSafe, {
    this.statusCode,
    this.retryAfter,
  });

  final VlmErrorCode code;
  final String messageSafe;
  final int? statusCode;
  final Duration? retryAfter;

  bool get isCancelled => code == VlmErrorCode.cancelled;

  @override
  String toString() => 'VlmException(${code.name}: $messageSafe)';
}

abstract final class VlmFrameSelector {
  static const int defaultMaxFrames = 4;

  /// Picks up to [maxFrames] representative frames (cover first, then evenly
  /// spaced across the remaining filmstrip order).
  static List<MediaItem> select(
    PostGroup group,
    List<MediaItem> orderedPhotos, {
    int maxFrames = defaultMaxFrames,
  }) {
    if (orderedPhotos.isEmpty || maxFrames <= 0) return const <MediaItem>[];
    MediaItem? cover;
    if (group.coverMediaId != null) {
      for (final item in orderedPhotos) {
        if (item.id == group.coverMediaId) {
          cover = item;
          break;
        }
      }
    }
    cover ??= orderedPhotos.first;
    final rest = <MediaItem>[
      for (final item in orderedPhotos)
        if (item.id != cover.id) item,
    ];
    if (maxFrames == 1 || rest.isEmpty) return <MediaItem>[cover];
    final need = maxFrames - 1;
    if (rest.length <= need) return <MediaItem>[cover, ...rest];
    if (need == 1) return <MediaItem>[cover, rest[rest.length ~/ 2]];
    return <MediaItem>[
      cover,
      for (var i = 0; i < need; i++)
        rest[(i * (rest.length - 1) / (need - 1)).round()],
    ];
  }
}

typedef CaptionGenerationRequest = VlmGenerationRequest;

final class VlmGenerationRequest {
  VlmGenerationRequest({
    required this.group,
    required List<List<int>> images,
    this.localeCode = 'en',
    Map<PlatformKind, PlatformLanguageConfig> platformLanguages = const {},
    List<ExifSummary> exif = const [],
    List<PinterestBoard> boards = const [],
    this.target = VlmGenerationTarget.allPlatforms,
    this.targetPlatform,
    this.totalMediaCount,
  }) : assert(
         target != VlmGenerationTarget.singlePlatform || targetPlatform != null,
         'targetPlatform is required for singlePlatform generation',
       ),
       assert(
         target != VlmGenerationTarget.hashtagsOnly ||
             targetPlatform != PlatformKind.telegram,
         'Telegram does not use a separate hashtags field',
       ),
       images = List.unmodifiable(images.map(List<int>.unmodifiable)),
       platformLanguages = Map.unmodifiable(platformLanguages),
       exif = group.includeExifInAi ? List.unmodifiable(exif) : const [],
       boards = List.unmodifiable(boards);

  final PostGroup group;

  /// In-memory JPEG previews prepared by the media adapter (long edge ≤768 px).
  final List<List<int>> images;
  final String localeCode;
  final Map<PlatformKind, PlatformLanguageConfig> platformLanguages;
  final List<ExifSummary> exif;
  final List<PinterestBoard> boards;
  final VlmGenerationTarget target;
  final PlatformKind? targetPlatform;
  final int? totalMediaCount;
}

final class VlmGenerationResult {
  VlmGenerationResult({
    required Map<PlatformKind, PlatformDraft> drafts,
    this.modelUsed,
    this.usage,
    this.hybridSceneBrief,
  }) : drafts = Map.unmodifiable(drafts);

  final Map<PlatformKind, PlatformDraft> drafts;
  final String? modelUsed;
  final AiUsageMetrics? usage;
  final String? hybridSceneBrief;
}

abstract interface class VlmClient {
  Future<List<String>> listModels();
  Future<ConnectionCheckResult> testConnection();
  Future<VlmGenerationResult> generateDrafts(
    VlmGenerationRequest request,
    CancelToken cancelToken,
  );
}

abstract final class SecretKeys {
  static const telegramBotToken = 'telegram.bot_token';
  static const instagramAccessToken = 'instagram.access_token';
  static const instagramSystemUserAccessToken =
      'instagram.system_user_access_token';
  static const instagramAppSecret = 'instagram.app_secret';
  static const r2AccessKeyId = 'r2.access_key_id';
  static const r2SecretAccessKey = 'r2.secret_access_key';
  static const pinterestAppSecret = 'pinterest.app_secret';
  static const pinterestAccessToken = 'pinterest.access_token';
  static const pinterestRefreshToken = 'pinterest.refresh_token';
  static const aiApiKey = 'ai.api_key';
  static const openRouterApiKey = 'ai.openrouter.api_key';
  static const customAiApiKey = 'ai.custom.api_key';

  static String? aiOriginKey(String key) => switch (key) {
    aiApiKey => 'ai.local.api_key_origin',
    customAiApiKey => 'ai.custom.api_key_origin',
    _ => null,
  };

  static String? aiApiKeyFor(AiProviderPreset preset) => switch (preset) {
    AiProviderPreset.local => aiApiKey,
    AiProviderPreset.openRouter => openRouterApiKey,
    AiProviderPreset.custom => customAiApiKey,
    AiProviderPreset.finePostCloud => null,
  };

  static String instagramTokenFor(InstagramAuthMode mode) => switch (mode) {
    InstagramAuthMode.instagramLogin => instagramAccessToken,
    InstagramAuthMode.facebookBusinessSystemUser =>
      instagramSystemUserAccessToken,
  };

  static const List<String> all = [
    telegramBotToken,
    instagramAccessToken,
    instagramSystemUserAccessToken,
    instagramAppSecret,
    r2AccessKeyId,
    r2SecretAccessKey,
    pinterestAppSecret,
    pinterestAccessToken,
    pinterestRefreshToken,
    aiApiKey,
    openRouterApiKey,
    customAiApiKey,
  ];

  static final _accountId = RegExp(r'^[A-Za-z0-9_-]{1,64}$');
  static final _scopedKey = RegExp(
    r'^(?:telegram\.account\.[A-Za-z0-9_-]{1,64}\.bot_token|'
    r'instagram\.account\.[A-Za-z0-9_-]{1,64}\.(?:access_token|system_user_access_token|app_secret)|'
    r'pinterest\.account\.[A-Za-z0-9_-]{1,64}\.(?:app_secret|access_token|refresh_token))$',
  );

  static String _checkedId(String accountId) {
    if (!_accountId.hasMatch(accountId)) {
      throw ArgumentError.value(accountId, 'accountId', 'Invalid account ID');
    }
    return accountId;
  }

  static String telegramBotTokenFor(String accountId) =>
      'telegram.account.${_checkedId(accountId)}.bot_token';

  static String instagramAccessTokenFor(String accountId) =>
      'instagram.account.${_checkedId(accountId)}.access_token';

  static String instagramSystemUserAccessTokenFor(String accountId) =>
      'instagram.account.${_checkedId(accountId)}.system_user_access_token';

  static String instagramTokenForAccount(
    String accountId,
    InstagramAuthMode mode,
  ) => switch (mode) {
    InstagramAuthMode.instagramLogin => instagramAccessTokenFor(accountId),
    InstagramAuthMode.facebookBusinessSystemUser =>
      instagramSystemUserAccessTokenFor(accountId),
  };

  static String instagramAppSecretFor(String accountId) =>
      'instagram.account.${_checkedId(accountId)}.app_secret';

  static String pinterestAppSecretFor(String accountId) =>
      'pinterest.account.${_checkedId(accountId)}.app_secret';

  static String pinterestAccessTokenFor(String accountId) =>
      'pinterest.account.${_checkedId(accountId)}.access_token';

  static String pinterestRefreshTokenFor(String accountId) =>
      'pinterest.account.${_checkedId(accountId)}.refresh_token';

  static List<String> keysForAccount(PlatformKind platform, String accountId) =>
      switch (platform) {
        PlatformKind.telegram => [telegramBotTokenFor(accountId)],
        PlatformKind.instagram => [
          instagramAccessTokenFor(accountId),
          instagramSystemUserAccessTokenFor(accountId),
          instagramAppSecretFor(accountId),
        ],
        PlatformKind.pinterest => [
          pinterestAppSecretFor(accountId),
          pinterestAccessTokenFor(accountId),
          pinterestRefreshTokenFor(accountId),
        ],
      };

  static bool isSecretKey(String key) =>
      all.contains(key) || _scopedKey.hasMatch(key);
}

abstract interface class SecretVault {
  String get backendName;
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Future<bool> containsKey(String key);
}

abstract interface class WorkspaceRepository {
  Future<List<MediaItem>> loadMediaItems();
  Future<void> saveMediaItems(List<MediaItem> items);
  Future<void> deleteMediaItem(String mediaId);
  Future<void> replaceWorkspace({
    required List<MediaItem> mediaItems,
    required List<PostGroup> groups,
  });
  Future<List<PostGroup>> loadGroups();
  Future<void> saveGroup(PostGroup group);
  Future<void> deleteGroup(String groupId);
  Future<AppSettings> loadSettings();
  Future<void> saveSettings(AppSettings settings);
  Future<List<PlatformAccount>> loadAccounts();
  Future<void> saveAccount(PlatformAccount account);
  Future<void> deleteAccount(String accountId);
  Future<List<TelegramChannel>> loadTelegramChannels();
  Future<void> saveTelegramChannel(TelegramChannel channel);
  Future<void> deleteTelegramChannel(String channelId);
  Future<List<AccountPreset>> loadAccountPresets();
  Future<void> saveAccountPreset(AccountPreset preset);
  Future<void> deleteAccountPreset(String presetId);
  Future<List<ScheduledPost>> loadScheduledPosts();

  /// Unconditional upsert. For edits and recovery use [updateScheduledPostIfUnchanged].
  Future<void> saveScheduledPost(ScheduledPost post);

  /// Returns false if the row disappeared or its status, revision or owner changed.
  Future<bool> updateScheduledPostIfUnchanged(
    ScheduledPost updated, {
    required ScheduledPostStatus expectedStatus,
    required DateTime expectedUpdatedAtUtc,
    String? expectedClaimedBy,
  });

  /// Automatic timers must supply the deadline they were armed for.
  /// Only the caller that successfully claims a post may dispatch it.
  Future<bool> claimScheduledPost(
    String scheduleId, {
    required String instanceId,
    required DateTime claimedAtUtc,
    DateTime? expectedScheduledAtUtc,
    Duration graceWindow = SchedulePlanner.defaultGraceWindow,
    bool allowMissed = false,
  });
  Future<void> deleteScheduledPost(String scheduleId);

  Future<List<PublishRun>> loadPublishHistory();
  Future<PublishRun?> findLatestPublishRunByScheduleId(String scheduleId);

  /// Inserts the run, targets and optional snapshot atomically. IDs must be new.
  Future<void> createPublishRun(
    PublishRun run, {
    PublishedPostSnapshot? snapshot,
  });
  Future<void> savePublishRun(PublishRun run);
  Future<Map<String, String>> loadPublishSearchIndex();
  Future<PublishedPostSnapshot?> loadPublishSnapshot(String runId);
  Future<void> savePublishSnapshot(PublishedPostSnapshot snapshot);
  Future<List<PlatformMetricsSnapshot>> loadMetricSnapshots(String runId);
  Future<void> saveMetricSnapshots(
    String runId,
    List<PlatformMetricsSnapshot> snapshots,
  );
  Future<Map<String, List<PlatformMetricsSnapshot>>> loadLatestMetricsByRun();
  Future<List<PublishedHashRecord>> loadPublishedHashes();
  Future<void> savePublishedHashes(List<PublishedHashRecord> records);
  Future<List<PinterestBoard>> loadCachedBoards({String? accountId});
  Future<void> saveCachedBoards(
    List<PinterestBoard> boards, {
    String? accountId,
  });
  Future<void> close();
}

/// Supported image file extensions for MVP import (no `.jxl`).
const Set<String> supportedImageExtensions = <String>{
  'jpg',
  'jpeg',
  'png',
  'webp',
};

final class MediaImportRequest {
  MediaImportRequest({
    required List<String> sourcePaths,
    required this.thumbnailCacheDir,
    this.thumbnailMaxEdge = 480,
    this.siglipModelPath,
  }) : sourcePaths = List.unmodifiable(sourcePaths);

  final List<String> sourcePaths;
  final String thumbnailCacheDir;
  final int thumbnailMaxEdge;
  final String? siglipModelPath;
}

final class MediaProbeResult {
  MediaProbeResult({
    required this.sourcePath,
    required this.fileName,
    this.kind = MediaKind.photo,
    this.video,
    this.fileSizeBytes = 0,
    this.width = 0,
    this.height = 0,
    this.capturedAt,
    this.exif = const ExifSummary(),
    this.sha256,
    this.pHash,
    this.sharpnessScore,
    this.thumbnailPath,
    List<double>? embedding,
    this.embeddingModel,
    this.dominantColorHex,
    this.error,
  }) : embedding = embedding == null ? null : List.unmodifiable(embedding);

  final String sourcePath;
  final String fileName;
  final MediaKind kind;
  final VideoMetadata? video;
  final int fileSizeBytes;
  final int width;
  final int height;
  final DateTime? capturedAt;
  final ExifSummary exif;
  final String? sha256;
  final String? pHash;
  final double? sharpnessScore;
  final String? thumbnailPath;
  final List<double>? embedding;
  final String? embeddingModel;
  final String? dominantColorHex;
  final String? error;

  bool get ok => error == null;
}

abstract interface class VideoMediaClient {
  /// Never probe hardware unless explicitly requested.
  Future<VideoToolStatus> detectTools({
    String? ffmpegPath,
    String? ffprobePath,
    bool probeHardware = false,
  });

  Future<MediaProbeResult> probeVideo(
    String sourcePath, {
    required String thumbnailCacheDir,
    int coverTimestampMs = 0,
    int maxKeyframeEdge = 768,
    int keyframeCount = 4,
    CancelToken? cancelToken,
  });

  Future<String> extractPosterFrame(
    String sourcePath, {
    required String outputPath,
    required int timestampMs,
    int maxEdge = 1080,
    CancelToken? cancelToken,
  });

  Future<List<String>> extractKeyframes(
    String sourcePath, {
    required String outputDir,
    int maxFrames = 4,
    int maxEdge = 768,
    CancelToken? cancelToken,
  });

  Future<VideoTranscodeResult> transcodeForPlatform(
    VideoTranscodeRequest request, {
    CancelToken? cancelToken,
  });
}

enum MediaExportCropMode {
  original,
  crop4x5,
  crop1x1,
  crop191x1,
  fitWhite,
  fitBlur;

  static MediaExportCropMode fromInstagramCropMode(InstagramCropMode mode) =>
      switch (mode) {
        InstagramCropMode.original => MediaExportCropMode.original,
        InstagramCropMode.crop4x5 => MediaExportCropMode.crop4x5,
        InstagramCropMode.crop1x1 => MediaExportCropMode.crop1x1,
        InstagramCropMode.fitWhite => MediaExportCropMode.fitWhite,
        InstagramCropMode.fitBlur => MediaExportCropMode.fitBlur,
      };
}

final class MediaExportRequest {
  const MediaExportRequest({
    required this.sourcePath,
    required this.outputPath,
    this.cropMode = MediaExportCropMode.original,
    this.stripGps = true,
    this.maxEdge = 1440,
    this.jpegQuality = 90,
    this.watermark,
  });

  final String sourcePath;
  final String outputPath;
  final MediaExportCropMode cropMode;
  final bool stripGps;
  final int maxEdge;
  final int jpegQuality;
  final WatermarkConfig? watermark;
}

final class MediaExportResult {
  const MediaExportResult({
    required this.outputPath,
    required this.width,
    required this.height,
    required this.fileSizeBytes,
    required this.gpsStripped,
  });

  final String outputPath;
  final int width;
  final int height;
  final int fileSizeBytes;
  final bool gpsStripped;
}

final class CropRect {
  const CropRect({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  final int x;
  final int y;
  final int width;
  final int height;
}

enum SiglipModelState { notDownloaded, downloading, ready, error }

final class SiglipModelStatus {
  const SiglipModelStatus({
    required this.state,
    required this.modelId,
    this.modelPath,
    this.bytesDownloaded = 0,
    this.totalBytes,
    this.errorMessage,
  });

  final SiglipModelState state;
  final String modelId;
  final String? modelPath;
  final int bytesDownloaded;
  final int? totalBytes;
  final String? errorMessage;

  double? get progress => totalBytes == null || totalBytes! <= 0
      ? null
      : (bytesDownloaded / totalBytes!).clamp(0.0, 1.0);
}

/// The exporter could not confirm application of a requested watermark.
abstract interface class WatermarkUnavailableException implements Exception {}

abstract interface class MediaCoreClient {
  bool get isNativeAvailable;
  String get engineVersion;

  Future<List<MediaProbeResult>> importBatch(
    MediaImportRequest request, {
    CancelToken? cancelToken,
    void Function(int done, int total)? onProgress,
  });

  Future<List<int>> prepareVlmImage(
    String sourcePath, {
    int maxEdge = 768,
    int jpegQuality = 82,
  });

  Future<MediaExportResult> exportForPlatform(MediaExportRequest request);

  Future<List<double>?> computeEmbedding(
    String sourcePath, {
    String? siglipModelPath,
  });

  Future<SiglipModelStatus> getSiglipStatus();

  Future<SiglipModelStatus> downloadSiglipModel({
    CancelToken? cancelToken,
    void Function(int downloaded, int? total)? onProgress,
  });

  void dispose();
}
