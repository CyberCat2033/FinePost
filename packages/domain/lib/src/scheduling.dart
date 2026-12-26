import 'models.dart';
import 'publishing.dart';

abstract interface class ScheduledPostRunner {
  /// Returns null if the post was not due or could not be claimed.
  Future<ScheduledPost?> triggerDuePost(String scheduleId);
  Future<void> sync(List<ScheduledPost> queue);
  void dispose();
}

abstract final class SchedulePlanner {
  /// Returns only changed entries. A missed post requires an explicit action.
  static List<ScheduledPost> reconcileMissed(
    List<ScheduledPost> posts,
    DateTime nowUtc, {
    Duration graceWindow = const Duration(seconds: 30),
  }) {
    if (graceWindow.isNegative) throw ArgumentError.value(graceWindow);
    final cutoff = nowUtc.subtract(graceWindow);
    return [
      for (final post in posts)
        if (post.status == ScheduledPostStatus.scheduled &&
            post.scheduledAtUtc.isBefore(cutoff))
          _missed(post, nowUtc),
    ];
  }

  /// Call only after establishing exclusive ownership of the local queue.
  /// A previous runner may have dispatched before it crashed. Never auto-retry.
  static List<ScheduledPost> reconcileOnStartup(
    List<ScheduledPost> posts,
    DateTime nowUtc,
    String instanceId,
  ) => [
    ...reconcileMissed(posts, nowUtc),
    for (final post in posts)
      if (post.status == ScheduledPostStatus.running &&
          post.claimedBy != instanceId)
        _missed(post, nowUtc),
  ];

  static ScheduledPost _missed(ScheduledPost post, DateTime nowUtc) =>
      post.copyWith(
        status: ScheduledPostStatus.missed,
        updatedAtUtc: nowUtc,
        claimedBy: null,
        claimedAtUtc: null,
      );

  static ScheduledPost? nextDuePost(List<ScheduledPost> posts) {
    ScheduledPost? next;
    for (final post in posts) {
      if (post.status != ScheduledPostStatus.scheduled) continue;
      if (next == null || post.scheduledAtUtc.isBefore(next.scheduledAtUtc)) {
        next = post;
      }
    }
    return next;
  }

  static Duration? delayUntilNext(List<ScheduledPost> posts, DateTime nowUtc) {
    final delay = nextDuePost(posts)?.scheduledAtUtc.difference(nowUtc);
    return delay != null && delay.isNegative ? Duration.zero : delay;
  }

  static List<ScheduledPost> forLocalDay(
    List<ScheduledPost> posts,
    DateTime localDay,
  ) => posts.where((post) {
    final date = post.scheduledAtUtc.toLocal();
    return date.year == localDay.year &&
        date.month == localDay.month &&
        date.day == localDay.day;
  }).toList();

  /// Validate a new deadline against the frozen targets, never live presets.
  static void validate(ScheduledPost post, DateTime nowUtc) {
    if (!post.scheduledAtUtc.isAfter(nowUtc)) {
      throw ArgumentError('Schedule time must be in the future.');
    }
    final snapshot = post.snapshot;
    if (snapshot.targets.isEmpty) throw ArgumentError('No enabled targets.');
    bool missing(String? value) => value == null || value.trim().isEmpty;
    for (final media in snapshot.media) {
      if (missing(media.sourcePath) || missing(media.sha256)) {
        throw ArgumentError('Missing media path or hash.');
      }
    }
    for (final entry in snapshot.targets.entries) {
      final target = entry.value;
      if (target.platform != entry.key ||
          !PlatformRules.isPlatformEligible(
            entry.key,
            hasMedia: snapshot.media.isNotEmpty,
          ) ||
          missing(target.accountId) ||
          missing(target.destinationId)) {
        throw ArgumentError('Ineligible or unbound target.');
      }
      final invalid = switch (entry.key) {
        PlatformKind.telegram =>
          missing(target.destinationAddress) ||
              (snapshot.media.isEmpty && missing(target.caption)),
        PlatformKind.instagram =>
          missing(target.destinationAddress) ||
              target.instagramAuthMode == null,
        PlatformKind.pinterest =>
          missing(target.boardId) || target.standardAccess == null,
      };
      if (invalid) throw ArgumentError('Incomplete ${entry.key.name} target.');
    }
  }
}
