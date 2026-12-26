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
}
