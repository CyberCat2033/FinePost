import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as paths;

import 'history_controller.dart';

typedef ScheduleTimerFactory = Timer Function(Duration, void Function());

class LocalTimerScheduledPostRunner implements ScheduledPostRunner {
  LocalTimerScheduledPostRunner({
    required this.onDue,
    this.now = DateTime.now,
    this.timerFactory = Timer.new,
  });

  final Future<ScheduledPost?> Function(String) onDue;
  final DateTime Function() now;
  final ScheduleTimerFactory timerFactory;
  Timer? _timer;
  bool _disposed = false;

  @override
  Future<void> sync(List<ScheduledPost> queue) async {
    _timer?.cancel();
    _timer = null;
    if (_disposed) return;
    final delay = SchedulePlanner.delayUntilNext(queue, now().toUtc());
    if (delay == null) return;
    final next = SchedulePlanner.nextDuePost(queue)!;
    const day = Duration(days: 1);
    _timer = timerFactory(delay > day ? day : delay, () {
      _timer = null;
      if (_disposed) return;
      if (next.scheduledAtUtc.isAfter(now().toUtc())) {
        unawaited(sync(queue));
      } else {
        // The controller synchronizes the remaining queue after claiming.
        unawaited(triggerDuePost(next.id));
      }
    });
  }

  @override
  Future<ScheduledPost?> triggerDuePost(String scheduleId) async =>
      _disposed ? null : onDue(scheduleId);

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
  }
}

enum ScheduleError {
  past,
  targets,
  media,
  videoEditFailed,
  allCulled,
  invalidWatermark,
  storage,
  busy,
}

extension ScheduleActions on ScheduledPost {
  bool get canSchedule =>
      status == ScheduledPostStatus.scheduled ||
      status == ScheduledPostStatus.missed;
  bool get isTerminal => !canSchedule && status != ScheduledPostStatus.running;
}

String _uniqueId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

typedef ScheduleDispatch =
    Future<PublishRun> Function(
      PublishRun run,
      PostGroup group,
      List<MediaItem> photos,
      CancelToken token,
    );

class ScheduleController extends ChangeNotifier {
  ScheduleController({
    required this.repository,
    required this.history,
    required this.photosOf,
    required this.dispatchGroup,
    required this.bindingFor,
    required this.boardsFor,
    required this.dispatch,
    this.videoExport,
    this.pendingVideoEdits,
    this.skipOversizedFor,
    this.mediaCore,
    this.historyPreviewDir,
    this.lockPath,
    this.now = DateTime.now,
    ScheduleTimerFactory timerFactory = Timer.new,
  }) {
    _runner = LocalTimerScheduledPostRunner(
      now: now,
      timerFactory: timerFactory,
      onDue: triggerDuePost,
    );
  }

  final WorkspaceRepository? repository;
  final HistoryController history;
  final List<MediaItem> Function(PostGroup) photosOf;
  final PostGroup Function(PostGroup) dispatchGroup;
  final PublishTargetBinding Function(PostGroup, PlatformKind) bindingFor;
  final List<PinterestBoard> Function(String?) boardsFor;
  final ScheduleDispatch dispatch;
  final bool Function(String groupId)? skipOversizedFor;
  final VideoExportSettings Function()? videoExport;
  final Future<bool>? Function(PostGroup)? pendingVideoEdits;
  final MediaCoreClient? mediaCore;
  final String? historyPreviewDir;
  final String? lockPath;
  final DateTime Function() now;
  final String instanceId = _uniqueId();
  late final ScheduledPostRunner _runner;
  final _queue = <String, ScheduledPost>{};
  final _busy = <String>{};
  final _active = <CancelToken>{};
  final _pending = <Future<void>>{};
  RandomAccessFile? _lock;
  bool _disposed = false;
  Future<void>? _hydration;
  bool _ready = false;
  bool _pausedForUpdate = false;
  bool get available => _ready && !_disposed && !_pausedForUpdate;
  bool get hasActiveWork => _pending.isNotEmpty;

  // Pause before the first await so an imminent timer cannot claim a post.
  void pauseForUpdate() {
    if (hasActiveWork || _disposed) throw ScheduleError.busy;
    _pausedForUpdate = true;
    unawaited(_runner.sync(const []));
  }

  Future<void> releaseForUpdate() async {
    if (_pausedForUpdate) await _releaseQueue();
  }

  Future<void> resumeAfterUpdateFailure() async {
    if (_disposed || !_pausedForUpdate) return;
    _pausedForUpdate = false;
    if (_ready && _ownership == null) _ready = await acquireQueue();
    if (available) _sync();
  }

  DateTime get _utc => now().toUtc();
  List<ScheduledPost> get posts =>
      _queue.values.toList()
        ..sort((a, b) => a.scheduledAtUtc.compareTo(b.scheduledAtUtc));
  List<ScheduledPost> get missedPosts =>
      posts.where((p) => p.status == ScheduledPostStatus.missed).toList();
  int get missedCount =>
      _queue.values.where((p) => p.status == ScheduledPostStatus.missed).length;
  int get upcomingCount => _queue.values
      .where((p) => p.status == ScheduledPostStatus.scheduled)
      .length;
  bool busy(String id) => _busy.contains(id);

  Future<T> _track<T>(Future<T> Function() task) async {
    if (_disposed) throw ScheduleError.storage;
    if (_pausedForUpdate) throw ScheduleError.busy;
    final done = Completer<void>();
    _pending.add(done.future);
    try {
      return await task();
    } on ScheduleError {
      rethrow;
    } catch (_) {
      throw ScheduleError.storage;
    } finally {
      _pending.remove(done.future);
      done.complete();
    }
  }

  static final _owners = <String>{};
  String? _ownerKey;
  Future<bool>? _ownership;

  // Acquire before recovering History too. A second process may see an
  // in-flight scheduled run that is still publishing in the first process.
  Future<bool> acquireQueue() => _ownership ??= _track(() async {
    final path = lockPath;
    // Reserve before opening. Closing a second descriptor can drop POSIX locks.
    String key;
    if (path == null) {
      key = 'repository:${identityHashCode(repository)}';
    } else {
      final file = File(path);
      try {
        key = paths.canonicalize(
          await file.exists()
              ? await file.resolveSymbolicLinks()
              : paths.join(
                  await file.parent.resolveSymbolicLinks(),
                  paths.basename(path),
                ),
        );
      } on FileSystemException {
        return false;
      }
    }
    if (!_owners.add(key)) return false;
    _ownerKey = key;
    if (path == null) return true;
    try {
      _lock = await File(path).open(mode: FileMode.append);
      await _lock!.lock(FileLock.exclusive);
      return true;
    } on FileSystemException {
      await _releaseQueue();
      return false;
    }
  });

  Future<void> _releaseQueue() async {
    final key = _ownerKey;
    if (key == null) return;
    _ownerKey = null;
    try {
      await _lock?.close();
    } finally {
      _lock = null;
      _owners.remove(key);
      _ownership = null;
    }
  }

  Future<void> hydrate() => _hydration ??= _track(() async {
    final repo = repository;
    if (repo == null || !await acquireQueue()) return;
    final saved = (await repo.loadScheduledPosts()).map(_restored).toList();
    if (_disposed) return;
    final linked = <String, PublishRun>{};
    for (final post in saved) {
      _queue[post.id] = post;
      if (post.status == ScheduledPostStatus.running) {
        final run = await repo.findLatestPublishRunByScheduleId(post.id);
        if (run != null) linked[post.id] = run;
      }
    }
    if (_disposed) return;
    for (final changed in SchedulePlanner.reconcileOnStartup(
      saved,
      _utc,
      instanceId,
      linkedRunsByScheduleId: linked,
    )) {
      await _update(_queue[changed.id]!, changed);
    }
    _ready = true;
    _sync();
  });

  void _sync() {
    if (_disposed) return;
    unawaited(_runner.sync(_queue.values.where((p) => !busy(p.id)).toList()));
    notifyListeners();
  }

  Map<PlatformKind, PublishedTargetSnapshot> targetsFor(PostGroup group) {
    final bindings = {
      for (final p in PublishStateMachine.eligibleTargets(group))
        p: bindingFor(group, p),
    };
    for (final entry in bindings.entries) {
      final draft = group.drafts[entry.key]!;
      final route = entry.value;
      if (route.accountId == null ||
          route.destinationId == null ||
          (draft.accountId != null && draft.accountId != route.accountId) ||
          (entry.key == PlatformKind.telegram &&
              draft.telegramChannelId != null &&
              draft.telegramChannelId != route.destinationId)) {
        throw ScheduleError.targets;
      }
    }
    final plan = PublishStateMachine.planInitialRun(
      group,
      runId: '',
      now: _utc,
      targetBindings: bindings,
    );
    return {
      for (final t in plan.targets.values)
        t.platform: historyTarget(group, t, boardsFor(t.accountId)),
    };
  }

  void _validate(ScheduledPost post) {
    final at = _utc;
    if (!post.scheduledAtUtc.isAfter(at)) throw ScheduleError.past;
    if (post.snapshot.media.any(
      (f) =>
          f.sourcePath.isEmpty ||
          f.artAssetPath != null ||
          (f.sha256 ?? '').isEmpty,
    )) {
      throw ScheduleError.media;
    }
    try {
      SchedulePlanner.validate(post, at);
    } on ArgumentError {
      throw ScheduleError.targets;
    }
  }

  ScheduledPost planGroup(
    PostGroup group,
    DateTime local, {
    Map<PlatformKind, PublishedTargetSnapshot>? expectedTargets,
  }) {
    if (pendingVideoEdits?.call(group) != null) throw ScheduleError.busy;
    final hasPhotos = group.mediaIds.isNotEmpty;
    group = dispatchGroup(group);
    if (hasPhotos && group.mediaIds.isEmpty) throw ScheduleError.allCulled;
    if (group.watermarkOverride?.validate() != null) {
      throw ScheduleError.invalidWatermark;
    }
    final targets = targetsFor(group);
    if (expectedTargets != null && !mapEquals(targets, expectedTargets)) {
      throw ScheduleError.targets;
    }
    final media = photosOf(group);
    if (media.length != group.mediaIds.length) throw ScheduleError.media;
    for (final platform in targets.keys) {
      if (!PlatformRules.validateVideo(
        platform,
        media,
        videoExport: videoExport?.call() ?? const VideoExportSettings(),
      ).isEligible) {
        throw ScheduleError.media;
      }
    }
    final at = _utc;
    final id = 'schedule_${_uniqueId()}';
    final title = historyText(group.title);
    final post = ScheduledPost(
      id: id,
      groupId: group.id,
      title: title,
      scheduledAtUtc: local.toUtc(),
      timezoneName: local.toLocal().timeZoneName,
      createdAtUtc: at,
      updatedAtUtc: at,
      snapshot: PublishedPostSnapshot(
        runId: id,
        groupTitle: title,
        capturedAt: at,
        paletteSeed: historyMetadata(group.paletteSeed),
        stripGps: group.stripGps,
        watermark: group.watermarkOverride,
        coverMediaId: group.coverMediaId,
        skipOversizedTelegramOriginals:
            skipOversizedFor?.call(group.id) ?? false,
        media: [
          for (final (i, m) in media.indexed)
            historyFrame(m, i, m.isVideo ? m.thumbnailPath : null),
        ],
        targets: targets,
      ),
    );
    _validate(post);
    return post;
  }

  Future<ScheduledPost> scheduleGroup({
    required PostGroup group,
    required DateTime scheduledAtLocal,
    Map<PlatformKind, PublishedTargetSnapshot>? expectedTargets,
  }) => _track(() async {
    if (!available) throw ScheduleError.storage;
    while (true) {
      final pending = pendingVideoEdits?.call(group);
      if (pending == null) break;
      if (!await pending) throw ScheduleError.videoEditFailed;
      if (!available) throw ScheduleError.storage;
    }
    final plan = planGroup(
      group,
      scheduledAtLocal,
      expectedTargets: expectedTargets,
    );
    final String? logoDigest;
    try {
      logoDigest = (await prepareWatermark(plan.snapshot.watermark)).digest;
    } on WatermarkFailure {
      throw ScheduleError.invalidWatermark;
    }
    final photos = await _verifiedPhotos(plan.snapshot);
    final frames = <PublishedMediaSnapshot>[];
    for (final (i, photo) in photos.indexed) {
      if (_disposed) throw ScheduleError.storage;
      if (_pausedForUpdate) throw ScheduleError.busy;
      final preview = await prepareHistoryPreviewPath(
        photo,
        historyPreviewDir: historyPreviewDir,
        mediaCore: mediaCore,
      );
      frames.add(historyFrame(photo, i, preview));
    }
    final post = ScheduledPost(
      id: plan.id,
      groupId: plan.groupId,
      title: plan.title,
      scheduledAtUtc: plan.scheduledAtUtc,
      timezoneName: plan.timezoneName,
      createdAtUtc: plan.createdAtUtc,
      updatedAtUtc: _utc,
      snapshot: plan.snapshot.copyWith(
        media: frames,
        watermarkLogoSha256: logoDigest,
      ),
    );
    _validate(post);
    await repository!.saveScheduledPost(post);
    _queue[post.id] = post;
    _sync();
    return post;
  });

  ScheduledPost _restored(ScheduledPost post) => ScheduledPost(
    id: post.id,
    groupId: post.groupId,
    title: historyText(post.title),
    scheduledAtUtc: post.scheduledAtUtc,
    timezoneName: post.timezoneName,
    createdAtUtc: post.createdAtUtc,
    updatedAtUtc: post.updatedAtUtc,
    status: post.status,
    lastRunId: post.lastRunId,
    claimedBy: post.claimedBy,
    claimedAtUtc: post.claimedAtUtc,
    errorMessageSafe: historyMetadata(post.errorMessageSafe),
    snapshot: safeHistorySnapshot(post.snapshot),
  );

  Future<void> _reload(String id) async {
    final posts = await repository!.loadScheduledPosts();
    final saved = posts.where((p) => p.id == id).firstOrNull;
    if (saved == null) {
      _queue.remove(id);
    } else {
      _queue[id] = _restored(saved);
    }
  }

  Future<bool> _update(ScheduledPost previous, ScheduledPost updated) async {
    final saved = await repository!.updateScheduledPostIfUnchanged(
      updated,
      expectedStatus: previous.status,
      expectedUpdatedAtUtc: previous.updatedAtUtc,
      expectedClaimedBy: previous.claimedBy,
    );
    if (saved) {
      _queue[updated.id] = updated;
    } else {
      await _reload(previous.id);
    }
    return saved;
  }

  Future<void> _edit(String id, Future<void> Function(ScheduledPost) action) =>
      _track(() async {
        final post = _queue[id];
        if (!available || post == null || !_busy.add(id)) {
          throw ScheduleError.busy;
        }
        try {
          await action(post);
        } finally {
          _busy.remove(id);
          _sync();
        }
      });

  Future<void> reschedule(String scheduleId, DateTime newScheduledAtLocal) =>
      _edit(scheduleId, (p) async {
        if (!p.canSchedule) throw ScheduleError.busy;
        final now = _utc;
        final changed = p.copyWith(
          scheduledAtUtc: newScheduledAtLocal.toUtc(),
          timezoneName: newScheduledAtLocal.toLocal().timeZoneName,
          status: ScheduledPostStatus.scheduled,
          updatedAtUtc: now.isAfter(p.updatedAtUtc)
              ? now
              : p.updatedAtUtc.add(const Duration(microseconds: 1)),
          errorMessageSafe: null,
          claimedBy: null,
          claimedAtUtc: null,
        );
        _validate(changed);
        if (!await _update(p, changed)) throw ScheduleError.busy;
      });

  Future<void> cancel(String scheduleId) => _edit(scheduleId, (p) async {
    if (!p.canSchedule) throw ScheduleError.busy;
    final changed = p.copyWith(
      status: ScheduledPostStatus.cancelled,
      updatedAtUtc: _utc,
    );
    if (!await _update(p, changed)) throw ScheduleError.busy;
  });

  Future<void> delete(String scheduleId) => _edit(scheduleId, (p) async {
    if (!p.isTerminal) throw ScheduleError.busy;
    await repository!.deleteScheduledPost(p.id);
    _queue.remove(p.id);
  });

  Future<List<MediaItem>> _verifiedPhotos(
    PublishedPostSnapshot snapshot, {
    DispatchCopies? copies,
  }) async {
    final photos = <MediaItem>[];
    final frames = [...snapshot.media]
      ..sort((a, b) => a.position.compareTo(b.position));
    for (final frame in frames) {
      if (_disposed ||
          frame.artAssetPath != null ||
          (frame.sha256 ?? '').isEmpty) {
        throw ScheduleError.media;
      }
      final photo = await verifiedHistoryMedia(frame, copies: copies);
      if (photo == null) throw ScheduleError.media;
      photos.add(photo);
    }
    return photos;
  }

  Future<ScheduledPost?> publishNow(String scheduleId) =>
      _trigger(scheduleId, manual: true);

  Future<ScheduledPost?> triggerDuePost(String scheduleId) async {
    try {
      return await _trigger(scheduleId, manual: false);
    } on ScheduleError {
      // Storage failure: don't spin on an overdue deadline or retry a send.
      return null;
    }
  }

  Future<ScheduledPost?> _trigger(String id, {required bool manual}) =>
      _track(() async {
        final post = _queue[id];
        final at = _utc;
        if (!available ||
            post == null ||
            !post.canSchedule ||
            (!manual &&
                (post.status != ScheduledPostStatus.scheduled ||
                    post.scheduledAtUtc.isAfter(at))) ||
            !_busy.add(id)) {
          return null;
        }
        final token = CancelToken();
        _active.add(token);
        try {
          final repo = repository!;
          const grace = SchedulePlanner.defaultGraceWindow;
          if (!manual) {
            final missed = SchedulePlanner.reconcileMissed(
              [post],
              at,
              graceWindow: grace,
            ).singleOrNull;
            if (missed != null) {
              await _update(post, missed);
              return null;
            }
          }
          final claimed = await repo.claimScheduledPost(
            id,
            instanceId: instanceId,
            claimedAtUtc: at,
            allowMissed: manual,
            expectedScheduledAtUtc: post.scheduledAtUtc,
            graceWindow: grace,
          );
          if (!claimed) {
            await _reload(id);
            return null;
          }
          final running = post.copyWith(
            status: ScheduledPostStatus.running,
            updatedAtUtc: at,
            claimedBy: instanceId,
            claimedAtUtc: at,
          );
          _queue[id] = running;
          _sync();
          final finished = await _dispatch(running, token);
          return await _update(running, finished) ? finished : null;
        } catch (_) {
          if (_queue[id]?.status == ScheduledPostStatus.scheduled) {
            _queue[id] = post.copyWith(
              status: ScheduledPostStatus.missed,
              errorMessageSafe: 'schedule_storage_failed',
            );
          }
          throw ScheduleError.storage;
        } finally {
          _active.remove(token);
          _busy.remove(id);
          _sync();
        }
      });

  Future<ScheduledPost> _dispatch(ScheduledPost post, CancelToken token) async {
    final snapshot = post.snapshot;
    final copies = DispatchCopies();
    String? runId;
    var status = ScheduledPostStatus.failed;
    String? error;
    try {
      if (snapshot.hasCorruptWatermark) throw WatermarkFailure.corrupt;
      // Validate restored routes too. Only the original deadline, not the
      // current time, matters for a post already claimed for delivery.
      SchedulePlanner.validate(
        post,
        post.scheduledAtUtc.subtract(const Duration(microseconds: 1)),
      );
      final watermark = await prepareWatermark(
        snapshot.watermark,
        copies: copies,
        expectedDigest: snapshot.watermarkLogoSha256,
      );
      final photos = await _verifiedPhotos(snapshot, copies: copies);
      final targets = snapshot.targets;
      // Legacy scheduled snapshots stored the cover first.
      final cover = historyCover(
        null,
        snapshot.media,
        coverMediaId: snapshot.coverMediaId,
      );
      if (snapshot.coverMediaId != null && cover == null) {
        throw ScheduleError.media;
      }
      final group = PostGroup(
        id: post.groupId,
        title: snapshot.groupTitle,
        paletteSeed: snapshot.paletteSeed,
        mediaIds: photos.map((m) => m.id).toList(),
        coverMediaId: cover?.mediaId,
        stripGps: snapshot.stripGps,
        watermarkOverride: watermark.mark,
        tgAttachOriginals:
            targets[PlatformKind.telegram]?.tgAttachOriginals ?? false,
        igCropMode:
            targets[PlatformKind.instagram]?.igCropMode ??
            InstagramCropMode.original,
        drafts: {
          for (final t in targets.values) t.platform: restoreHistoryDraft(t),
        },
      );
      final run =
          PublishStateMachine.planInitialRun(
            group,
            runId: 'run_${_uniqueId()}',
            now: _utc,
            targetBindings: {
              for (final t in targets.values)
                t.platform: PublishTargetBinding(
                  accountId: t.accountId,
                  destinationId: t.destinationId,
                  destinationLabel: t.destinationLabel,
                  destinationAddress: t.destinationAddress,
                  instagramAuthMode: t.instagramAuthMode,
                  boardId: t.boardId,
                  standardAccess: t.standardAccess,
                ),
            },
          ).copyWith(
            scheduleId: post.id,
            coverPreviewPath: cover?.previewPath,
            coverArtAssetPath: cover?.artAssetPath,
          );
      final ordered = snapshot.copyWith(
        coverMediaId: cover?.mediaId,
        watermarkLogoSha256: watermark.digest,
        media: [...snapshot.media]
          ..sort((a, b) => a.position.compareTo(b.position)),
        runId: run.id,
      );
      await repository!.createPublishRun(run, snapshot: ordered);
      runId = run.id;
      history.upsertRun(run, snapshot: ordered);
      final result = await dispatch(run, group, photos, token);
      history.upsertRun(result);
      status = switch (result.overallStatus) {
        PublishRunStatus.published => ScheduledPostStatus.published,
        PublishRunStatus.partiallyPublished =>
          ScheduledPostStatus.partiallyPublished,
        _ => ScheduledPostStatus.failed,
      };
      await repository!.savePublishRun(result);
      if (status != ScheduledPostStatus.published) {
        error = 'schedule_publish_failed';
      }
    } on WatermarkFailure catch (failure) {
      error = failure.code;
    } catch (e) {
      error = e == ScheduleError.media
          ? 'schedule_media_changed'
          : 'schedule_publish_failed';
    } finally {
      await copies.close();
    }
    return post.copyWith(
      status: status,
      updatedAtUtc: _utc,
      lastRunId: runId,
      errorMessageSafe: error,
      claimedBy: null,
      claimedAtUtc: null,
    );
  }

  Future<void> syncRetry(PublishRun run) async {
    final post = _queue[run.scheduleId];
    if (!available ||
        post == null ||
        post.lastRunId != run.id ||
        run.overallStatus != PublishRunStatus.published ||
        (post.status != ScheduledPostStatus.partiallyPublished &&
            post.status != ScheduledPostStatus.failed)) {
      return;
    }
    await _edit(post.id, (current) async {
      await _update(
        current,
        current.copyWith(
          status: ScheduledPostStatus.published,
          updatedAtUtc: _utc,
          errorMessageSafe: null,
        ),
      );
    });
  }

  Future<void>? _closing;
  Future<void> get closed => _closing ?? Future.value();

  Future<void> _close() async {
    await Future.wait(_pending);
    await _releaseQueue();
  }

  @override
  void dispose() {
    _disposed = true;
    _runner.dispose();
    for (final token in _active) {
      token.cancel();
    }
    _closing = _close();
    super.dispose();
  }
}
