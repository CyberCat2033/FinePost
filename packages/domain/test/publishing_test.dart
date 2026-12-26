import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

const tg = PlatformKind.telegram;
const ig = PlatformKind.instagram;
const pin = PlatformKind.pinterest;
final start = DateTime.utc(2026, 12, 26);
final finish = start.add(const Duration(seconds: 10));
final later = finish.add(const Duration(minutes: 2));

PostGroup post(List<PlatformKind> enabled) => PostGroup(
  id: 'group',
  mediaIds: ['photo'],
  drafts: {
    for (final kind in PlatformKind.values)
      kind: PlatformDraft(platform: kind, enabled: enabled.contains(kind)),
  },
);

PublishRun initial(PostGroup group) =>
    PublishStateMachine.planInitialRun(group, runId: 'run', now: start);

PublishRun transition(
  PublishRun run,
  PlatformKind kind,
  PublishTargetStatus status, {
  String? remoteId,
}) => PublishStateMachine.applyTargetTransition(
  run,
  run.targets[kind]!.copyWith(status: status, remotePostId: remoteId),
  now: finish,
);

void main() {
  test('initial targets use draft IDs with per-field binding overrides', () {
    final group = PostGroup(
      id: 'group',
      mediaIds: ['photo'],
      drafts: {
        tg: PlatformDraft(
          platform: tg,
          enabled: true,
          accountId: 'bot',
          telegramChannelId: 'channel',
        ),
        ig: PlatformDraft(
          platform: ig,
          enabled: true,
          accountId: 'ig',
          telegramChannelId: 'ignored',
        ),
      },
    );
    final defaults = initial(group);
    expect(defaults.targets[tg]!.accountId, 'bot');
    expect(defaults.targets[tg]!.destinationId, 'channel');
    expect(defaults.targets[ig]!.accountId, 'ig');
    expect(defaults.targets[ig]!.destinationId, isNull);
    final run = PublishStateMachine.planInitialRun(
      group,
      runId: 'run',
      now: start,
      targetBindings: const {
        tg: PublishTargetBinding(
          accountId: 'otherBot',
          destinationId: 'otherChannel',
          destinationLabel: 'News',
          destinationAddress: '@news',
        ),
        ig: PublishTargetBinding(destinationId: 'ig-user'),
        pin: PublishTargetBinding(accountId: 'disabled'),
      },
    );
    expect(run.targets.keys, [tg, ig]);
    expect(run.targets[tg]!.accountId, 'otherBot');
    expect(run.targets[tg]!.destinationId, 'otherChannel');
    expect(run.targets[tg]!.destinationLabel, 'News');
    expect(run.targets[tg]!.destinationAddress, '@news');
    expect(run.targets[ig]!.accountId, 'ig');
    expect(run.targets[ig]!.destinationId, 'ig-user');
  });

  test(
    'transitions fill missing bindings and retries keep them despite draft edits',
    () {
      final group = post([tg]);
      final run = initial(group);
      final bound = run.targets[tg]!.copyWith(
        status: PublishTargetStatus.publishing,
        accountId: 'bot',
        destinationId: 'channel',
        destinationLabel: 'News',
        destinationAddress: '@news',
      );
      final sending = PublishStateMachine.applyTargetTransition(
        run,
        bound,
        now: start,
      );
      expect(sending.targets[tg], bound);
      final failed = PublishStateMachine.applyTargetTransition(
        sending,
        bound.copyWith(
          status: PublishTargetStatus.failed,
          accountId: 'other',
          destinationId: 'new',
          destinationLabel: 'Changed',
          destinationAddress: '-10042',
        ),
        now: finish,
      );
      expect(
        failed.targets[tg],
        bound.copyWith(status: PublishTargetStatus.failed, updatedAt: finish),
      );
      final edited = group.copyWith(
        drafts: {
          tg: group.drafts[tg]!.copyWith(
            accountId: 'other',
            telegramChannelId: 'new',
          ),
        },
      );
      final retry = PublishStateMachine.planRetryFailed(
        failed,
        edited,
        now: later,
      );
      expect(
        retry.targets[tg],
        bound.copyWith(
          status: PublishTargetStatus.queued,
          attemptCount: 2,
          updatedAt: later,
        ),
      );
    },
  );

  test('Pinterest retries keep the original board and Trial tier', () {
    final group = post([pin]);
    final edited = group.copyWith(
      drafts: {pin: group.drafts[pin]!.copyWith(boardId: 'draft')},
    );
    expect(initial(edited).targets[pin]!.boardId, 'draft');
    final run = PublishStateMachine.planInitialRun(
      edited,
      runId: 'run',
      now: start,
      targetBindings: const {
        pin: PublishTargetBinding(boardId: 'original', standardAccess: false),
      },
    );
    final target = run.targets[pin]!;
    expect(target.boardId, 'original');
    expect(target.standardAccess, isFalse);
    final failed = PublishStateMachine.applyTargetTransition(
      run,
      target.copyWith(
        status: PublishTargetStatus.failed,
        boardId: 'new',
        standardAccess: true,
      ),
      now: finish,
    );
    final retry = PublishStateMachine.planRetryFailed(
      failed,
      edited,
      now: later,
    );
    expect(retry.targets[pin]!.boardId, 'original');
    expect(retry.targets[pin]!.standardAccess, isFalse);
  });

  test(
    'engine redacts destination IDs from progress and terminal results',
    () async {
      final group = post([tg, ig]);
      final updates = <PublishRun>[];
      final engine = PublishEngine(
        publishers: {
          tg: _FakePublisher(tg, (job, cancel, progress) async {
            progress?.call(
              PublishTargetStatus.publishing,
              destinationId: 'channel?token=example',
            );
            progress?.call(PublishTargetStatus.postActions);
            return const PlatformPublishResult(
              platform: tg,
              status: PublishTargetStatus.published,
              remotePostId: '1',
              destinationId: 'conflict',
            );
          }),
          ig: _FakePublisher(ig, (job, cancel, progress) async {
            return const PlatformPublishResult(
              platform: ig,
              status: PublishTargetStatus.published,
              remotePostId: '2',
              destinationId: 'user Bearer example',
            );
          }),
        },
      );
      final run = await engine.execute(
        run: initial(group),
        group: group,
        mediaItems: const [],
        cancelToken: CancelToken(),
        onUpdate: updates.add,
      );
      expect(run.overallStatus, PublishRunStatus.published);
      final progress = updates
          .map((update) => update.targets[tg]!)
          .where((target) => target.status == PublishTargetStatus.publishing);
      expect(progress.first.destinationId, 'channel?token=[REDACTED]');
      expect(run.targets[tg]!.destinationId, 'channel?token=[REDACTED]');
      expect(run.targets[ig]!.destinationId, 'user [REDACTED]');
    },
  );

  test('initial run queues exactly the enabled eligible targets', () {
    final group = post([tg, ig]);
    final run = initial(group);
    expect(run.id, 'run');
    expect(run.groupId, group.id);
    expect(run.createdAt, start);
    expect(run.targets.keys, [tg, ig]);
    expect(run.overallStatus, PublishRunStatus.inProgress);
    expect(run.completedAt, isNull);
    for (final target in run.targets.values) {
      expect(target.status, PublishTargetStatus.queued);
      expect(target.attemptCount, 1);
      expect(target.updatedAt, start);
    }
    final text = group.copyWith(mediaIds: [], tgAttachOriginals: true);
    expect(PublishStateMachine.eligibleTargets(text), [tg]);
    expect(
      initial(text).targets[tg]!.commentStatus,
      CommentDeliveryStatus.notApplicable,
    );
  });

  test('no eligible targets remains a draft', () {
    final run = initial(post([ig, pin]).copyWith(mediaIds: []));
    expect(run.targets, isEmpty);
    expect(run.overallStatus, PublishRunStatus.draft);
    expect(run.completedAt, isNull);
  });

  test('a saved draft must be queued before sending', () {
    final draft = initial(post([tg])).copyWith(
      targets: {tg: PublishTargetState(platform: tg, updatedAt: start)},
    );
    expect(draft.overallStatus, PublishRunStatus.draft);
    expect(
      () => transition(draft, tg, PublishTargetStatus.publishing),
      throwsStateError,
    );
    final queued = transition(draft, tg, PublishTargetStatus.queued);
    expect(queued.overallStatus, PublishRunStatus.inProgress);
    expect(queued.completedAt, isNull);
  });

  test('all processing stages stay open until the last target completes', () {
    var run = initial(post([tg, ig]));
    run = transition(
      run,
      tg,
      PublishTargetStatus.published,
      remoteId: 'message',
    );
    for (final status in [
      PublishTargetStatus.preparingMedia,
      PublishTargetStatus.staging,
      PublishTargetStatus.publishing,
      PublishTargetStatus.postActions,
    ]) {
      run = transition(run, ig, status);
      expect(run.completedAt, isNull);
      expect(run.overallStatus, PublishRunStatus.inProgress);
      expect(run.targets[ig]!.updatedAt, finish);
    }
    run = transition(run, ig, PublishTargetStatus.published, remoteId: 'photo');
    expect(run.overallStatus, PublishRunStatus.published);
    expect(run.completedAt, finish);
  });

  test('partial failure retries only the failed target once', () {
    final group = post(PlatformKind.values);
    var run = initial(group);
    run = transition(
      run,
      tg,
      PublishTargetStatus.published,
      remoteId: 'channel',
    );
    run = transition(run, pin, PublishTargetStatus.published, remoteId: 'pin');
    run = PublishStateMachine.applyTargetTransition(
      run,
      run.targets[ig]!.copyWith(
        status: PublishTargetStatus.failed,
        errorCode: 'staging',
        errorMessageSafe: 'Upload failed',
        detail: 'Stopped',
      ),
      now: finish,
    );
    expect(run.overallStatus, PublishRunStatus.partiallyPublished);
    expect(run.completedAt, finish);

    final retry = PublishStateMachine.planRetryFailed(run, group, now: later);
    expect(retry.id, run.id);
    expect(retry.createdAt, start);
    expect(retry.completedAt, isNull);
    expect(retry.overallStatus, PublishRunStatus.inProgress);
    expect(retry.targets[tg], same(run.targets[tg]));
    expect(retry.targets[pin], same(run.targets[pin]));
    final job = PublishJob(
      runId: retry.id,
      group: group,
      mediaItems: [],
      targets: retry.targets,
    );
    expect(job.targets.keys, [ig]);
    expect(
      retry.targets[ig],
      PublishTargetState(
        platform: ig,
        status: PublishTargetStatus.queued,
        attemptCount: 2,
        updatedAt: later,
      ),
    );
    expect(run.targets[ig]!.errorCode, 'staging');
    expect(
      PublishStateMachine.planRetryFailed(retry, group, now: later),
      same(retry),
    );
    expect(
      PublishStateMachine.applyTargetTransition(
        retry,
        run.targets[ig]!,
        now: later,
      ),
      same(retry),
    );

    final done = PublishStateMachine.applyTargetTransition(
      retry,
      retry.targets[ig]!.copyWith(
        status: PublishTargetStatus.published,
        remotePostId: 'ig',
      ),
      now: later,
    );
    expect(done.overallStatus, PublishRunStatus.published);
    expect(done.completedAt, later);
    expect(
      PublishStateMachine.planRetryFailed(done, group, now: later),
      same(done),
    );
  });

  test('a failed Telegram comment resumes at the existing channel post', () {
    final group = post([tg]).copyWith(tgAttachOriginals: true);
    final run = initial(group);
    expect(run.targets[tg]!.commentStatus, CommentDeliveryStatus.pending);
    final partial = PublishStateMachine.applyTargetTransition(
      run,
      run.targets[tg]!.copyWith(
        status: PublishTargetStatus.partialFailed,
        remotePostId: '42',
        remoteUrl: 'https://example.org/42',
        commentStatus: CommentDeliveryStatus.failed,
      ),
      now: finish,
    );
    expect(partial.overallStatus, PublishRunStatus.partiallyPublished);
    expect(partial.completedAt, finish);
    final retry = PublishStateMachine.planRetryFailed(
      partial,
      group,
      now: later,
    );
    final target = retry.targets[tg]!;
    expect(target.status, PublishTargetStatus.queued);
    expect(target.remotePostId, '42');
    expect(target.remoteUrl, 'https://example.org/42');
    expect(target.commentStatus, CommentDeliveryStatus.pending);
    expect(target.attemptCount, 2);
    expect(
      () => transition(retry, tg, PublishTargetStatus.publishing),
      throwsStateError,
    );

    final resumed = PublishStateMachine.applyTargetTransition(
      retry,
      target.copyWith(
        status: PublishTargetStatus.postActions,
        remotePostId: null,
      ),
      now: later,
    );
    final delivered = PublishStateMachine.applyTargetTransition(
      resumed,
      resumed.targets[tg]!.copyWith(
        status: PublishTargetStatus.published,
        commentStatus: CommentDeliveryStatus.delivered,
      ),
      now: later,
    );
    expect(delivered.targets[tg]!.remotePostId, '42');
    expect(delivered.overallStatus, PublishRunStatus.published);
  });

  test('late events cannot regress progress or change a completed run', () {
    final run = initial(post([tg]));
    final sending = transition(run, tg, PublishTargetStatus.publishing);
    expect(transition(sending, tg, PublishTargetStatus.queued), same(sending));
    final done = transition(
      sending,
      tg,
      PublishTargetStatus.published,
      remoteId: '42',
    );
    final late = run.targets[tg]!.copyWith(status: PublishTargetStatus.failed);
    expect(
      PublishStateMachine.applyTargetTransition(done, late, now: later),
      same(done),
    );
    expect(done.completedAt, finish);
  });

  test(
    'retry skips disabled or ineligible targets and never adds new ones',
    () {
      var run = initial(post([pin, ig]));
      run = transition(run, pin, PublishTargetStatus.failed);
      expect(run.completedAt, isNull);
      run = transition(run, ig, PublishTargetStatus.failed);
      expect(run.overallStatus, PublishRunStatus.failed);
      final group = post([ig, tg]);
      expect(
        PublishStateMachine.planRetryFailed(
          run,
          group.copyWith(mediaIds: []),
          now: later,
        ),
        same(run),
      );
      final retry = PublishStateMachine.planRetryFailed(run, group, now: later);
      expect(retry.targets[pin], same(run.targets[pin]));
      expect(retry.targets[ig]!.attemptCount, 2);
      expect(retry.targets.containsKey(tg), isFalse);
    },
  );

  test(
    'rejects events for an unknown platform and retries for a different group',
    () {
      final run = initial(post([ig]));
      expect(
        () => PublishStateMachine.applyTargetTransition(
          run,
          PublishTargetState(platform: pin, updatedAt: start),
          now: finish,
        ),
        throwsArgumentError,
      );
      expect(
        () => PublishStateMachine.planRetryFailed(
          run,
          PostGroup(id: 'other'),
          now: later,
        ),
        throwsArgumentError,
      );
    },
  );

  test(
    'PublishEngine runs queued targets in parallel, preserves published targets on retry, and sanitizes errors',
    () async {
      final group = post([tg, ig, pin]).copyWith(tgAttachOriginals: true);
      final calls = <PlatformKind, int>{};
      final updates = <PublishRun>[];
      var failIg = true;
      var failTgComment = true;

      final engine = PublishEngine(
        clock: () => finish,
        publishers: {
          tg: _FakePublisher(tg, (job, cancel, onProgress) async {
            calls[tg] = (calls[tg] ?? 0) + 1;
            final target = job.targets[tg]!;
            if (target.remotePostId == null) {
              onProgress?.call(PublishTargetStatus.preparingMedia);
              onProgress?.call(PublishTargetStatus.publishing);
              onProgress?.call(
                PublishTargetStatus.postActions,
                remotePostId: '101',
                remoteUrl: 'https://t.me/studio/101',
              );
            } else {
              onProgress?.call(PublishTargetStatus.postActions);
            }
            if (failTgComment) {
              return const PlatformPublishResult(
                platform: tg,
                status: PublishTargetStatus.partialFailed,
                remotePostId: '101',
                commentStatus: CommentDeliveryStatus.failed,
                errorCode: 'tg_forward_timeout',
                errorMessageSafe:
                    'Timed out waiting for forward Bearer secret123',
              );
            }
            return const PlatformPublishResult(
              platform: tg,
              status: PublishTargetStatus.published,
              remotePostId: '101',
              commentStatus: CommentDeliveryStatus.delivered,
              detail: 'tg_posted',
            );
          }),
          ig: _FakePublisher(ig, (job, cancel, onProgress) async {
            calls[ig] = (calls[ig] ?? 0) + 1;
            onProgress?.call(PublishTargetStatus.staging, detail: 'staging_r2');
            if (failIg) {
              throw StateError('raw leak Bearer secret123');
            }
            return const PlatformPublishResult(
              platform: ig,
              status: PublishTargetStatus.published,
              remotePostId: 'ig_99',
              detail: 'ig_published',
            );
          }),
          pin: _FakePublisher(pin, (job, cancel, onProgress) async {
            calls[pin] = (calls[pin] ?? 0) + 1;
            onProgress?.call(PublishTargetStatus.publishing);
            return const PlatformPublishResult(
              platform: pin,
              status: PublishTargetStatus.published,
              remotePostId: 'pin_1',
              detail: 'pin_published',
            );
          }),
        },
      );

      final firstRun = await engine.execute(
        run: initial(group),
        group: group,
        mediaItems: const [],
        cancelToken: CancelToken(),
        onUpdate: updates.add,
      );

      expect(updates, isNotEmpty);
      expect(firstRun.overallStatus, PublishRunStatus.partiallyPublished);
      expect(firstRun.targets[pin]!.status, PublishTargetStatus.published);
      expect(firstRun.targets[tg]!.status, PublishTargetStatus.partialFailed);
      expect(firstRun.targets[tg]!.remotePostId, '101');
      expect(firstRun.targets[tg]!.commentStatus, CommentDeliveryStatus.failed);
      expect(
        firstRun.targets[tg]!.errorMessageSafe,
        isNot(contains('secret123')),
      );
      expect(firstRun.targets[ig]!.status, PublishTargetStatus.failed);
      expect(
        firstRun.targets[ig]!.errorMessageSafe,
        isNot(contains('secret123')),
      );

      failIg = false;
      failTgComment = false;
      final retryPlan = PublishStateMachine.planRetryFailed(
        firstRun,
        group,
        now: later,
      );
      final secondRun = await engine.execute(
        run: retryPlan,
        group: group,
        mediaItems: const [],
        cancelToken: CancelToken(),
      );

      expect(secondRun.overallStatus, PublishRunStatus.published);
      expect(calls[pin], 1); // Never re-dispatched!
      expect(calls[tg], 2);
      expect(calls[ig], 2);
      expect(secondRun.targets[tg]!.remotePostId, '101');
      expect(
        secondRun.targets[tg]!.commentStatus,
        CommentDeliveryStatus.delivered,
      );
      expect(secondRun.targets[ig]!.remotePostId, 'ig_99');
    },
  );

  test(
    'PublishStateMachine allows extending comma-separated remotePostId on multi-pin retry',
    () {
      final group = post([pin]);
      var run = initial(group);
      run = PublishStateMachine.applyTargetTransition(
        run,
        run.targets[pin]!.copyWith(
          status: PublishTargetStatus.partialFailed,
          remotePostId: 'pin_1',
        ),
        now: finish,
      );
      final retry = PublishStateMachine.planRetryFailed(run, group, now: later);
      final done = PublishStateMachine.applyTargetTransition(
        retry,
        retry.targets[pin]!.copyWith(
          status: PublishTargetStatus.published,
          remotePostId: 'pin_1,pin_2',
        ),
        now: later,
      );
      expect(done.targets[pin]!.remotePostId, 'pin_1,pin_2');
    },
  );
}

final class _FakePublisher implements PlatformPublisher {
  _FakePublisher(this.kind, this._handler);

  @override
  final PlatformKind kind;
  final Future<PlatformPublishResult> Function(
    PublishJob job,
    CancelToken cancelToken,
    PublishProgressCallback? onProgress,
  )
  _handler;

  @override
  Future<ConnectionCheckResult> testConnection() async =>
      ConnectionCheckResult(ok: true, messageSafe: 'ok');

  @override
  Future<PlatformPublishResult> publish(
    PublishJob job,
    CancelToken cancelToken, {
    PublishProgressCallback? onProgress,
  }) => _handler(job, cancelToken, onProgress);
}
