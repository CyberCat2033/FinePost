import 'models.dart';

abstract final class PlatformRules {
  static const telegramMaxFileSizeBytes = 50 * 1024 * 1024;

  static bool isPlatformEligible(
    PlatformKind platform, {
    required bool hasMedia,
  }) => platform == PlatformKind.telegram || hasMedia;

  static List<MediaItem> findOversizedTelegramOriginals(
    Iterable<MediaItem> items,
  ) => [
    for (final item in items)
      if (item.fileSizeBytes > telegramMaxFileSizeBytes) item,
  ];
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
  }) => PublishRun(
    id: runId,
    groupId: group.id,
    groupTitle: group.title,
    photoCount: group.mediaIds.length,
    tgAttachOriginals: group.tgAttachOriginals && group.mediaIds.isNotEmpty,
    createdAt: now,
    targets: {
      for (final platform in eligibleTargets(group))
        platform: PublishTargetState(
          platform: platform,
          status: PublishTargetStatus.queued,
          commentStatus:
              platform == PlatformKind.telegram &&
                  group.tgAttachOriginals &&
                  group.mediaIds.isNotEmpty
              ? CommentDeliveryStatus.pending
              : CommentDeliveryStatus.notApplicable,
          updatedAt: now,
        ),
    },
  );

  static PublishRun planRetryFailed(
    PublishRun previous,
    PostGroup group, {
    required DateTime now,
  }) {
    if (previous.groupId != group.id) {
      throw ArgumentError('Cannot retry a run for a different group');
    }
    final retries = <PlatformKind, PublishTargetState>{};
    for (final platform in eligibleTargets(group)) {
      final target = previous.targets[platform];
      if (target == null || !target.status.canRetry) continue;
      retries[platform] = target.copyWith(
        status: PublishTargetStatus.queued,
        attemptCount: target.attemptCount + 1,
        commentStatus: target.commentStatus == CommentDeliveryStatus.failed
            ? CommentDeliveryStatus.pending
            : target.commentStatus,
        errorCode: null,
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
    if (current.remotePostId != null &&
        updated.status == PublishTargetStatus.publishing) {
      throw StateError('A confirmed post cannot be published again');
    }

    final mergedRemotePostId = switch ((
      current.remotePostId,
      updated.remotePostId,
    )) {
      (null, final next) => next,
      (final existing, final next?) when next.startsWith('$existing,') => next,
      (final existing, _) => existing,
    };

    final targets = {
      ...run.targets,
      updated.platform: updated.copyWith(
        remotePostId: mergedRemotePostId,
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
