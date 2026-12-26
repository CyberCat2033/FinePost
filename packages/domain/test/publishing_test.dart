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
        ig: PublishTargetBinding(
          destinationId: 'ig-user',
          destinationAddress: '123',
          instagramAuthMode: InstagramAuthMode.facebookBusinessSystemUser,
        ),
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
    final failed = PublishStateMachine.applyTargetTransition(
      run,
      run.targets[ig]!.copyWith(
        status: PublishTargetStatus.failed,
        destinationAddress: '456',
        instagramAuthMode: InstagramAuthMode.instagramLogin,
      ),
      now: finish,
    );
    final retry = PublishStateMachine.planRetryFailed(
      failed,
      group,
      now: later,
    );
    final target = retry.targets[ig]!;
    expect(target.destinationAddress, '123');
    expect(
      target.instagramAuthMode,
      InstagramAuthMode.facebookBusinessSystemUser,
    );
    expect(target.copyWith(instagramAuthMode: null), isNot(target));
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
    expect(target.isSandbox, isTrue);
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
    expect(retry.targets[pin]!.isSandboxTier, isTrue);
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

  test('only a new Pinterest ID can extend confirmed publishing progress', () {
    for (final platform in PlatformKind.values) {
      final first = transition(
        initial(post([platform])),
        platform,
        PublishTargetStatus.publishing,
        remoteId: 'a',
      );
      PublishRun progress(List<String> ids) =>
          PublishStateMachine.applyTargetTransition(
            first,
            first.targets[platform]!.copyWith(
              remotePostId: null,
              remotePostIds: ids,
            ),
            now: later,
          );
      expect(() => progress([]), throwsStateError);
      expect(() => progress([' a ', '']), throwsStateError);
      if (platform == pin) {
        final next = progress(['a', 'b']).targets[pin]!;
        expect(next.status, PublishTargetStatus.publishing);
        expect(next.remotePostIds, ['a', 'b']);
      } else {
        expect(() => progress(['b']), throwsStateError);
      }
    }
  });

  test('unknown outcomes require confirmation even in a mixed retry', () {
    final group = post([tg, ig, pin]);
    final run = initial(group);
    final failed = run.copyWith(
      targets: {
        for (final entry in run.targets.entries)
          entry.key: entry.value.copyWith(
            status: entry.key == pin
                ? PublishTargetStatus.partialFailed
                : PublishTargetStatus.failed,
            remotePostId: entry.key == pin ? 'first' : null,
            errorCode: entry.key == ig ? 'invalid_config' : 'outcome_unknown',
          ),
      },
    );
    final unknown = failed.targets[tg]!;
    expect(unknown.isOutcomeUnknown, isTrue);
    expect(unknown.hasUncertainOutcome, isTrue);
    expect(failed.targets[pin]!.hasUncertainOutcome, isTrue);
    expect(failed.targets[ig]!.hasUncertainOutcome, isFalse);
    final safe = PublishStateMachine.planRetryFailed(failed, group, now: later);
    expect(safe.targets[tg], same(unknown));
    expect(safe.targets[pin], same(failed.targets[pin]));
    expect(safe.targets[ig]!.status, PublishTargetStatus.queued);
    final confirmed = PublishStateMachine.planRetryFailed(
      failed,
      group,
      now: later,
      confirmUnknownOutcomes: true,
    );
    expect(confirmed.targets[tg]!.status, PublishTargetStatus.queued);
    expect(confirmed.targets[tg]!.attemptCount, 2);
    expect(confirmed.targets[tg]!.isOutcomeUnknown, isFalse);
    expect(confirmed.targets[pin]!.remotePostIds, ['first']);
  });

  test('retry keeps legacy Telegram destinations and confirmed posts', () {
    final group = post([tg]);
    final run = initial(group);
    for (final (id, error, destination, locked) in [
      (null, 'invalid_channel', 'unbound', false),
      (null, 'invalid_channel', '@old', true),
      (null, 'invalid_channel', '-10042', true),
      (null, 'outcome_unknown', '@old', true),
      ('42', 'comment_failed', '@old', true),
    ]) {
      final failed = PublishStateMachine.applyTargetTransition(
        run,
        run.targets[tg]!.copyWith(
          status: id == null
              ? PublishTargetStatus.failed
              : PublishTargetStatus.partialFailed,
          destinationId: destination,
          remotePostId: id,
          errorCode: error,
        ),
        now: finish,
      );
      final retry = PublishStateMachine.planRetryFailed(
        failed,
        group,
        now: later,
        confirmUnknownOutcomes: true,
      );
      expect(retry.targets[tg]!.destinationId, locked ? destination : null);
      final preparing = PublishStateMachine.applyTargetTransition(
        retry,
        retry.targets[tg]!.copyWith(
          status: PublishTargetStatus.preparingMedia,
          destinationId: destination,
        ),
        now: later,
      );
      final done = PublishStateMachine.applyTargetTransition(
        preparing,
        preparing.targets[tg]!.copyWith(
          status: PublishTargetStatus.published,
          destinationId: '@fixed',
          errorCode: null,
          remotePostId: '42',
        ),
        now: later,
      );
      expect(done.targets[tg]!.destinationId, locked ? destination : '@fixed');
    }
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
    'engine refuses all-culled jobs before dispatching any target',
    () async {
      final group = post([tg, ig]);
      var calls = 0;
      final engine = PublishEngine(
        publishers: {
          for (final platform in [tg, ig])
            platform: _FakePublisher(platform, (job, cancel, progress) async {
              calls++;
              throw StateError('unexpected dispatch');
            }),
        },
      );
      final run = await engine.execute(
        run: initial(group),
        group: group,
        mediaItems: [
          MediaItem(
            id: 'photo',
            fileName: 'a.jpg',
            sourcePath: 'a.jpg',
            isCulled: true,
          ),
        ],
        cancelToken: CancelToken(),
      );
      expect(calls, 0);
      for (final target in run.targets.values) {
        expect(target.status, PublishTargetStatus.failed);
        expect(target.errorCode, 'photo_required');
      }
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
              isSandbox: false,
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
      expect(firstRun.targets[pin]!.isSandbox, isFalse);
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

  test('pin confirmation freezes the route and tier before cleanup', () async {
    final group = post([pin]);
    final run = PublishStateMachine.planInitialRun(
      group,
      runId: 'run',
      now: start,
      targetBindings: const {
        pin: PublishTargetBinding(accountId: 'work', boardId: 'board'),
      },
    );
    final engine = PublishEngine(
      publishers: {
        pin: _FakePublisher(pin, (job, cancel, progress) async {
          if (job.targets[pin]!.attemptCount == 1) {
            progress!(
              PublishTargetStatus.publishing,
              destinationId: 'work',
              remotePostIds: ['p1'],
              isSandbox: true,
            );
            throw StateError('cleanup failed');
          }
          progress!(
            PublishTargetStatus.publishing,
            destinationId: 'other',
            remotePostIds: ['p2'],
          );
          return const PlatformPublishResult(
            platform: pin,
            status: PublishTargetStatus.published,
            destinationId: 'other',
            remotePostIds: ['p2', 'p3'],
            isSandbox: false,
          );
        }),
      },
    );
    Future<PublishRun> execute(PublishRun plan) => engine.execute(
      run: plan,
      group: group,
      mediaItems: const [],
      cancelToken: CancelToken(),
    );
    final failed = await execute(run);
    expect(failed.targets[pin]!.status, PublishTargetStatus.partialFailed);
    final retry = PublishStateMachine.planRetryFailed(
      failed,
      group,
      now: later,
    );
    expect(retry.targets[pin]!.remotePostIds, ['p1']);
    expect(retry.targets[pin]!.standardAccess, isFalse);
    final target = (await execute(retry)).targets[pin]!;
    expect(target.status, PublishTargetStatus.published);
    expect(target.accountId, 'work');
    expect(target.boardId, 'board');
    expect(target.destinationId, 'work');
    expect(target.remotePostIds, ['p1', 'p2', 'p3']);
    expect(target.isSandbox, isTrue);
    expect(target.standardAccess, isFalse);
  });

  test(
    'multi-pin progress and final IDs survive failures and retries in order',
    () async {
      final group = post([pin]).copyWith(paletteSeed: '#123456');
      final run = initial(
        group,
      ).copyWith(coverPreviewPath: 'preview', coverArtAssetPath: 'art');
      final updates = <PublishRun>[];
      final jobs = <PublishTargetState>[];
      final engine = PublishEngine(
        clock: () => finish,
        publishers: {
          pin: _FakePublisher(pin, (job, cancel, progress) async {
            jobs.add(job.targets[pin]!);
            if (jobs.length == 1) {
              progress!(
                PublishTargetStatus.publishing,
                destinationId: 'board',
                detail: 'pin_published_trial',
                remotePostIds: ['a', 'a'],
              );
              progress(
                PublishTargetStatus.publishing,
                remotePostIds: ['a', 'b'],
                detail: 'uploading',
              );
              progress(PublishTargetStatus.postActions, detail: 'cleanup');
              return const PlatformPublishResult(
                platform: pin,
                status: PublishTargetStatus.failed,
                remotePostIds: ['b', 'a'],
              );
            }
            progress!(PublishTargetStatus.publishing, remotePostId: 'b,c');
            return const PlatformPublishResult(
              platform: pin,
              status: PublishTargetStatus.published,
              remotePostIds: ['c', 'd', 'a'],
              isSandbox: false,
            );
          }),
        },
      );
      Future<PublishRun> execute(PublishRun plan) => engine.execute(
        run: plan,
        group: group,
        mediaItems: const [],
        cancelToken: CancelToken(),
        onUpdate: updates.add,
      );
      final failed = await execute(run);
      expect(updates.first.targets[pin]!.remotePostIds, ['a']);
      expect(updates[1].targets[pin]!.remotePostIds, ['a', 'b']);
      expect(updates[1].targets[pin]!.status, PublishTargetStatus.publishing);
      expect(updates[2].targets[pin]!.remotePostIds, ['a', 'b']);
      expect(failed.targets[pin]!.isSandbox, isTrue);
      expect(failed.targets[pin]!.status, PublishTargetStatus.partialFailed);
      expect(failed.targets[pin]!.remotePostId, 'a,b');
      final retry = PublishStateMachine.planRetryFailed(
        failed,
        group,
        now: later,
      );
      final done = await execute(retry);
      expect(jobs.last.attemptCount, 2);
      expect(jobs.last.isSandbox, isTrue);
      expect(done.targets[pin]!.isSandbox, isTrue);
      expect(jobs.last.destinationId, 'board');
      expect(jobs.last.remotePostIds, ['a', 'b']);
      expect(done.targets[pin]!.destinationId, 'board');
      expect(done.targets[pin]!.remotePostIds, ['a', 'b', 'c', 'd']);
      expect(done.targets[pin]!.remotePostId, 'a,b,c,d');
      expect(done.overallStatus, PublishRunStatus.published);
      expect(done.paletteSeed, group.paletteSeed);
      expect(done.coverPreviewPath, 'preview');
      expect(done.coverArtAssetPath, 'art');
      expect(done.copyWith(coverPreviewPath: null).coverPreviewPath, isNull);
      expect(
        done.copyWith(coverArtAssetPath: null, paletteSeed: null),
        isNot(done),
      );
    },
  );

  test(
    'list-only failure confirms the primary Telegram message and prevents resending',
    () async {
      final group = post([tg]);
      final engine = PublishEngine(
        publishers: {
          tg: _FakePublisher(
            tg,
            (_, _, _) async => const PlatformPublishResult(
              platform: tg,
              status: PublishTargetStatus.failed,
              destinationId: '@studio',
              remotePostIds: ['42', '43'],
            ),
          ),
        },
      );
      final failed = await engine.execute(
        run: initial(group),
        group: group,
        mediaItems: const [],
        cancelToken: CancelToken(),
      );
      expect(failed.targets[tg]!.status, PublishTargetStatus.partialFailed);
      final retry = PublishStateMachine.planRetryFailed(
        failed,
        group,
        now: later,
      );
      expect(retry.targets[tg]!.remotePostId, '42');
      expect(
        () => transition(retry, tg, PublishTargetStatus.publishing),
        throwsStateError,
      );
      final done = transition(retry, tg, PublishTargetStatus.published);
      expect(done.targets[tg]!.destinationId, '@studio');
      expect(done.targets[tg]!.remotePostIds, ['42', '43']);
    },
  );

  test('retry restores both ID formats for v1 and list-only pin targets', () {
    final group = post([pin]);
    final run = initial(group);
    final target = run.targets[pin]!.copyWith(
      status: PublishTargetStatus.partialFailed,
      destinationId: 'board',
    );
    for (final partial in [
      target.copyWith(remotePostId: 'p1, p2, '),
      target.copyWith(remotePostIds: ['p1', 'p2']),
    ]) {
      final retry = PublishStateMachine.planRetryFailed(
        run.copyWith(targets: {pin: partial}),
        group,
        now: later,
      );
      expect(retry.targets[pin]!.remotePostId, 'p1,p2');
      expect(retry.targets[pin]!.remotePostIds, ['p1', 'p2']);
      expect(retry.targets[pin]!.destinationId, 'board');
    }
  });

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
      expect(done.targets[pin]!.remotePostIds, ['pin_1', 'pin_2']);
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
