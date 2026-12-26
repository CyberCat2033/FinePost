import 'dart:async';

import 'models.dart';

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
  const ConnectionCheckResult({
    required this.ok,
    required this.messageSafe,
    this.accessTier,
  });

  final bool ok;
  final String messageSafe;
  final String? accessTier;
}

final class PublishJob {
  PublishJob({
    required this.runId,
    required this.group,
    required List<MediaItem> mediaItems,
    required Map<PlatformKind, PublishTargetState> targets,
  }) : mediaItems = List.unmodifiable(mediaItems),
       targets = Map.unmodifiable({
         for (final entry in targets.entries)
           if (entry.value.status == PublishTargetStatus.queued)
             entry.key: entry.value,
       });

  final String runId;
  final PostGroup group;
  final List<MediaItem> mediaItems;

  /// Only queued targets are dispatched. A remotePostId means post-actions only.
  final Map<PlatformKind, PublishTargetState> targets;
}

final class PlatformPublishResult {
  const PlatformPublishResult({
    required this.platform,
    required this.status,
    this.remotePostId,
    this.remoteUrl,
    this.commentStatus = CommentDeliveryStatus.notApplicable,
    this.errorCode,
    this.errorMessageSafe,
  });

  final PlatformKind platform;
  final PublishTargetStatus status;
  final String? remotePostId;
  final String? remoteUrl;
  final CommentDeliveryStatus commentStatus;
  final String? errorCode;
  final String? errorMessageSafe;
}

abstract interface class PlatformPublisher {
  PlatformKind get kind;
  Future<ConnectionCheckResult> testConnection();
  Future<PlatformPublishResult> publish(
    PublishJob job,
    CancelToken cancelToken,
  );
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

final class VlmGenerationRequest {
  VlmGenerationRequest({
    required this.group,
    required List<List<int>> images,
    this.localeCode = 'en',
    List<ExifSummary> exif = const [],
    List<PinterestBoard> boards = const [],
  }) : images = List.unmodifiable(images.map(List<int>.unmodifiable)),
       exif = group.includeExifInAi ? List.unmodifiable(exif) : const [],
       boards = List.unmodifiable(boards);

  final PostGroup group;

  /// In-memory JPEG previews prepared by the media adapter (long edge ≤768 px).
  final List<List<int>> images;
  final String localeCode;
  final List<ExifSummary> exif;
  final List<PinterestBoard> boards;
}

final class VlmGenerationResult {
  VlmGenerationResult({required Map<PlatformKind, PlatformDraft> drafts})
    : drafts = Map.unmodifiable(drafts);

  final Map<PlatformKind, PlatformDraft> drafts;
}

abstract interface class VlmClient {
  Future<List<String>> listModels();
  Future<ConnectionCheckResult> testConnection();
  Future<VlmGenerationResult> generateDrafts(
    VlmGenerationRequest request,
    CancelToken cancelToken,
  );
}

abstract interface class SecretVault {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Future<bool> containsKey(String key);
}

abstract interface class WorkspaceRepository {
  Future<List<PostGroup>> loadGroups();
  Future<void> saveGroup(PostGroup group);
  Future<void> deleteGroup(String groupId);
  Future<AppSettings> loadSettings();
  Future<void> saveSettings(AppSettings settings);
  Future<List<PublishRun>> loadPublishHistory();
  Future<void> savePublishRun(PublishRun run);
  Future<List<PinterestBoard>> loadCachedBoards();
}
