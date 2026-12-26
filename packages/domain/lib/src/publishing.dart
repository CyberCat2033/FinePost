import 'models.dart';
import 'video.dart';

enum VideoIssue {
  telegramOver50MiB,
  singleVideoRequired,
  unsupportedReelFormat,
  missingMetadata,
  tooShort,
  tooLong,
  missingPoster,
}

final class VideoValidation {
  VideoValidation(Set<VideoIssue> issues, {this.requiresTranscode = false})
    : issues = Set.unmodifiable(issues);

  final Set<VideoIssue> issues;

  /// The oversized source is eligible only after export within the limit.
  final bool requiresTranscode;

  bool get isEligible =>
      issues.isEmpty ||
      (requiresTranscode &&
          issues.length == 1 &&
          issues.contains(VideoIssue.telegramOver50MiB));
}

abstract final class PlatformRules {
  static const telegramMaxFileBytes = 50 * 1024 * 1024;
  static const telegramMaxFileSizeBytes = telegramMaxFileBytes;
  static const instagramReelMinDurationMs = 3000;
  static const pinterestVideoMinDurationMs = 4000;
  static const maxReelOrPinDurationMs = 900000;

  static bool isPlatformEligible(
    PlatformKind platform, {
    required bool hasMedia,
    List<MediaItem>? mediaItems,
    VideoExportSettings videoExport = const VideoExportSettings(),
  }) {
    if (!(mediaItems?.isNotEmpty ?? hasMedia)) {
      return platform == PlatformKind.telegram;
    }
    return mediaItems == null ||
        validateVideo(
          platform,
          mediaItems,
          videoExport: videoExport,
        ).isEligible;
  }

  /// Pass the selected, active media. Photo-only and text posts have no video issues.
  static VideoValidation validateVideo(
    PlatformKind platform,
    List<MediaItem> items, {
    VideoExportSettings videoExport = const VideoExportSettings(),
  }) {
    final videos = items.where((item) => item.isVideo);
    if (videos.isEmpty) return VideoValidation({});
    if (videos.any((v) => (v.video?.durationMs ?? 0) <= 0)) {
      return VideoValidation({VideoIssue.missingMetadata});
    }
    if (platform == PlatformKind.telegram) {
      final oversized = videos.any(
        (v) => v.fileSizeBytes > telegramMaxFileBytes,
      );
      return VideoValidation(
        {if (oversized) VideoIssue.telegramOver50MiB},
        requiresTranscode:
            oversized && videoExport.autoTranscodeTelegramOver50Mb,
      );
    }
    if (items.length != 1) {
      return VideoValidation({VideoIssue.singleVideoRequired});
    }

    final item = items.single;
    final reel = platform == PlatformKind.instagram;
    final name = item.fileName.toLowerCase();
    final duration = item.video!.durationMs;
    final minimum = reel
        ? instagramReelMinDurationMs
        : pinterestVideoMinDurationMs;
    return VideoValidation({
      if (reel && !name.endsWith('.mp4') && !name.endsWith('.mov'))
        VideoIssue.unsupportedReelFormat,
      if (!reel && (item.thumbnailPath?.trim().isEmpty ?? true))
        VideoIssue.missingPoster,
      if (duration < minimum)
        VideoIssue.tooShort
      else if (duration > maxReelOrPinDurationMs)
        VideoIssue.tooLong,
    });
  }

  static List<MediaItem> findOversizedTelegramOriginals(
    Iterable<MediaItem> items,
  ) => [
    for (final item in items)
      if (item.fileSizeBytes > telegramMaxFileSizeBytes) item,
  ];
}

final class PublishTargetBinding {
  const PublishTargetBinding({
    this.accountId,
    this.destinationId,
    this.destinationLabel,
    this.destinationAddress,
    this.instagramAuthMode,
    this.boardId,
    this.standardAccess,
  });

  final String? accountId;
  final String? destinationId;
  final String? destinationLabel;
  final String? destinationAddress;
  final InstagramAuthMode? instagramAuthMode;
  final String? boardId;
  final bool? standardAccess;
}

abstract final class PublishStateMachine {
  static List<PlatformKind> eligibleTargets(PostGroup group) => [
    for (final platform in PlatformKind.values)
      if (group.drafts[platform]?.enabled == true &&
          PlatformRules.isPlatformEligible(
            platform,
            hasMedia: group.mediaIds.isNotEmpty,
          ))
        platform,
  ];

  static PublishRun planInitialRun(
    PostGroup group, {
    required String runId,
    required DateTime now,
    Map<PlatformKind, PublishTargetBinding> targetBindings = const {},
  }) {
    final attachOriginals =
        group.tgAttachOriginals && group.mediaIds.isNotEmpty;
    final targets = <PlatformKind, PublishTargetState>{};
    for (final platform in eligibleTargets(group)) {
      final binding = targetBindings[platform];
      final draft = group.drafts[platform];
      final isTelegram = platform == PlatformKind.telegram;
      targets[platform] = PublishTargetState(
        platform: platform,
        accountId: binding?.accountId ?? draft?.accountId,
        destinationId:
            binding?.destinationId ??
            (isTelegram ? draft?.telegramChannelId : null),
        destinationLabel: binding?.destinationLabel,
        destinationAddress: binding?.destinationAddress,
        instagramAuthMode: binding?.instagramAuthMode,
        boardId:
            binding?.boardId ??
            (platform == PlatformKind.pinterest ? draft?.boardId : null),
        standardAccess: binding?.standardAccess,
        status: PublishTargetStatus.queued,
        commentStatus: isTelegram && attachOriginals
            ? CommentDeliveryStatus.pending
            : CommentDeliveryStatus.notApplicable,
        updatedAt: now,
      );
    }
    return PublishRun(
      id: runId,
      groupId: group.id,
      groupTitle: group.title,
      photoCount: group.mediaIds.length,
      paletteSeed: group.paletteSeed,
      tgAttachOriginals: attachOriginals,
      createdAt: now,
      targets: targets,
    );
  }

  static PublishRun planRetryFailed(
    PublishRun previous,
    PostGroup group, {
    required DateTime now,
    bool confirmUnknownOutcomes = false,
  }) {
    if (previous.groupId != group.id) {
      throw ArgumentError('Cannot retry a run for a different group');
    }
    final retries = <PlatformKind, PublishTargetState>{};
    for (final platform in eligibleTargets(group)) {
      final target = previous.targets[platform];
      if (target == null || !target.status.canRetry) continue;
      final ids = target.effectiveRemotePostIds;
      final unknown = target.isOutcomeUnknown;
      if (unknown && !confirmUnknownOutcomes) continue;
      retries[platform] = target.copyWith(
        destinationId: ids.isNotEmpty || unknown || _hasBinding(target)
            ? target.destinationId
            : null,
        isSandbox: target.isSandbox ?? (target.isSandboxTier ? true : null),
        remotePostIds: ids,
        remotePostId: _legacyId(platform, ids),
        status: PublishTargetStatus.queued,
        attemptCount: target.attemptCount + 1,
        commentStatus: target.commentStatus == CommentDeliveryStatus.failed
            ? CommentDeliveryStatus.pending
            : target.commentStatus,
        errorCode: unknown ? target.errorCode : null,
        errorMessageSafe: null,
        detail: null,
        updatedAt: now,
      );
    }
    if (retries.isEmpty) return previous;
    return previous.copyWith(
      targets: {...previous.targets, ...retries},
      completedAt: null,
    );
  }

  // Local routing IDs belong to the run, even before a remote post exists.
  static bool _hasBinding(PublishTargetState target) =>
      target.intermediateUploadId != null ||
      target.accountId != null ||
      target.destinationAddress != null ||
      target.legacyTelegramAddress != null ||
      target.instagramAuthMode != null ||
      target.destinationLabel != null ||
      target.boardId != null;

  // Pinterest adapters resume from the entire list, Telegram from the first message.
  static String? _legacyId(PlatformKind platform, List<String> ids) =>
      platform == PlatformKind.pinterest && ids.isNotEmpty
      ? ids.join(',')
      : ids.firstOrNull;

  static PublishRun applyTargetTransition(
    PublishRun run,
    PublishTargetState updated, {
    required DateTime now,
  }) {
    final current = run.targets[updated.platform];
    if (current == null) throw ArgumentError('Target is not part of this run');

    // Late callbacks cannot reopen a finished target or overwrite a retry.
    if (current.status == PublishTargetStatus.published ||
        current.status.canRetry ||
        current.attemptCount != updated.attemptCount ||
        updated.status.index < current.status.index) {
      return run;
    }
    if (current.status == PublishTargetStatus.draft &&
        updated.status != PublishTargetStatus.queued) {
      throw StateError('A draft must be queued before publishing');
    }
    final confirmed = current.effectiveRemotePostIds
        .map((id) => id.trim())
        .toSet();
    final multiPin = updated.platform == PlatformKind.pinterest;
    final ids = <String>[
      ...confirmed,
      if (multiPin || confirmed.isEmpty || updated.remotePostIds.isNotEmpty)
        ...updated.effectiveRemotePostIds,
      // Legacy publishers can extend the CSV on a copy of a v2 target.
      if (multiPin &&
          updated.remotePostIds.isNotEmpty &&
          updated.remotePostId != null)
        ...updated.remotePostId!.split(','),
    ].map((id) => id.trim()).where((id) => id.isNotEmpty).toSet().toList();

    if (confirmed.isNotEmpty &&
        updated.status == PublishTargetStatus.publishing &&
        (!multiPin || ids.every(confirmed.contains))) {
      throw StateError('A confirmed post cannot be published again');
    }

    final lockDestination =
        _hasBinding(current) ||
        confirmed.isNotEmpty ||
        current.status == PublishTargetStatus.postActions ||
        current.errorCode == 'outcome_unknown';
    final targets = {
      ...run.targets,
      updated.platform: updated.copyWith(
        accountId: current.accountId ?? updated.accountId,
        destinationId: lockDestination
            ? current.destinationId ?? updated.destinationId
            : updated.destinationId ?? current.destinationId,
        isSandbox:
            current.isSandbox ??
            updated.isSandbox ??
            (updated.detail == 'pin_published_trial' ? true : null),
        remotePostIds: ids,
        remotePostId: _legacyId(updated.platform, ids),
        intermediateUploadId: updated.status == PublishTargetStatus.published
            ? null
            : updated.intermediateUploadId,
        destinationLabel: current.destinationLabel ?? updated.destinationLabel,
        destinationAddress:
            current.destinationAddress ?? updated.destinationAddress,
        instagramAuthMode:
            current.instagramAuthMode ?? updated.instagramAuthMode,
        boardId: current.boardId ?? updated.boardId,
        standardAccess: current.standardAccess ?? updated.standardAccess,
        remoteUrl: current.remoteUrl ?? updated.remoteUrl,
        updatedAt: now,
      ),
    };
    return run.copyWith(
      targets: targets,
      completedAt: targets.values.any((t) => t.status.isInFlight) ? null : now,
    );
  }
}
