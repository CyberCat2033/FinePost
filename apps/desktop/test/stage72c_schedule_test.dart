import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_desktop/src/app.dart';
import 'package:finepost_desktop/src/state/schedule_controller.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_desktop/src/ui/dialogs/schedule_post_dialog.dart';
import 'package:finepost_desktop/src/ui/l10n_helpers.dart';
import 'package:finepost_desktop/src/ui/pages/schedule_page.dart';
import 'package:finepost_storage/finepost_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'studio_shell_test.dart' show keyed, press, tap;

const _tg = PlatformKind.telegram;
const _ig = PlatformKind.instagram;
const _pin = PlatformKind.pinterest;
const _hour = Duration(hours: 1);

class _Alarm implements Timer {
  _Alarm(this.delay, this.callback);
  final Duration delay;
  final void Function() callback;
  @override
  bool isActive = true;
  @override
  int tick = 0;
  @override
  void cancel() => isActive = false;
  void fire() {
    expect(isActive, isTrue);
    cancel();
    tick++;
    callback();
  }
}

class _Clock {
  DateTime now = DateTime(2030, 5, 20, 10);
  final alarms = <_Alarm>[];
  Iterable<_Alarm> get active => alarms.where((a) => a.isActive);
  Timer arm(Duration delay, void Function() callback) {
    expect(active, isEmpty);
    final timer = _Alarm(delay, callback);
    alarms.add(timer);
    return timer;
  }
}

class _Publisher extends Fake implements PlatformPublisher {
  _Publisher(this.kind);
  @override
  final PlatformKind kind;
  final jobs = <PublishJob>[];
  bool fail = false;
  void Function(PublishJob)? onJob;
  Completer<void>? gate;
  Completer<PublishJob>? started;
  PublishProgressCallback? progress;
  @override
  Future<PlatformPublishResult> publish(
    PublishJob job,
    CancelToken cancelToken, {
    PublishProgressCallback? onProgress,
  }) async {
    jobs.add(job);
    progress = onProgress;
    onJob?.call(job);
    started?.complete(job);
    await gate?.future;
    if (fail) throw StateError('sensitive adapter detail');
    return PlatformPublishResult(
      platform: kind,
      status: PublishTargetStatus.published,
      remotePostId: 'published-${jobs.length}',
    );
  }
}

PostGroup _group({bool photos = false}) => PostGroup(
  id: 'group',
  title: 'Harbour',
  stripGps: false,
  mediaIds: photos ? ['a', 'b'] : [],
  coverMediaId: photos ? 'b' : null,
  igCropMode: InstagramCropMode.crop4x5,
  tgAttachOriginals: photos,
  drafts: {
    for (final p in PlatformKind.values)
      p: PlatformDraft(
        platform: p,
        enabled: photos || p == _tg,
        caption: 'Morning light',
        accountId: '${p.name}1',
        telegramChannelId: p == _tg ? 'channel1' : null,
        boardId: p == _pin ? 'board1' : null,
        pinterestAllPhotos: p == _pin,
      ),
  },
);

ScheduledPost _post(
  String id,
  DateTime at, {
  ScheduledPostStatus status = ScheduledPostStatus.scheduled,
  bool corruptWatermark = false,
  List<PublishedMediaSnapshot> media = const [],
}) => ScheduledPost(
  id: id,
  groupId: 'group',
  title: id,
  scheduledAtUtc: at,
  timezoneName: at.timeZoneName,
  createdAtUtc: at.subtract(_hour),
  updatedAtUtc: at,
  status: status,
  claimedBy: status == ScheduledPostStatus.running ? 'old-instance' : null,
  claimedAtUtc: status == ScheduledPostStatus.running ? at : null,
  snapshot: PublishedPostSnapshot(
    runId: 'snapshot-$id',
    hasCorruptWatermark: corruptWatermark,
    capturedAt: at,
    groupTitle: id,
    media: media,
    targets: {
      _tg: PublishedTargetSnapshot(
        platform: _tg,
        accountId: 'telegram1',
        destinationId: 'channel1',
        destinationAddress: '@harbour',
        caption: 'Morning light',
      ),
    },
  ),
);

// SQLite quarantines malformed rows on read. Exercise the controller's
// independent guard with a repository that returns a damaged snapshot.
class _CorruptQueue extends Fake implements WorkspaceRepository {
  @override
  Future<List<ScheduledPost>> loadScheduledPosts() async => [
    _post('corrupt', DateTime.now().add(_hour), corruptWatermark: true),
  ];

  @override
  Future<bool> claimScheduledPost(
    String scheduleId, {
    required String instanceId,
    required DateTime claimedAtUtc,
    DateTime? expectedScheduledAtUtc,
    Duration graceWindow = SchedulePlanner.defaultGraceWindow,
    bool allowMissed = false,
  }) async => true;

  @override
  Future<bool> updateScheduledPostIfUnchanged(
    ScheduledPost updated, {
    required ScheduledPostStatus expectedStatus,
    required DateTime expectedUpdatedAtUtc,
    String? expectedClaimedBy,
  }) async => true;
}

class _Fixture {
  final repo = SqliteWorkspaceRepository.inMemory();
  final clock = _Clock();
  final publishers = {for (final p in PlatformKind.values) p: _Publisher(p)};
  late StudioViewModel vm;
  String? lockPath;
  ScheduleController get queue => vm.scheduleController;
  StudioViewModel model(_Clock c) => StudioViewModel(
    repository: repo,
    loadDemoData: false,
    scheduleClock: () => c.now,
    scheduleLockPath: lockPath,
    scheduleTimerFactory: c.arm,
    publishEngine: PublishEngine(publishers: publishers),
  );

  Future<void> start({
    bool photos = false,
    List<ScheduledPost> posts = const [],
  }) async {
    for (final n in [1, 2]) {
      for (final p in PlatformKind.values) {
        await repo.saveAccount(
          PlatformAccount(
            id: '${p.name}$n',
            platform: p,
            handle: '@studio$n',
            externalId: '100$n',
            isDefault: n == 1,
            standardAccess: n == 1,
            instagramAuthMode: n == 1
                ? InstagramAuthMode.facebookBusinessSystemUser
                : InstagramAuthMode.instagramLogin,
          ),
        );
      }
      await repo.saveTelegramChannel(
        TelegramChannel(
          id: 'channel$n',
          accountId: 'telegram$n',
          channelId: n == 1 ? '@harbour' : '@other',
          isDefault: n == 1,
        ),
      );
    }
    await repo.replaceWorkspace(
      mediaItems: [
        if (photos)
          for (final (i, id) in ['a', 'b'].indexed)
            MediaItem(
              id: id,
              sourcePath: 'assets/demo/autumn${i + 1}.png',
              fileName: '$id.png',
              sha256: sha256
                  .convert(
                    File('assets/demo/autumn${i + 1}.png').readAsBytesSync(),
                  )
                  .toString(),
            ),
      ],
      groups: [_group(photos: photos)],
    );
    for (final p in posts) {
      await repo.saveScheduledPost(p);
    }
    vm = model(clock);
    await vm.hydrate();
    addTearDown(() async {
      vm.dispose();
      await queue.closed;
      await repo.close();
    });
  }

  Future<StudioViewModel> restart(_Clock c) async {
    vm.dispose();
    await vm.flushPersistence();
    vm = model(c);
    await vm.hydrate();
    return vm;
  }

  Future<ScheduledPost> schedule([int hours = 1]) => queue.scheduleGroup(
    group: vm.activeGroup,
    scheduledAtLocal: clock.now.add(_hour * hours),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const mark = WatermarkConfig(mode: WatermarkMode.text, text: 'Artist');
  for (final uploadId in [null, 'container-3']) {
    test(
      'SQLite checkpoints uploads and gates interrupted publication (upload $uploadId)',
      () async {
        final f = _Fixture();
        await f.start(photos: true);
        f.vm
          ..togglePlatform(_tg)
          ..togglePlatform(_pin);
        final ig = f.publishers[_ig]!;
        final gate = ig.gate = Completer<void>();
        final started = ig.started = Completer<PublishJob>();
        final publishing = f.vm.publishActiveGroup();
        late PublishRun interrupted;
        try {
          await started.future;
          for (final id in [
            null,
            'container-1',
            'container-2',
            null,
            ?uploadId,
          ]) {
            ig.progress!(
              PublishTargetStatus.publishing,
              detail: 'uploading',
              intermediateUploadId: id,
              clearIntermediateUploadId: id == null,
            );
            await f.vm.flushPersistence();
            interrupted = (await f.repo.loadPublishHistory()).single;
            final target = interrupted.targets[_ig]!;
            expect(target.status, PublishTargetStatus.publishing);
            expect(target.intermediateUploadId, id);
            expect(target.effectiveRemotePostIds, isEmpty);
            expect(f.vm.isPublishingActiveGroup, isTrue);
          }
        } finally {
          gate.complete();
          await publishing;
          await f.vm.flushPersistence();
        }

        // Restart from precisely the SQLite state observed before completion.
        await f.repo.savePublishRun(interrupted);
        await f.restart(_Clock());
        await f.vm.flushPersistence();
        final recovered =
            (await f.repo.loadPublishHistory()).single.targets[_ig]!;
        expect(recovered.isOutcomeUnknown, isTrue);
        expect(recovered.intermediateUploadId, uploadId);
        ig.started = null;
        await f.vm.retryHistoryRun(interrupted.id);
        await f.vm.publishActiveGroup(retryFailedOnly: true);
        expect(ig.jobs, hasLength(1));
        await f.vm.retryHistoryRun(
          interrupted.id,
          confirmUnknownOutcomes: true,
        );
        expect(ig.jobs, hasLength(2));
        expect(ig.jobs.last.targets[_ig]!.intermediateUploadId, uploadId);
        final finalTarget =
            (await f.repo.loadPublishHistory()).single.targets[_ig]!;
        expect(finalTarget.status, PublishTargetStatus.published);
        expect(finalTarget.intermediateUploadId, isNull);
      },
    );
  }

  test(
    'GPS changes apply only to new targets while retries stay frozen',
    () async {
      final f = _Fixture();
      await f.start(photos: true);
      final tg = f.publishers[_tg]!..fail = true;
      f.vm
        ..togglePlatform(_ig)
        ..togglePlatform(_pin);
      await f.vm.publishActiveGroup();
      tg.fail = false;
      f.vm
        ..setStripGps(true)
        ..togglePlatform(_ig);
      await f.vm.publishActiveGroup();
      final ig = f.publishers[_ig]!.jobs.single;
      expect(tg.jobs, hasLength(2));
      expect(tg.jobs.last.runId, tg.jobs.first.runId);
      expect(tg.jobs.last.group.stripGps, isFalse);
      expect(ig.runId, isNot(tg.jobs.first.runId));
      expect(ig.group.stripGps, isTrue);
      expect((await f.repo.loadPublishSnapshot(ig.runId))!.stripGps, isTrue);
      expect(
        (await f.repo.loadPublishSnapshot(tg.jobs.first.runId))!.stripGps,
        isFalse,
      );
    },
  );

  test(
    'scheduled dispatch and History retry restore video metadata without Studio',
    () async {
      final f = _Fixture();
      await f.start(photos: true);
      final metadata = VideoMetadata(
        durationMs: 18000,
        coverTimestampMs: 5200,
        videoCodec: 'hevc',
        audioCodec: 'aac',
        fps: 29.97,
        rotationDegrees: 90,
        bitrateBps: 6000000,
        hasAudio: true,
        hasGpsMetadata: true,
        keyframePaths: ['frame1.jpg', 'frame2.jpg'],
      );
      final clip = f.vm
          .mediaById('a')!
          .copyWith(
            kind: MediaKind.video,
            fileName: 'harbour.mp4',
            video: metadata,
            width: 1920,
            height: 1080,
          );
      await f.repo.replaceWorkspace(
        mediaItems: [clip],
        groups: [
          _group().copyWith(mediaIds: [clip.id], coverMediaId: clip.id),
        ],
      );
      await f.restart(_Clock());
      final post = await f.schedule();
      expect(post.snapshot.media.single.video, metadata);
      await f.repo.replaceWorkspace(mediaItems: [], groups: []);
      await f.restart(_Clock());
      expect(f.vm.mediaById(clip.id), isNull);
      final tg = f.publishers[_tg]!..fail = true;
      final dispatched = await f.queue.publishNow(post.id);
      expect(tg.jobs.single.mediaItems.single.video, metadata);
      final runId = dispatched!.lastRunId!;
      expect(
        (await f.repo.loadPublishSnapshot(runId))!.media.single.video,
        metadata,
      );
      await f.restart(_Clock());
      tg.fail = false;
      await f.vm.retryHistoryRun(runId);
      expect(tg.jobs, hasLength(2));
      expect(tg.jobs.last.mediaItems.single.video, metadata);
    },
  );

  for (final (cull, watermark) in [
    (true, true),
    (true, false),
    (false, true),
    (false, false),
  ]) {
    test(
      'new Instagram target after Telegram, cull=$cull watermark=$watermark',
      () async {
        final f = _Fixture();
        await f.start(photos: true);
        f.vm
          ..togglePlatform(_ig)
          ..togglePlatform(_pin);
        await f.vm.publishActiveGroup();
        final original = f.publishers[_tg]!.jobs.single;
        if (cull) f.vm.toggleMediaCulled('a');
        if (watermark) f.vm.setDefaultWatermark(mark);
        f.vm.togglePlatform(_ig);
        final studio = f.vm.activeGroup;
        await f.vm.publishActiveGroup();
        final job = f.publishers[_ig]!.jobs.single;
        expect(job.runId == original.runId, !(cull || watermark));
        expect(job.mediaItems.map((m) => m.id), cull ? ['b'] : ['a', 'b']);
        expect(job.group.watermarkOverride, f.vm.effectiveWatermarkFor(studio));
        expect(f.vm.activeGroup, studio);
        expect(f.vm.activeGroupStatus, GroupStatusKind.published);
        if (cull || watermark) {
          expect((await f.repo.loadPublishSnapshot(job.runId))!.targets.keys, [
            _ig,
          ]);
          expect(
            (await f.repo.loadPublishSnapshot(original.runId))!.targets.keys,
            [_tg],
          );
        }
        await f.vm.flushPersistence();
        await f.restart(_Clock());
        await f.vm.publishActiveGroup();
        expect(f.publishers[_tg]!.jobs, hasLength(1));
        expect(f.publishers[_ig]!.jobs, hasLength(1));
      },
    );
  }

  test(
    'a failed target retries its frozen media alongside a changed new target',
    () async {
      final f = _Fixture();
      await f.start(photos: true);
      final tg = f.publishers[_tg]!..fail = true;
      f.vm
        ..togglePlatform(_ig)
        ..togglePlatform(_pin);
      await f.vm.publishActiveGroup();
      tg.fail = false;
      f.vm
        ..toggleMediaCulled('a')
        ..setWatermarkOverride(mark)
        ..togglePlatform(_ig);
      await f.vm.publishActiveGroup(confirmUnknownOutcomes: true);
      expect(tg.jobs, hasLength(2));
      expect(tg.jobs.last.runId, tg.jobs.first.runId);
      expect(tg.jobs.last.group.mediaIds, ['a', 'b']);
      expect(
        tg.jobs.last.group.watermarkOverride,
        tg.jobs.first.group.watermarkOverride,
      );
      final ig = f.publishers[_ig]!.jobs.single;
      expect(ig.runId, isNot(tg.jobs.first.runId));
      expect(ig.group.mediaIds, ['b']);
      expect(ig.group.watermarkOverride, mark);
    },
  );

  test(
    'text-only Telegram ignores incomplete default for live and schedule',
    () async {
      final f = _Fixture();
      await f.start();
      f.vm.setDefaultWatermark(const WatermarkConfig(mode: WatermarkMode.text));
      final post = await f.schedule();
      expect(post.snapshot.watermark, isNull);
      await f.vm.publishActiveGroup();
      expect(
        (await f.queue.publishNow(post.id))!.status,
        ScheduledPostStatus.published,
      );
      final jobs = f.publishers[_tg]!.jobs;
      expect(jobs, hasLength(2));
      for (final job in jobs) {
        expect(job.group.watermarkOverride, isNull);
        expect(job.mediaItems, isEmpty);
        expect(
          (await f.repo.loadPublishSnapshot(job.runId))!.watermark,
          isNull,
        );
      }
    },
  );

  test(
    'PNG content is frozen and only private verified copies reach publishers',
    () async {
      final f = _Fixture();
      await f.start(photos: true);
      final logo = File(
        'test/.stage73_logo_${pid}_${DateTime.now().microsecondsSinceEpoch}.png',
      );
      await logo.create(exclusive: true);
      addTearDown(() async {
        if (await logo.exists()) await logo.delete();
      });
      final bytes = await File('assets/demo/autumn1.png').readAsBytes();
      await logo.writeAsBytes(bytes);
      final digest = sha256.convert(bytes).toString();
      final png = WatermarkConfig(mode: WatermarkMode.png, logoPath: logo.path);
      f.vm
        ..togglePlatform(_ig)
        ..togglePlatform(_pin)
        ..setWatermarkOverride(png);
      final checks = <(String, int, int)>[];
      final tg = f.publishers[_tg]!..fail = true;
      tg.onJob = (job) {
        final copy = File(job.group.watermarkOverride!.logoPath!);
        checks.add((
          sha256.convert(copy.readAsBytesSync()).toString(),
          copy.statSync().mode & 511,
          copy.parent.statSync().mode & 511,
        ));
      };
      final changed = await f.schedule();
      final valid = await f.schedule(2);
      final missing = await f.schedule(3);
      await f.vm.publishActiveGroup();
      final id = tg.jobs.single.runId;
      await f.vm.flushPersistence();
      for (final snapshot in [
        (await f.repo.loadPublishSnapshot(id))!,
        (await f.repo.loadScheduledPosts()).first.snapshot,
      ]) {
        expect(snapshot.watermark, png);
        expect(snapshot.watermarkLogoSha256, digest);
      }
      await f.restart(_Clock());
      tg.fail = false;
      await logo.writeAsBytes(
        await File('assets/demo/autumn2.png').readAsBytes(),
      );
      await f.vm.retryHistoryRun(id, confirmUnknownOutcomes: true);
      expect(f.vm.latestNotice!.arg1, 'watermark_logo_tampered');
      final refused = await f.queue.publishNow(changed.id);
      expect(refused!.status, ScheduledPostStatus.failed);
      expect(refused.errorMessageSafe, 'watermark_logo_tampered');
      expect(refused.lastRunId, isNull);
      await logo.delete();
      await f.vm.retryHistoryRun(id, confirmUnknownOutcomes: true);
      expect(f.vm.latestNotice!.arg1, 'watermark_invalid');
      expect(
        (await f.queue.publishNow(missing.id))!.errorMessageSafe,
        'watermark_invalid',
      );
      expect(tg.jobs, hasLength(1));
      expect(await f.repo.loadPublishHistory(), hasLength(1));
      await logo.writeAsBytes(bytes);
      await f.vm.retryHistoryRun(id, confirmUnknownOutcomes: true);
      expect(
        (await f.queue.publishNow(valid.id))!.status,
        ScheduledPostStatus.published,
      );
      expect(tg.jobs, hasLength(3));
      expect(checks, hasLength(3));
      for (final (hash, fileMode, dirMode) in checks) {
        expect(hash, digest);
        if (!Platform.isWindows) {
          expect(fileMode, 384); // 0600
          expect(dirMode, 448); // 0700
        }
      }
      for (final job in tg.jobs) {
        final copy = File(job.group.watermarkOverride!.logoPath!);
        expect(copy.path, isNot(logo.path));
        expect(await copy.parent.exists(), isFalse);
        expect((await f.repo.loadPublishSnapshot(job.runId))!.watermark, png);
      }
    },
  );

  test(
    'corrupt frozen watermark blocks History and scheduled dispatch',
    () async {
      final f = _Fixture();
      await f.start(photos: true);
      f.publishers[_tg]!.fail = true;
      await f.vm.publishActiveGroup();
      final history = f.vm.historyController;
      final run = history.runs.single;
      final snapshot = history.snapshotFor(run.id)!;
      history.upsertRun(
        run,
        snapshot: snapshot.copyWith(hasCorruptWatermark: true, watermark: null),
      );
      await f.vm.retryHistoryRun(run.id, confirmUnknownOutcomes: true);
      expect(f.vm.latestNotice!.arg1, 'watermark_corrupt');
      expect(f.publishers[_tg]!.jobs, hasLength(1));
      final queue = ScheduleController(
        repository: _CorruptQueue(),
        history: history,
        dispatchGroup: f.queue.dispatchGroup,
        photosOf: f.queue.photosOf,
        boardsFor: f.queue.boardsFor,
        bindingFor: f.queue.bindingFor,
        dispatch: f.queue.dispatch,
      );
      addTearDown(() async {
        queue.dispose();
        await queue.closed;
      });
      await queue.hydrate();
      final refused = await queue.publishNow('corrupt');
      expect(refused!.errorMessageSafe, 'watermark_corrupt');
      expect(refused.status, ScheduledPostStatus.failed);
      expect(refused.lastRunId, isNull);
      expect(f.publishers[_tg]!.jobs, hasLength(1));
    },
  );

  for (final scheduled in [false, true]) {
    test(
      'Pinterest retry keeps second cover without previews, scheduled=$scheduled',
      () async {
        final f = _Fixture();
        await f.start(photos: true);
        f.vm.setPinterestAllPhotos(false);
        final pin = f.publishers[_pin]!..fail = true;
        if (scheduled) {
          final post = await f.schedule();
          expect(post.snapshot.coverMediaId, 'b');
          expect(post.snapshot.media.first.mediaId, 'a');
          await f.queue.publishNow(post.id);
        } else {
          await f.vm.publishActiveGroup();
        }
        final id = pin.jobs.single.runId;
        await f.vm.flushPersistence();
        final snapshot = (await f.repo.loadPublishSnapshot(id))!;
        expect(snapshot.coverMediaId, 'b');
        expect(snapshot.media.every((m) => m.previewPath == null), isTrue);
        await f.restart(_Clock());
        pin.fail = false;
        await f.vm.retryHistoryRun(id, confirmUnknownOutcomes: true);
        expect(pin.jobs, hasLength(2));
        for (final job in pin.jobs) {
          expect(job.group.coverMediaId, 'b');
          expect(job.group.mediaIds, ['a', 'b']);
          expect(job.group.drafts[_pin]!.pinterestAllPhotos, isFalse);
        }
      },
    );
  }

  test(
    'one shot runner clamps distant dates and sleeps with no scheduled posts',
    () async {
      final clock = _Clock();
      final due = <String>[];
      final runner = LocalTimerScheduledPostRunner(
        now: () => clock.now,
        timerFactory: clock.arm,
        onDue: (id) async {
          due.add(id);
          return null;
        },
      );
      await runner.sync([]);
      expect(clock.active, isEmpty);
      final at = clock.now.add(_hour * 30);
      await runner.sync([_post('later', at.add(_hour)), _post('first', at)]);
      expect(clock.active.single.delay, _hour * 24);
      clock.now = clock.now.add(_hour * 24);
      clock.active.single.fire();
      expect(clock.active.single.delay, _hour * 6);
      expect(due, isEmpty);
      clock.now = at;
      clock.active.single.fire();
      expect(due, ['first']);
      await runner.sync([
        _post('missed', at, status: ScheduledPostStatus.missed),
      ]);
      expect(clock.active, isEmpty);
      await runner.sync([_post('armed', at)]);
      runner.dispose();
      expect(clock.active, isEmpty);
    },
  );

  test(
    'nearest alarm moves on edits, auto-dispatch, cancellation and deletion',
    () async {
      final f = _Fixture();
      await f.start();
      expect(f.clock.active, isEmpty);
      final a = await f.schedule(3);
      final b = await f.schedule();
      expect(f.clock.active.single.delay, _hour);
      await f.queue.reschedule(b.id, f.clock.now.add(_hour * 4));
      expect(f.clock.active.single.delay, _hour * 3);
      await f.queue.cancel(a.id);
      expect(f.clock.active.single.delay, _hour * 4);
      await f.queue.delete(a.id);
      await f.schedule(5);
      expect(await f.queue.triggerDuePost(b.id), isNull);
      final done = Completer<void>();
      f.queue.addListener(() {
        if (!done.isCompleted &&
            f.queue.posts.first.status == ScheduledPostStatus.published &&
            !f.queue.busy(b.id)) {
          done.complete();
        }
      });
      f.clock.now = f.clock.now.add(_hour * 4);
      f.clock.active.single.fire();
      await done.future;
      expect(f.clock.active.single.delay, _hour);
      await f.queue.cancel(f.queue.posts.last.id);
      expect(f.clock.active, isEmpty);
      await f.queue.delete(b.id);
      expect((await f.repo.loadPublishHistory()).single.scheduleId, b.id);
    },
  );

  test(
    'startup persists missed deadlines and foreign running claims without sending',
    () async {
      final f = _Fixture();
      final now = f.clock.now;
      await f.start(
        posts: [
          _post('late', now.subtract(_hour)),
          _post('crashed', now, status: ScheduledPostStatus.running),
          _post('future', now.add(_hour)),
        ],
      );
      expect(f.queue.missedCount, 2);
      expect(f.queue.upcomingCount, 1);
      expect(f.clock.active.single.delay, _hour);
      expect(
        (await f.repo.loadScheduledPosts())
            .take(2)
            .every(
              (p) =>
                  p.status == ScheduledPostStatus.missed &&
                  p.claimedBy == null &&
                  p.claimedAtUtc == null,
            ),
        isTrue,
      );
      expect(await f.queue.triggerDuePost('late'), isNull);
      await f.queue.reschedule('crashed', now.add(const Duration(minutes: 10)));
      expect(f.queue.missedCount, 1);
      expect(f.publishers[_tg]!.jobs, isEmpty);
      expect(
        (await f.queue.publishNow('late'))!.status,
        ScheduledPostStatus.published,
      );
    },
  );

  test(
    'a second controller cannot recover an active lock or History run',
    () async {
      final lock = File('build/schedule-$pid.lock');
      addTearDown(() => lock.delete());
      final f = _Fixture()..lockPath = lock.path;
      await f.start();
      final p = await f.schedule();
      final publisher = f.publishers[_tg]!;
      final gate = publisher.gate = Completer<void>();
      final started = publisher.started = Completer<PublishJob>();
      final result = f.queue.publishNow(p.id);
      final job = await started.future;
      final other = f.model(_Clock());
      try {
        await other.hydrate();
        expect(other.scheduleController.available, isFalse);
        expect(await other.scheduleController.publishNow(p.id), isNull);
        expect(
          (await f.repo.loadScheduledPosts()).single.claimedBy,
          f.queue.instanceId,
        );
        expect(
          other.historyController.runById(job.runId)!.overallStatus,
          PublishRunStatus.inProgress,
        );
      } finally {
        other.dispose();
        await other.flushPersistence();
        gate.complete();
      }
      expect((await result)!.status, ScheduledPostStatus.published);
      await f.restart(f.clock);
      expect(f.queue.available, isTrue);
      expect(publisher.jobs, hasLength(1));
    },
  );

  test(
    'stale edits reload running or published posts without overwriting them',
    () async {
      final f = _Fixture();
      await f.start();
      for (final status in [
        ScheduledPostStatus.running,
        ScheduledPostStatus.published,
      ]) {
        for (final cancel in [false, true]) {
          final post = await f.schedule();
          final changed = post.copyWith(
            status: status,
            claimedBy: status == ScheduledPostStatus.running ? 'other' : null,
          );
          await f.repo.saveScheduledPost(changed);
          await expectLater(
            cancel
                ? f.queue.cancel(post.id)
                : f.queue.reschedule(post.id, f.clock.now.add(_hour * 2)),
            throwsA(ScheduleError.busy),
          );
          expect(f.queue.posts, contains(changed));
          expect(await f.repo.loadScheduledPosts(), contains(changed));
        }
      }
      expect(f.clock.active, isEmpty);
    },
  );

  test(
    'a terminal write cannot overwrite a different owner of the same claim',
    () async {
      final f = _Fixture();
      await f.start();
      final post = await f.schedule();
      final tg = f.publishers[_tg]!;
      final gate = tg.gate = Completer<void>();
      final started = tg.started = Completer<PublishJob>();
      final result = f.queue.publishNow(post.id);
      await started.future;
      final running = (await f.repo.loadScheduledPosts()).single;
      final changed = running.copyWith(claimedBy: 'other');
      await f.repo.saveScheduledPost(changed);
      gate.complete();
      expect(await result, isNull);
      expect(f.queue.posts.single, changed);
      expect((await f.repo.loadScheduledPosts()).single, changed);
    },
  );

  test('automatic dispatch includes the exact grace boundary', () async {
    final f = _Fixture();
    await f.start();
    final post = await f.schedule();
    f.clock.now = post.scheduledAtUtc.add(SchedulePlanner.defaultGraceWindow);
    expect(
      (await f.queue.triggerDuePost(post.id))!.status,
      ScheduledPostStatus.published,
    );
    expect(f.publishers[_tg]!.jobs, hasLength(1));
  });

  test(
    'stale deadline cannot claim an edited post even inside grace',
    () async {
      final f = _Fixture();
      await f.start();
      final post = await f.schedule();
      final edited = post.copyWith(
        scheduledAtUtc: post.scheduledAtUtc.subtract(
          const Duration(seconds: 5),
        ),
        updatedAtUtc: post.updatedAtUtc.add(const Duration(seconds: 1)),
      );
      await f.repo.saveScheduledPost(edited);
      f.clock.now = post.scheduledAtUtc;
      expect(await f.queue.triggerDuePost(post.id), isNull);
      expect(f.publishers[_tg]!.jobs, isEmpty);
      expect(f.queue.posts.single, edited);
      expect(f.clock.active.single.delay, Duration.zero);
    },
  );

  test(
    'a late timer wake persists Missed and arms the next deadline',
    () async {
      final f = _Fixture();
      await f.start();
      final post = await f.schedule();
      await f.schedule(2);
      final done = Completer<void>();
      f.queue.addListener(() {
        if (!done.isCompleted && !f.queue.busy(post.id)) done.complete();
      });
      f.clock.now = post.scheduledAtUtc.add(const Duration(seconds: 31));
      f.clock.active.single.fire();
      await done.future;
      expect(f.queue.missedPosts.single.id, post.id);
      expect(
        (await f.repo.loadScheduledPosts()).first.status,
        ScheduledPostStatus.missed,
      );
      expect(f.clock.active.single.delay, _hour - const Duration(seconds: 31));
      expect(f.publishers[_tg]!.jobs, isEmpty);
      expect(await f.repo.loadPublishHistory(), isEmpty);
    },
  );

  test(
    'recovery links completed and partially published runs without sending again',
    () async {
      final f = _Fixture();
      await f.start(photos: true);
      for (final fail in [false, true]) {
        f.publishers[_ig]!.fail = fail;
        final post = await f.schedule(fail ? 2 : 1);
        await f.queue.publishNow(post.id);
        // Simulate exit between saving the run and finalizing its schedule.
        await f.repo.saveScheduledPost(
          post.copyWith(
            status: ScheduledPostStatus.running,
            claimedBy: 'interrupted',
            claimedAtUtc: f.clock.now,
          ),
        );
      }
      await f.restart(f.clock);
      expect(f.queue.posts.map((p) => p.status), [
        ScheduledPostStatus.published,
        ScheduledPostStatus.partiallyPublished,
      ]);
      expect(f.queue.missedPosts, isEmpty);
      for (final post in await f.repo.loadScheduledPosts()) {
        expect(post.claimedBy, isNull);
        expect(
          f.vm.historyController.runById(post.lastRunId!)!.scheduleId,
          post.id,
        );
        expect(await f.queue.publishNow(post.id), isNull);
      }
      expect(f.publishers[_tg]!.jobs, hasLength(2));
    },
  );

  test(
    'atomic claims exclude concurrent runner, manual trigger and second instance',
    () async {
      final f = _Fixture();
      await f.start();
      final p = await f.schedule();
      final otherClock = _Clock();
      final other = f.model(otherClock);
      addTearDown(other.dispose);
      await other.hydrate();
      expect(other.scheduleController.instanceId, isNot(f.queue.instanceId));
      f.clock.now = otherClock.now = f.clock.now.add(_hour);
      final results = await Future.wait([
        f.queue.triggerDuePost(p.id),
        f.queue.publishNow(p.id),
        other.scheduleController.triggerDuePost(p.id),
      ]);
      expect(results.nonNulls, hasLength(1));
      expect(f.publishers[_tg]!.jobs, hasLength(1));
      expect(f.clock.active, isEmpty);
      expect(otherClock.active, isEmpty);
      expect(await f.repo.loadPublishHistory(), hasLength(1));
    },
  );

  test(
    'frozen routes, media order, cover, captions and GPS survive edits and reload',
    () async {
      final f = _Fixture();
      await f.start(photos: true);
      final post = await f.schedule();
      f.vm.setStripGps(true);
      for (final p in PlatformKind.values) {
        f.vm.updateDraftCaption(p, 'Edited');
        f.vm.setGroupPlatformAccount(p, '${p.name}2');
      }
      f.vm.updateDraftBoard('other');
      f.vm.setGroupTelegramChannel('channel2');
      await f.vm.flushPersistence();
      expect(f.vm.activeGroup.stripGps, isTrue);
      final restored = await f.restart(_Clock());
      final sent = await restored.scheduleController.publishNow(post.id);
      expect(sent!.status, ScheduledPostStatus.published);
      final run = restored.historyController.runs.single;
      expect(run.scheduleId, post.id);
      expect(run.id, sent.lastRunId);
      expect((await f.repo.loadPublishHistory()).single.scheduleId, post.id);
      final frozen = await f.repo.loadPublishSnapshot(run.id);
      expect(frozen!.stripGps, isFalse);
      expect(frozen.targets[_pin]!.standardAccess, isTrue);
      for (final p in PlatformKind.values) {
        final job = f.publishers[p]!.jobs.single;
        expect(job.group.drafts[p]!.caption, 'Morning light');
        expect(job.group.stripGps, isFalse);
        expect(job.group.coverMediaId, 'b');
        expect(job.mediaItems.map((m) => m.id), ['a', 'b']);
        expect(job.targets[p]!.accountId, '${p.name}1');
      }
      expect(run.targets[_tg]!.destinationAddress, '@harbour');
      expect(run.targets[_tg]!.destinationId, 'channel1');
      expect(run.targets[_ig]!.destinationAddress, '1001');
      expect(
        run.targets[_ig]!.instagramAuthMode,
        InstagramAuthMode.facebookBusinessSystemUser,
      );
      expect(run.targets[_pin]!.boardId, 'board1');
      expect(run.targets[_pin]!.standardAccess, isTrue);
    },
  );

  test(
    'running claims cannot be edited or deleted while waiting for delivery',
    () async {
      final f = _Fixture();
      await f.start();
      final post = await f.schedule();
      final gate = f.publishers[_tg]!.gate = Completer<void>();
      final running = Completer<void>();
      f.queue.addListener(() {
        if (!running.isCompleted &&
            f.queue.posts.single.status == ScheduledPostStatus.running) {
          running.complete();
        }
      });
      final result = f.queue.publishNow(post.id);
      await running.future;
      expect(f.clock.active, isEmpty);
      expect(
        (await f.repo.loadScheduledPosts()).single.claimedBy,
        f.queue.instanceId,
      );
      await expectLater(f.queue.delete(post.id), throwsA(ScheduleError.busy));
      await expectLater(f.queue.cancel(post.id), throwsA(ScheduleError.busy));
      await expectLater(
        f.queue.reschedule(post.id, f.clock.now.add(_hour)),
        throwsA(ScheduleError.busy),
      );
      gate.complete();
      expect((await result)!.status, ScheduledPostStatus.published);
    },
  );

  test(
    'a mismatched source digest prevents insertion and leaves the timer idle',
    () async {
      final f = _Fixture();
      await f.start(photos: true);
      final items = await f.repo.loadMediaItems();
      await f.repo.saveMediaItems([
        items.first.copyWith(sha256: sha256.convert([1]).toString()),
      ]);
      final otherClock = _Clock();
      final other = await f.restart(otherClock);
      await expectLater(
        other.scheduleController.scheduleGroup(
          group: other.activeGroup,
          scheduledAtLocal: otherClock.now.add(_hour),
        ),
        throwsA(ScheduleError.media),
      );
      expect(await f.repo.loadScheduledPosts(), isEmpty);
      expect(otherClock.active, isEmpty);
    },
  );

  test(
    'partial publication stores safe summary and linked History details',
    () async {
      final f = _Fixture();
      await f.start(photos: true);
      f.publishers[_ig]!.fail = true;
      final result = await f.queue.publishNow((await f.schedule()).id);
      expect(result!.status, ScheduledPostStatus.partiallyPublished);
      expect(result.errorMessageSafe, 'schedule_publish_failed');
      expect(
        f.vm.historyController
            .runById(result.lastRunId!)!
            .targets[_ig]!
            .errorCode,
        'unexpected_error',
      );
      expect(await f.queue.publishNow(result.id), isNull);
    },
  );

  test(
    'scheduled partial retry survives workspace deletion and a newer run',
    () async {
      final f = _Fixture();
      await f.start(photos: true);
      f.vm.setSkipOversizedTelegramOriginals(true);
      final post = await f.schedule();
      f.vm.setSkipOversizedTelegramOriginals(false);
      final tg = f.publishers[_tg]!..fail = true;
      final result = (await f.queue.publishNow(post.id))!;
      final id = result.lastRunId!;
      expect(f.vm.publishRunFor(post.groupId)!.id, id);
      expect(result.status, ScheduledPostStatus.partiallyPublished);
      expect(tg.jobs.single.skipOversizedTelegramOriginals, isTrue);
      expect(
        (await f.repo.loadPublishSnapshot(id))!.skipOversizedTelegramOriginals,
        isTrue,
      );
      tg.fail = false;
      f.clock.now = f.clock.now.add(const Duration(seconds: 1));
      final newer = (await f.queue.publishNow((await f.schedule()).id))!;
      expect(tg.jobs.last.skipOversizedTelegramOriginals, isFalse);
      await f.repo.replaceWorkspace(mediaItems: [], groups: []);
      await f.restart(f.clock);
      await f.vm.retryHistoryRun(id);
      expect(
        f.vm.historyController.runById(id)!.overallStatus,
        PublishRunStatus.published,
      );
      expect(f.vm.publishRunFor(post.groupId)!.id, newer.lastRunId);
      expect(tg.jobs, hasLength(3));
      expect(tg.jobs.last.runId, id);
      expect(tg.jobs.last.skipOversizedTelegramOriginals, isTrue);
      expect(f.publishers[_ig]!.jobs, hasLength(2));
      expect(f.publishers[_pin]!.jobs, hasLength(2));
      expect(f.queue.posts.first.status, ScheduledPostStatus.published);
      expect(
        (await f.repo.loadScheduledPosts()).first.status,
        ScheduledPostStatus.published,
      );
      expect(
        (await f.repo.findLatestPublishRunByScheduleId(post.id))!.overallStatus,
        PublishRunStatus.published,
      );
    },
  );

  test(
    'schedule and immutable retry dispatch verified private bytes and clean up',
    () async {
      final f = _Fixture();
      const bytes = [1, 2, 3];
      final source = await File('build/schedule-$pid.jpg').writeAsBytes(bytes);
      addTearDown(() => source.delete());
      final post = _post(
        'copy',
        f.clock.now.add(_hour),
        media: [
          PublishedMediaSnapshot(
            mediaId: 'image',
            fileName: 'image.jpg',
            sourcePath: source.path,
            sha256: sha256.convert(bytes).toString(),
          ),
        ],
      );
      await f.start(posts: [post]);
      final tg = f.publishers[_tg]!;
      for (final retry in [false, true]) {
        await source.writeAsBytes(bytes);
        tg.fail = !retry;
        final gate = tg.gate = Completer<void>();
        final started = tg.started = Completer<PublishJob>();
        final dispatch = retry
            ? f.vm.retryHistoryRun(tg.jobs.first.runId)
            : f.queue.publishNow(post.id);
        final job = await started.future;
        final copy = File(job.mediaItems.single.sourcePath);
        try {
          expect(copy.path, isNot(source.path));
          await source.writeAsBytes([9]);
          expect(await copy.readAsBytes(), bytes);
          if (!Platform.isWindows) {
            expect((await copy.stat()).mode & 0x1ff, 0x180);
            expect((await copy.parent.stat()).mode & 0x1ff, 0x1c0);
          }
          final saved = (await f.repo.loadPublishSnapshot(job.runId))!;
          expect(saved.media.single.sourcePath, source.path);
        } finally {
          gate.complete();
          await dispatch;
        }
        expect(await copy.parent.exists(), isFalse);
        if (!retry) {
          await f.vm.retryHistoryRun(job.runId);
          expect(tg.jobs, hasLength(1));
          expect(f.vm.latestNotice?.kind, StudioNoticeKind.historyRetryUnsafe);
        }
      }
      expect(f.queue.posts.single.status, ScheduledPostStatus.published);
    },
  );

  test(
    'queue, dispatch and saved History share sanitized titles and captions',
    () async {
      final f = _Fixture();
      await f.start();
      const caption = 'Basic photography /botanical/ Bearer example';
      const safe = 'Basic photography /botanical/ [REDACTED]';
      final draft = f.vm.activeGroup.drafts[_tg]!.copyWith(
        caption: caption,
        title: 'api_key=example',
        hashtags: ['token=example'],
      );
      final group = f.vm.activeGroup.copyWith(
        title: 'Bearer example',
        paletteSeed: 'secret=example',
        drafts: {_tg: draft},
      );
      final post = await f.queue.scheduleGroup(
        group: group,
        scheduledAtLocal: f.clock.now.add(_hour),
      );
      expect(post.title, '[REDACTED]');
      expect(post.snapshot.groupTitle, post.title);
      expect(post.snapshot.paletteSeed, 'secret=[REDACTED]');
      expect(post.snapshot.targets[_tg]!.caption, safe);
      expect(post.snapshot.targets[_tg]!.title, 'api_key=[REDACTED]');
      expect(post.snapshot.targets[_tg]!.hashtags, ['token=[REDACTED]']);
      expect(f.queue.posts.single, (await f.repo.loadScheduledPosts()).single);
      final runId = (await f.queue.publishNow(post.id))!.lastRunId!;
      final job = f.publishers[_tg]!.jobs.single;
      expect(job.group.drafts[_tg]!.caption, safe);
      expect(job.group.title, post.title);
      expect((await f.repo.loadPublishHistory()).single.groupTitle, post.title);
      expect(
        await f.repo.loadPublishSnapshot(runId),
        post.snapshot.copyWith(runId: runId),
      );
      expect(
        f.vm.historyController.snapshotFor(runId),
        await f.repo.loadPublishSnapshot(runId),
      );
    },
  );

  test(
    'manual History freezes redaction and oversized-original preference',
    () async {
      final f = _Fixture();
      await f.start(photos: true);
      final tg = f.publishers[_tg]!..fail = true;
      f.vm.updateDraftCaption(_tg, 'Basic photography Bearer example');
      f.vm.setSkipOversizedTelegramOriginals(true);
      await f.vm.publishActiveGroup();
      final id = tg.jobs.single.runId;
      final saved = (await f.repo.loadPublishSnapshot(id))!;
      expect(saved.targets[_tg]!.caption, 'Basic photography [REDACTED]');
      expect(saved.skipOversizedTelegramOriginals, isTrue);
      f.vm.setSkipOversizedTelegramOriginals(false);
      f.vm.togglePlatform(_tg);
      tg.fail = false;
      await f.vm.retryHistoryRun(id);
      expect(tg.jobs, hasLength(2));
      for (final job in tg.jobs) {
        expect(job.group.drafts[_tg]!.caption, saved.targets[_tg]!.caption);
        expect(job.skipOversizedTelegramOriginals, isTrue);
      }
    },
  );

  test(
    'missing or changed disk originals fail closed before dispatch',
    () async {
      final f = _Fixture();
      final at = f.clock.now.add(_hour);
      await f.start(
        posts: [
          for (final path in ['assets/demo/autumn1.png', 'missing.png'])
            _post(
              path,
              at,
              media: [
                PublishedMediaSnapshot(
                  mediaId: 'a',
                  fileName: 'a.png',
                  sourcePath: path,
                  sha256: sha256.convert([1]).toString(),
                  position: 0,
                ),
              ],
            ),
        ],
      );
      for (final p in f.queue.posts) {
        final result = await f.queue.publishNow(p.id);
        expect(result!.status, ScheduledPostStatus.failed);
        expect(result.errorMessageSafe, 'schedule_media_changed');
        expect(result.lastRunId, isNull);
      }
      expect(f.publishers[_tg]!.jobs, isEmpty);
      expect(await f.repo.loadPublishHistory(), isEmpty);
      expect(
        (await f.repo.loadScheduledPosts()).every(
          (p) => p.status == ScheduledPostStatus.failed,
        ),
        isTrue,
      );
    },
  );

  test('rejects invalid time, missing routes and unsafe deletion', () async {
    final f = _Fixture();
    await f.start();
    await expectLater(f.schedule(0), throwsA(ScheduleError.past));
    final group = f.vm.activeGroup;
    for (final drafts in <Map<PlatformKind, PlatformDraft>>[
      {},
      {_tg: group.drafts[_tg]!.copyWith(accountId: 'missing')},
      {_tg: group.drafts[_tg]!.copyWith(caption: '')},
    ]) {
      await expectLater(
        f.queue.scheduleGroup(
          group: group.copyWith(drafts: drafts),
          scheduledAtLocal: f.clock.now.add(_hour),
        ),
        throwsA(ScheduleError.targets),
      );
    }
    final post = await f.schedule();
    await expectLater(f.queue.delete(post.id), throwsA(ScheduleError.busy));
    await expectLater(
      f.queue.reschedule(post.id, f.clock.now),
      throwsA(ScheduleError.past),
    );
    expect(f.clock.active.single.delay, _hour);
  });

  for (final size in const [Size(900, 700), Size(1600, 900)]) {
    for (final lang in ['en', 'ru']) {
      testWidgets(
        'Studio, dialog, agenda and missed actions $lang $size at 2x',
        (tester) async {
          final f = _Fixture();
          final now = f.clock.now;
          await f.start(
            posts: [
              for (var i = 1; i <= 3; i++)
                _post('Late $i', now.subtract(_hour * i)),
            ],
          );
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = size;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: const TextScaler.linear(2),
                disableAnimations: true,
              ),
              child: FinePostApp(viewModel: f.vm, locale: Locale(lang)),
            ),
          );
          await tester.pumpAndSettle();
          f.vm.togglePlatform(_tg);
          await tester.pumpAndSettle();
          expect(
            tester.widget<OutlinedButton>(keyed('btn_schedule')).onPressed,
            isNull,
          );
          f.vm.togglePlatform(_tg);
          await tester.pumpAndSettle();
          await tap(tester, keyed('btn_schedule'));
          final dialog = find.byType(SchedulePostDialog);
          expect(dialog, findsOneWidget);
          final l = tester.element(dialog).l10n;
          expect(find.textContaining('@harbour'), findsWidgets);
          await tap(tester, keyed('schedule_date'));
          expect(find.byType(DatePickerDialog), findsOneWidget);
          await press(tester, LogicalKeyboardKey.escape);
          await tap(tester, keyed('schedule_time'));
          expect(find.byType(TimePickerDialog), findsOneWidget);
          await press(tester, LogicalKeyboardKey.escape);
          await tap(tester, find.text(l.scheduleMorning));
          await tap(tester, keyed('schedule_confirm'));
          expect(dialog, findsNothing);
          expect(
            f.queue.posts.last.scheduledAtUtc.toLocal(),
            DateTime(2030, 5, 21, 9),
          );
          await press(tester, LogicalKeyboardKey.keyS);
          expect(find.byType(SchedulePage), findsOneWidget);
          expect(find.byType(FpMiniCalendar), findsOneWidget);
          final banner = keyed('schedule_missed_banner');
          Finder action(String label) =>
              find.descendant(of: banner, matching: find.text(label)).first;
          await tap(tester, action(l.scheduleNow));
          expect(f.queue.missedCount, 2);
          await tap(tester, action(l.scheduleReschedule));
          await tap(tester, keyed('schedule_confirm'));
          expect(f.queue.missedCount, 1);
          await tap(tester, action(l.actionCancel));
          expect(banner, findsNothing);
          await tap(
            tester,
            find.descendant(
              of: find.byType(FpMiniCalendar),
              matching: find.text('21'),
            ),
          );
          expect(find.text('Late 1'), findsNothing);
          await tap(tester, find.text(l.scheduleAllDays));
          await tap(tester, find.text(l.scheduleScheduled).first);
          await press(tester, LogicalKeyboardKey.keyJ);
          await press(tester, LogicalKeyboardKey.keyK);
          await press(tester, LogicalKeyboardKey.enter);
          expect(dialog, findsOneWidget);
          await press(tester, LogicalKeyboardKey.escape);
          expect(dialog, findsNothing);
          await press(tester, LogicalKeyboardKey.escape);
          await tap(tester, find.text(l.scheduleOpenHistory));
          expect(f.vm.section, AppSection.history);
          expect(f.vm.historyController.isDrawerOpen, isTrue);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
