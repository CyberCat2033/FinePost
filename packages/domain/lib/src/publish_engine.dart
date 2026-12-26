import 'contracts.dart';
import 'models.dart';
import 'publishing.dart';
import 'secret_sanitizer.dart';

typedef PublishRunListener = void Function(PublishRun run);

/// Orchestrates parallel per-platform publishing on top of [PublishStateMachine].
///
/// Guarantees that already-published targets are never dispatched again and
/// preserves confirmed `remotePostId` values across post-action failures.
final class PublishEngine {
  PublishEngine({
    required Map<PlatformKind, PlatformPublisher> publishers,
    DateTime Function()? clock,
  }) : _publishers = Map.unmodifiable(publishers),
       _clock = clock ?? DateTime.now;

  final Map<PlatformKind, PlatformPublisher> _publishers;
  final DateTime Function() _clock;

  PlatformPublisher? publisherFor(PlatformKind kind) => _publishers[kind];

  Future<PublishRun> execute({
    required PublishRun run,
    required PostGroup group,
    required List<MediaItem> mediaItems,
    required CancelToken cancelToken,
    bool skipOversizedTelegramOriginals = false,
    PublishRunListener? onUpdate,
  }) async {
    final fullJob = PublishJob(
      runId: run.id,
      group: group,
      mediaItems: mediaItems,
      targets: run.targets,
      skipOversizedTelegramOriginals: skipOversizedTelegramOriginals,
    );
    if (fullJob.targets.isEmpty) return run;

    var currentRun = run;

    void apply(PublishTargetState updated) {
      final next = PublishStateMachine.applyTargetTransition(
        currentRun,
        updated,
        now: _clock(),
      );
      if (!identical(next, currentRun)) {
        currentRun = next;
        onUpdate?.call(currentRun);
      }
    }

    Future<void> runTarget(
      PlatformKind platform,
      PublishTargetState initialTarget,
    ) async {
      final publisher = _publishers[platform];
      if (publisher == null) {
        apply(
          initialTarget.copyWith(
            status: initialTarget.remotePostId != null
                ? PublishTargetStatus.partialFailed
                : PublishTargetStatus.failed,
            errorCode: 'publisher_unavailable',
            errorMessageSafe: 'Publisher adapter is not configured',
          ),
        );
        return;
      }

      if (cancelToken.isCancelled) {
        apply(
          initialTarget.copyWith(
            status: initialTarget.remotePostId != null
                ? PublishTargetStatus.partialFailed
                : PublishTargetStatus.failed,
            commentStatus:
                initialTarget.commentStatus == CommentDeliveryStatus.pending
                ? CommentDeliveryStatus.failed
                : initialTarget.commentStatus,
            errorCode: 'cancelled',
            errorMessageSafe: 'Publish cancelled',
          ),
        );
        return;
      }

      final singleTargetJob = PublishJob(
        runId: run.id,
        group: group,
        mediaItems: mediaItems,
        targets: {platform: initialTarget},
        skipOversizedTelegramOriginals: skipOversizedTelegramOriginals,
      );

      void handleProgress(
        PublishTargetStatus status, {
        String? detail,
        String? destinationId,
        String? remotePostId,
        String? remoteUrl,
        CommentDeliveryStatus? commentStatus,
      }) {
        if (!status.isInFlight || status == PublishTargetStatus.queued) return;
        final latest = currentRun.targets[platform];
        if (latest == null ||
            !latest.status.isInFlight ||
            latest.attemptCount != initialTarget.attemptCount) {
          return;
        }
        final effectiveStatus =
            latest.remotePostId != null &&
                status == PublishTargetStatus.publishing
            ? PublishTargetStatus.postActions
            : status;
        apply(
          latest.copyWith(
            status: effectiveStatus,
            detail: detail == null ? latest.detail : _safe(detail),
            destinationId: destinationId == null
                ? latest.destinationId
                : _safe(destinationId),
            remotePostId: remotePostId == null
                ? latest.remotePostId
                : _safe(remotePostId),
            remoteUrl: remoteUrl == null ? latest.remoteUrl : _safe(remoteUrl),
            commentStatus: commentStatus ?? latest.commentStatus,
          ),
        );
      }

      try {
        final result = await publisher.publish(
          singleTargetJob,
          cancelToken,
          onProgress: handleProgress,
        );
        final latest = currentRun.targets[platform];
        if (latest == null ||
            latest.attemptCount != initialTarget.attemptCount) {
          return;
        }

        final terminalStatus = switch (result.status) {
          PublishTargetStatus.published ||
          PublishTargetStatus.partialFailed ||
          PublishTargetStatus.failed => result.status,
          _ =>
            (latest.remotePostId ?? result.remotePostId) != null
                ? PublishTargetStatus.partialFailed
                : PublishTargetStatus.failed,
        };

        final effectiveStatus =
            terminalStatus == PublishTargetStatus.failed &&
                (latest.remotePostId ?? result.remotePostId) != null
            ? PublishTargetStatus.partialFailed
            : terminalStatus;

        final commentStatus =
            result.commentStatus != CommentDeliveryStatus.notApplicable
            ? result.commentStatus
            : (latest.commentStatus == CommentDeliveryStatus.pending
                  ? (effectiveStatus == PublishTargetStatus.published
                        ? CommentDeliveryStatus.notApplicable
                        : CommentDeliveryStatus.failed)
                  : latest.commentStatus);

        apply(
          latest.copyWith(
            status: effectiveStatus,
            destinationId:
                _safeNullable(result.destinationId) ?? latest.destinationId,
            remotePostId: _safeNullable(result.remotePostId),
            remoteUrl: _safeNullable(result.remoteUrl),
            commentStatus: commentStatus,
            detail: effectiveStatus == PublishTargetStatus.published
                ? (_safeNullable(result.detail) ?? latest.detail)
                : _safeNullable(result.detail),
            errorCode: effectiveStatus == PublishTargetStatus.published
                ? null
                : _safeNullable(result.errorCode),
            errorMessageSafe: effectiveStatus == PublishTargetStatus.published
                ? null
                : _safeNullable(result.errorMessageSafe),
          ),
        );
      } catch (_) {
        final latest = currentRun.targets[platform];
        if (latest == null ||
            latest.attemptCount != initialTarget.attemptCount) {
          return;
        }
        final confirmed = latest.remotePostId != null;
        apply(
          latest.copyWith(
            status: confirmed
                ? PublishTargetStatus.partialFailed
                : PublishTargetStatus.failed,
            commentStatus: latest.commentStatus == CommentDeliveryStatus.pending
                ? CommentDeliveryStatus.failed
                : latest.commentStatus,
            detail: null,
            errorCode: cancelToken.isCancelled
                ? 'cancelled'
                : 'unexpected_error',
            errorMessageSafe: cancelToken.isCancelled
                ? 'Publish cancelled'
                : 'Publishing failed unexpectedly',
          ),
        );
      }
    }

    await Future.wait<void>([
      for (final entry in fullJob.targets.entries)
        runTarget(entry.key, entry.value),
    ]);

    return currentRun;
  }

  static String _safe(String value) => SecretSanitizer.redact(value);

  static String? _safeNullable(String? value) =>
      value == null ? null : SecretSanitizer.redact(value);
}
