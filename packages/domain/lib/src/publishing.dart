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
    paletteSeed: group.paletteSeed,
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
      final ids = target.effectiveRemotePostIds;
      final unknown = target.errorCode == 'outcome_unknown';
      retries[platform] = target.copyWith(
        destinationId: ids.isNotEmpty || unknown ? target.destinationId : null,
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
        confirmed.isNotEmpty || current.errorCode == 'outcome_unknown';
    final targets = {
      ...run.targets,
      updated.platform: updated.copyWith(
        destinationId: lockDestination
            ? current.destinationId ?? updated.destinationId
            : updated.destinationId ?? current.destinationId,
        isSandbox:
            current.isSandbox ??
            updated.isSandbox ??
            (updated.detail == 'pin_published_trial' ? true : null),
        remotePostIds: ids,
        remotePostId: _legacyId(updated.platform, ids),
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
