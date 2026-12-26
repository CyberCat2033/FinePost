import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 31, 23, 59);
  final tomorrow = now.add(const Duration(minutes: 2));
  final telegram = PublishedTargetSnapshot(
    platform: PlatformKind.telegram,
    accountId: 'bot',
    destinationId: 'channel',
    destinationAddress: '@news',
    caption: 'Hello',
  );
  final photo = PublishedMediaSnapshot(
    mediaId: 'image',
    fileName: 'snow.jpg',
    sourcePath: '/images/snow.jpg',
    sha256: 'a' * 64,
  );

  ScheduledPost post(
    DateTime at, {
    ScheduledPostStatus status = ScheduledPostStatus.scheduled,
    List<PublishedMediaSnapshot> media = const [],
    Map<PlatformKind, PublishedTargetSnapshot>? targets,
  }) => ScheduledPost(
    id: 'schedule',
    groupId: 'group',
    title: 'Snow',
    scheduledAtUtc: at,
    timezoneName: 'MSK',
    createdAtUtc: now.toLocal(),
    updatedAtUtc: now.toLocal(),
    status: status,
    snapshot: PublishedPostSnapshot(
      runId: 'capture',
      capturedAt: now,
      targets: targets ?? {telegram.platform: telegram},
      media: media,
    ),
  );

  test('timestamps normalize to UTC and nullable values can be cleared', () {
    final original = post(tomorrow.toLocal());
    final claimed = original.copyWith(
      claimedBy: 'worker',
      claimedAtUtc: now.toLocal(),
      lastRunId: 'run',
      errorMessageSafe: 'timeout',
    );
    expect(claimed.scheduledAtUtc, tomorrow);
    expect(claimed.createdAtUtc, now);
    expect(claimed.updatedAtUtc, now);
    expect(claimed.claimedAtUtc, now);
    expect(claimed, isNot(original));
    expect(
      claimed.copyWith(
        claimedBy: null,
        claimedAtUtc: null,
        lastRunId: null,
        errorMessageSafe: null,
      ),
      original,
    );
  });

  test('snapshot freezes media, drafts and Pinterest tier', () {
    final media = [photo];
    final tags = ['#snow'];
    final targets = {
      PlatformKind.pinterest: PublishedTargetSnapshot(
        platform: PlatformKind.pinterest,
        accountId: 'pin',
        destinationId: 'pin',
        boardId: 'board',
        standardAccess: false,
        hashtags: tags,
      ),
    };
    final frozen = post(tomorrow, media: media, targets: targets);
    media.clear();
    tags.clear();
    targets.clear();
    SchedulePlanner.validate(frozen, now);
    expect(frozen.snapshot.media.single.sha256, photo.sha256);
    final target = frozen.snapshot.targets.values.single;
    expect(target.hashtags, ['#snow']);
    expect(target.boardId, 'board');
    expect(target.standardAccess, isFalse);
    expect(frozen.snapshot.targets.clear, throwsUnsupportedError);
    expect(frozen.snapshot.media.clear, throwsUnsupportedError);
  });

  test('snapshot copies preserve the choice to skip large Telegram files', () {
    final original = post(tomorrow, media: [photo]).snapshot;
    expect(original.skipOversizedTelegramOriginals, isFalse);
    final skip = original.copyWith(skipOversizedTelegramOriginals: true);
    expect(skip, isNot(original));
    expect(
      skip.copyWith(runId: 'published').skipOversizedTelegramOriginals,
      isTrue,
    );
    expect(skip.copyWith(skipOversizedTelegramOriginals: false), original);
  });

  test('earliest scheduled post wins without reordering or polling', () {
    final inactive = [
      for (final status in ScheduledPostStatus.values)
        if (status != ScheduledPostStatus.scheduled) post(now, status: status),
    ];
    expect(SchedulePlanner.nextDuePost(inactive), isNull);
    expect(SchedulePlanner.delayUntilNext(inactive, now), isNull);
    expect(SchedulePlanner.delayUntilNext([], now), isNull);
    final next = post(tomorrow);
    final queue = [
      post(tomorrow.add(const Duration(days: 1))),
      ...inactive,
      next,
    ];
    expect(SchedulePlanner.nextDuePost(queue), same(next));
    expect(queue.last, same(next));
    expect(
      SchedulePlanner.delayUntilNext(queue, now),
      const Duration(minutes: 2),
    );
    expect(SchedulePlanner.delayUntilNext(queue, tomorrow), Duration.zero);
    expect(
      SchedulePlanner.delayUntilNext([post(now)], tomorrow),
      Duration.zero,
    );
  });

  test('grace cutoff is strict and reconciliation returns only changes', () {
    final cutoff = now.subtract(const Duration(seconds: 30));
    final old = post(cutoff.subtract(const Duration(microseconds: 1)));
    final queue = [
      old,
      post(cutoff),
      post(now),
      post(tomorrow),
      for (final status in ScheduledPostStatus.values)
        if (status != ScheduledPostStatus.scheduled)
          old.copyWith(status: status),
    ];
    final changed = SchedulePlanner.reconcileMissed(queue, now);
    expect(changed, [old.copyWith(status: ScheduledPostStatus.missed)]);
    expect(SchedulePlanner.reconcileMissed(changed, now), isEmpty);
    expect(
      SchedulePlanner.reconcileMissed(queue, now, graceWindow: Duration.zero),
      hasLength(2),
    );
    expect(
      () => SchedulePlanner.reconcileMissed(
        queue,
        now,
        graceWindow: const Duration(seconds: -1),
      ),
      throwsArgumentError,
    );
  });

  test(
    'startup releases only previous claims without retrying unknown outcomes',
    () {
      final running = post(
        now,
        status: ScheduledPostStatus.running,
      ).copyWith(claimedBy: 'old', claimedAtUtc: now, lastRunId: 'run');
      final changed = SchedulePlanner.reconcileOnStartup(
        [
          post(now),
          running,
          running.copyWith(claimedBy: 'live'),
          running.copyWith(status: ScheduledPostStatus.published),
        ],
        tomorrow,
        'live',
      );
      expect(changed, [
        post(
          now,
        ).copyWith(status: ScheduledPostStatus.missed, updatedAtUtc: tomorrow),
        running.copyWith(
          status: ScheduledPostStatus.missed,
          updatedAtUtc: tomorrow,
          claimedBy: null,
          claimedAtUtc: null,
        ),
      ]);
      expect(SchedulePlanner.nextDuePost(changed), isNull);
    },
  );

  test(
    'startup routes linked claims to History and releases the old owner',
    () {
      final running = post(
        now,
        status: ScheduledPostStatus.running,
      ).copyWith(claimedBy: 'old', claimedAtUtc: now);
      const published = PublishTargetStatus.published;
      const failed = PublishTargetStatus.failed;
      const publishing = PublishTargetStatus.publishing;
      for (final (first, second, expected) in [
        (published, published, ScheduledPostStatus.published),
        (published, failed, ScheduledPostStatus.partiallyPublished),
        (published, publishing, ScheduledPostStatus.failed),
        (failed, failed, ScheduledPostStatus.failed),
      ]) {
        final linked = PublishRun(
          id: 'run',
          scheduleId: running.id,
          groupId: running.groupId,
          createdAt: now,
          targets: {
            for (final (platform, status) in [
              (PlatformKind.telegram, first),
              (PlatformKind.instagram, second),
            ])
              platform: PublishTargetState(
                platform: platform,
                status: status,
                remotePostId: status == published ? 'confirmed' : null,
                updatedAt: now,
              ),
          },
        );
        expect(
          SchedulePlanner.reconcileOnStartup(
            [running],
            tomorrow,
            'new',
            linkedRunsByScheduleId: {running.id: linked},
          ),
          [
            running.copyWith(
              lastRunId: linked.id,
              status: expected,
              claimedBy: null,
              claimedAtUtc: null,
              updatedAtUtc: tomorrow,
            ),
          ],
        );
      }
    },
  );

  test('calendar day uses local midnight and includes history', () {
    final day = DateTime(2027, 1, 1);
    final first = post(day);
    final last = post(
      DateTime(2027, 1, 1, 23, 59, 59),
      status: ScheduledPostStatus.published,
    );
    expect(
      SchedulePlanner.forLocalDay([
        post(day.subtract(const Duration(microseconds: 1))),
        first,
        last,
        post(DateTime(2027, 1, 2)),
      ], DateTime(2027, 1, 1, 12)),
      [first, last],
    );
  });

  test('new and revised deadlines must be future and targets eligible', () {
    final valid = post(tomorrow);
    SchedulePlanner.validate(valid, now);
    final instagram = PublishedTargetSnapshot(
      platform: PlatformKind.instagram,
      accountId: 'ig',
      destinationId: 'ig',
      destinationAddress: '123',
      instagramAuthMode: InstagramAuthMode.instagramLogin,
    );
    final targets = {instagram.platform: instagram};
    SchedulePlanner.validate(
      post(tomorrow, targets: targets, media: [photo]),
      now,
    );
    for (final invalid in [
      valid.copyWith(scheduledAtUtc: now),
      post(now.subtract(const Duration(seconds: 1))),
      post(tomorrow, targets: {}),
      post(tomorrow, targets: targets),
      post(tomorrow, targets: {PlatformKind.telegram: instagram}),
      post(
        tomorrow,
        targets: {
          telegram.platform: PublishedTargetSnapshot(
            platform: telegram.platform,
          ),
        },
      ),
      post(
        tomorrow,
        media: [
          const PublishedMediaSnapshot(
            mediaId: 'x',
            fileName: 'x',
            sourcePath: 'x',
          ),
        ],
      ),
      post(
        tomorrow,
        media: [photo],
        targets: {
          PlatformKind.pinterest: PublishedTargetSnapshot(
            platform: PlatformKind.pinterest,
            accountId: 'pin',
            destinationId: 'pin',
            boardId: 'board',
          ),
        },
      ),
    ]) {
      expect(() => SchedulePlanner.validate(invalid, now), throwsArgumentError);
    }
  });

  test('history links survive updates and distinguish runs', () {
    final run = PublishRun(
      id: 'run',
      groupId: 'group',
      targets: {},
      createdAt: now,
    );
    final linked = run.copyWith(scheduleId: 'queue');
    expect(run, isNot(linked));
    expect(linked.copyWith(completedAt: tomorrow).scheduleId, 'queue');
    expect(linked.copyWith(scheduleId: null), run);
  });
}
