part of 'studio_view_model.dart';

const supportedVideoExtensions = {'mp4', 'mov', 'webm', 'mkv', 'm4v'};

bool _isVideoPath(String path) => supportedVideoExtensions.contains(
  p.extension(path).toLowerCase().substring(1),
);

class _VideoEdit {
  final token = CancelToken();
  final saved = Completer<bool>();
}

class _VideoState {
  _VideoState(this.client);
  final VideoMediaClient? client;
  final pending = <String, _VideoEdit>{};
  VideoToolStatus? tools;
  bool checking = false;
  bool checkedHardware = false;
  bool safeZone = false;
  int pathRevision = 0;
}

extension StudioVideoTools on StudioViewModel {
  MediaItem? videoOf(PostGroup group) =>
      keptPhotosOf(group).where((item) => item.isVideo).firstOrNull;
  MediaItem? get activeVideo => videoOf(activeGroup);
  bool get showReelsSafeZoneOverlay => _video.safeZone;
  bool get checkingVideoTools => _video.checking;
  bool get checkedVideoHardware => _video.checkedHardware;
  VideoToolStatus? get videoToolStatus => _video.tools;
  bool videoBusy(String id) => _video.pending.containsKey(id);

  Future<bool>? _pendingVideoEdits(PostGroup group) {
    if (_video.pending.isEmpty) return null;
    final edits = [
      for (final id in group.mediaIds)
        if (_video.pending[id] case final edit?) edit.saved.future,
    ];
    if (edits.isEmpty) return null;
    if (edits.length == 1) return edits.single;
    return Future.wait(edits).then((results) => results.every((ok) => ok));
  }

  String get _cacheDir =>
      _thumbnailCacheDir ??
      p.join(Directory.systemTemp.path, 'finepost_thumbs');

  VideoValidation videoValidation(PostGroup group, PlatformKind platform) =>
      PlatformRules.validateVideo(
        platform,
        keptPhotosOf(group),
        videoExport: settings.videoExport,
      );

  bool hasBlockedVideoTarget(PostGroup group) =>
      videoOf(group) != null &&
      PublishStateMachine.eligibleTargets(
        group,
      ).any((platform) => !videoValidation(group, platform).isEligible);

  void toggleReelsSafeZoneOverlay() {
    _video.safeZone = !_video.safeZone;
    if (_video.safeZone && activeVideo != null) {
      _previewChannel = PlatformKind.instagram;
    }
    notifyListeners();
  }

  void updateVideoExportSettings(VideoExportSettings next) {
    final old = settings.videoExport;
    if (!StudioViewModel.isSafeMetadata(next.ffmpegPath ?? '') ||
        !StudioViewModel.isSafeMetadata(next.ffprobePath ?? '')) {
      _persistenceError();
      return;
    }
    if (old.ffmpegPath != next.ffmpegPath ||
        old.ffprobePath != next.ffprobePath) {
      _video.pathRevision++;
      _video.tools = null;
      _video.checkedHardware = false;
    }
    _updateSettings(settings.copyWith(videoExport: next));
  }

  Future<void> probeVideoTools({bool probeHardware = false}) async {
    if (_video.checking || _disposed) return;
    final revision = _video.pathRevision;
    final config = settings.videoExport;
    _video.checking = true;
    notifyListeners();
    VideoToolStatus? status;
    try {
      status = await _video.client?.detectTools(
        ffmpegPath: config.ffmpegPath,
        ffprobePath: config.ffprobePath,
        probeHardware: probeHardware,
      );
    } catch (_) {
      // Keep process diagnostics and local paths out of the UI.
    } finally {
      _video.checking = false;
      if (!_disposed && revision == _video.pathRevision) {
        _video.tools =
            status ??
            const VideoToolStatus(
              ffmpegAvailable: false,
              ffprobeAvailable: false,
            );
        _video.checkedHardware = probeHardware;
      }
      notifyListeners();
    }
  }

  Future<MediaProbeResult?> _probeClip(String path, CancelToken token) async {
    final client = _video.client;
    if (client == null) return null;
    try {
      final result = await client.probeVideo(
        path,
        thumbnailCacheDir: _cacheDir,
        maxKeyframeEdge: 768,
        cancelToken: token,
      );
      if (!result.ok ||
          result.video == null ||
          (result.thumbnailPath?.isEmpty ?? true)) {
        return null;
      }
      return result;
    } catch (_) {
      return null;
    }
  }

  PostGroup _videoGroup(MediaItem item) => PostGroup(
    id: 'video-${item.id}',
    title: item.fileName,
    mediaIds: [item.id],
    coverMediaId: item.id,
    capturedAt: item.capturedAt,
    sortOrder: _groups.length,
    isManualLocked: true,
    stripGps: settings.videoExport.stripMetadata,
    drafts: _defaultPhotoDrafts(),
  );

  Future<Uint8List?> previewVideoFrame(
    MediaItem item,
    int ms,
    CancelToken token,
  ) async {
    final client = _video.client;
    if (client == null || _disposed) return null;
    final output = File(p.join(_cacheDir, 'scrub_${++_nextId}.jpg'));
    try {
      final path = await client.extractPosterFrame(
        item.sourcePath,
        outputPath: output.path,
        timestampMs: ms,
        maxEdge: 768,
        cancelToken: token,
      );
      if (token.isCancelled || _disposed) return null;
      return await File(path).readAsBytes();
    } catch (_) {
      return null;
    } finally {
      try {
        if (await output.exists()) await output.delete();
      } on IOException {
        // The thumbnail cache can be cleared independently.
      }
    }
  }

  Future<void> setVideoCoverTimestamp(String mediaId, int timestampMs) =>
      _editVideo(mediaId, (item, video, token) async {
        final ms = timestampMs.clamp(0, video.durationMs);
        final client = _video.client;
        final poster = await client?.extractPosterFrame(
          item.sourcePath,
          outputPath: p.join(_cacheDir, 'cover_${++_nextId}_$ms.jpg'),
          timestampMs: ms,
          cancelToken: token,
        );
        if (poster == null || poster.isEmpty) throw const FormatException();
        return item.copyWith(
          video: video.copyWith(coverTimestampMs: ms),
          thumbnailPath: poster,
        );
      });

  Future<void> refreshVideoKeyframes(String mediaId) =>
      _editVideo(mediaId, (item, video, token) async {
        final paths = await _video.client?.extractKeyframes(
          item.sourcePath,
          outputDir: p.join(_cacheDir, 'frames_${++_nextId}'),
          maxEdge: 768,
          cancelToken: token,
        );
        if (paths == null || paths.isEmpty) throw const FormatException();
        return item.copyWith(video: video.copyWith(keyframePaths: paths));
      });

  Future<void> _editVideo(
    String id,
    Future<MediaItem> Function(MediaItem, VideoMetadata, CancelToken) edit,
  ) async {
    final item = mediaById(id);
    final video = item?.video;
    if (item == null ||
        !item.isVideo ||
        video == null ||
        _disposed ||
        _applyingUpdate ||
        videoBusy(id) ||
        _groups.any(
          (g) => g.mediaIds.contains(id) && isPublishingGroup(g.id),
        )) {
      return;
    }
    final pending = _video.pending[id] = _VideoEdit();
    var saved = false;
    notifyListeners();
    try {
      final updated = await edit(item, video, pending.token);
      final current = mediaById(id);
      if (_disposed ||
          pending.token.isCancelled ||
          current == null ||
          current.id != updated.id ||
          current.sourcePath != item.sourcePath) {
        return;
      }
      final next = current.copyWith(
        video: updated.video,
        thumbnailPath: updated.thumbnailPath,
      );
      _mediaById[id] = next;
      _mediaOrder[_mediaOrder.indexWhere((m) => m.id == id)] = next;
      final repo = _repository;
      if (repo == null) {
        saved = true;
      } else {
        _enqueuePersist(() async {
          await repo.saveMediaItems([next]);
          saved = true;
        });
        await _persistTail;
      }
    } catch (_) {
      // The failure notice below also covers cancellation and failed writes.
    } finally {
      _video.pending.remove(id);
      final success = saved && !_disposed && !pending.token.isCancelled;
      pending.saved.complete(success);
      if (!success && !_disposed) _emitNotice(StudioNoticeKind.videoEditFailed);
      notifyListeners();
    }
  }
}
