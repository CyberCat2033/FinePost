part of 'studio_view_model.dart';

extension _StudioHistory on StudioViewModel {
  PublishTargetBinding _scheduleBinding(
    PostGroup group,
    PlatformKind platform,
  ) {
    final draft = group.drafts[platform]!;
    final route = _targetBinding(group, platform);
    if (platform == PlatformKind.telegram) {
      final channelId =
          draft.telegramChannelId ?? activePreset?.telegramChannelId;
      if (channelId != null && route.destinationId != channelId) {
        throw ScheduleError.targets;
      }
      final channels = telegramChannels;
      if (channelId == null &&
          channels.length > 1 &&
          channels.where((c) => c.isDefault).length != 1) {
        throw ScheduleError.targets;
      }
    } else {
      final preset = platform == PlatformKind.instagram
          ? activePreset?.instagramAccountId
          : activePreset?.pinterestAccountId;
      if (draft.accountId == null &&
          preset != null &&
          route.accountId != preset) {
        throw ScheduleError.targets;
      }
      final options = accountsFor(platform);
      if (draft.accountId == null &&
          preset == null &&
          options.length > 1 &&
          options.where((a) => a.isDefault).length != 1) {
        throw ScheduleError.targets;
      }
    }
    return route;
  }

  Future<PublishRun> _dispatchScheduled(
    PublishRun run,
    PostGroup group,
    List<MediaItem> photos,
    CancelToken token,
  ) async {
    final result = await runZoned(
      () => _publishWithEngine(
        _publishEngine ?? PublishEngine(publishers: const {}),
        group,
        run,
        photos,
        token,
        _instagramGeneration(run.targets[PlatformKind.instagram]?.accountId),
        scheduledDispatch: true,
      ),
      zoneValues: {
        this: Map.of(_accountGenerations),
        _publishingTier: run.targets[PlatformKind.pinterest]?.standardAccess,
      },
    );
    await _persistTail;
    return result;
  }

  // Resolve only the saved route. A legacy Pinterest destination is a board,
  // and a legacy Telegram destination can be a raw chat address.
  PublishTargetState _retryTarget(
    PublishTargetState queued,
    PublishTargetState previous,
    PublishedTargetSnapshot? frozen,
  ) {
    final platform = queued.platform;
    final id = queued.accountId ?? frozen?.accountId;
    final account = id == null
        ? legacyAccountFor(platform)
        : _account(platform, id);
    final destination =
        queued.destinationId ?? frozen?.destinationId ?? previous.destinationId;
    var address = queued.destinationAddress ?? frozen?.destinationAddress;
    final mode = queued.instagramAuthMode ?? frozen?.instagramAuthMode;
    PublishTargetState blocked(String code) => previous.copyWith(
      errorCode: previous.isOutcomeUnknown ? previous.errorCode : code,
      errorMessageSafe: null,
      updatedAt: queued.updatedAt,
    );
    if (account == null) {
      if (id != null ||
          platform == PlatformKind.pinterest ||
          accountsFor(platform).isNotEmpty ||
          (platform == PlatformKind.telegram && _channels.isNotEmpty)) {
        return blocked('ambiguous_legacy_target');
      }
      return queued;
    }
    TelegramChannel? channel;
    if (platform == PlatformKind.telegram && id == null) {
      address ??= previous
          .copyWith(destinationId: destination)
          .legacyTelegramAddress;
      if (address == null) {
        channel = destination == null
            ? telegramChannels.singleOrNull
            : telegramChannelById(destination);
        if (channel?.accountId != account.id) {
          return blocked('ambiguous_legacy_target');
        }
        address = channel!.channelId;
      }
    }
    final instagram = platform == PlatformKind.instagram;
    if (instagram) {
      if (id == null &&
          destination != null &&
          StudioViewModel.isInstagramAccountId(destination)) {
        address ??= destination;
      }
      if (!StudioViewModel.matchesInstagramTarget(
        queued.copyWith(destinationAddress: address, instagramAuthMode: mode),
        account,
      )) {
        return blocked('ig_target_account_mismatch');
      }
      address ??= account.externalId.isEmpty ? null : account.externalId;
    }
    final pinterest = platform == PlatformKind.pinterest;
    return queued.copyWith(
      accountId: account.id,
      destinationId: platform == PlatformKind.telegram
          ? channel?.id ?? destination
          : account.id,
      destinationLabel:
          queued.destinationLabel ??
          frozen?.destinationLabel ??
          (platform == PlatformKind.telegram
              ? channel?.displayName
              : account.displayName),
      destinationAddress: address,
      instagramAuthMode: instagram ? mode ?? account.instagramAuthMode : null,
      boardId:
          queued.boardId ??
          frozen?.boardId ??
          (pinterest && id == null ? destination : null),
      standardAccess: pinterest
          ? queued.standardAccess ?? account.standardAccess
          : null,
    );
  }

  Future<bool> _needsFreshRun(
    PostGroup group,
    PublishRun previous,
    PublishedPostSnapshot? snapshot,
  ) async {
    if (snapshot == null || snapshot.hasCorruptWatermark) return true;
    final frames = [...snapshot.media]
      ..sort((a, b) => a.position.compareTo(b.position));
    final cover = historyCover(
      previous,
      frames,
      coverMediaId: snapshot.coverMediaId,
    );
    if (frames.length != group.mediaIds.length ||
        cover?.mediaId != group.coverMediaId ||
        snapshot.stripGps != group.stripGps ||
        snapshot.watermark != group.watermarkOverride) {
      return true;
    }
    for (final (index, frame) in frames.indexed) {
      final item = mediaById(group.mediaIds[index]);
      if (item == null ||
          item.id != frame.mediaId ||
          item.kind != frame.kind ||
          item.video?.coverTimestampMs != frame.coverTimestampMs ||
          item.video?.durationMs != frame.durationMs ||
          item.sourcePath != frame.sourcePath ||
          (item.sha256 != null && item.sha256 != frame.sha256)) {
        return true;
      }
    }
    if (snapshot.watermark?.mode != WatermarkMode.png) return false;
    final current = await prepareWatermark(group.watermarkOverride);
    return current.digest != snapshot.watermarkLogoSha256;
  }

  Future<(PublishRun, PostGroup, List<MediaItem>)?> _prepareHistory(
    PostGroup group,
    PublishRun run,
    PublishRun? previous,
    PublishedPostSnapshot? original,
    DispatchCopies copies,
  ) async {
    final skipOversized = skipOversizedTelegramOriginalsFor(group.id);
    final repo = _repository;
    run = safeHistoryRun(run);
    if (repo == null && _publishEngine != null) {
      _persistenceError();
      return null;
    }
    if (_disposed) return null;
    if (original?.hasCorruptWatermark == true) throw WatermarkFailure.corrupt;
    if (previous != null) {
      final targets = {...run.targets};
      for (final t in run.targets.values) {
        final old = previous.targets[t.platform];
        if (t.status == PublishTargetStatus.queued &&
            old != null &&
            old.status.canRetry) {
          targets[t.platform] = _retryTarget(
            t,
            old,
            original?.targets[t.platform],
          );
        }
      }
      run = run.copyWith(targets: targets);
      if (!targets.values.any((t) => t.status == PublishTargetStatus.queued)) {
        _saveRun(run.copyWith(completedAt: DateTime.now()));
        _emitNotice(StudioNoticeKind.publishFailed);
        notifyListeners();
        return null;
      }
      group = group.copyWith(
        stripGps: original?.stripGps ?? true,
        watermarkOverride: original?.watermark,
      );
    }
    final active = run.targets.values.where(
      (t) => t.status == PublishTargetStatus.queued,
    );
    final photos = <MediaItem>[];
    final frames = <PublishedMediaSnapshot>[];
    if (previous != null) {
      if (original == null) {
        for (final t in active) {
          if ((t.platform == PlatformKind.telegram &&
                  (t.commentStatus != CommentDeliveryStatus.notApplicable ||
                      t.effectiveRemotePostIds.isNotEmpty)) ||
              (t.platform == PlatformKind.pinterest &&
                  (run.photoCount > 1 ||
                      t.effectiveRemotePostIds.isNotEmpty ||
                      group.drafts[t.platform]?.pinterestAllPhotos == true))) {
            return _refuseRetry();
          }
        }
        frames.addAll([
          for (final (i, m) in orderedPhotosOf(group).indexed)
            historyFrame(m, i, null),
        ]);
      } else {
        if (active.any(
          (t) =>
              previous.targets.containsKey(t.platform) &&
              !original.targets.containsKey(t.platform),
        )) {
          return _refuseRetry();
        }
        frames.addAll(original.media);
        frames.sort((a, b) => a.position.compareTo(b.position));
        final cover = historyCover(
          run,
          frames,
          coverMediaId: original.coverMediaId,
        );
        if (original.coverMediaId != null && cover == null) {
          return _refuseRetry();
        }
        group = group.copyWith(
          title: original.groupTitle,
          mediaIds: frames.map((f) => f.mediaId).toList(),
          coverMediaId: cover?.mediaId,
          tgAttachOriginals:
              original.targets[PlatformKind.telegram]?.tgAttachOriginals ??
              group.tgAttachOriginals,
          igCropMode:
              original.targets[PlatformKind.instagram]?.igCropMode ??
              group.igCropMode,
        );
      }
      if (frames.length != run.photoCount) return _refuseRetry();
      for (final frame in frames) {
        if (_disposed) return null;
        final photo = await verifiedHistoryMedia(
          frame,
          existing: _mediaById[frame.mediaId],
          copies: copies,
        );
        if (photo == null) return _refuseRetry();
        photos.add(photo);
      }
    } else {
      photos.addAll(orderedPhotosOf(group));
      for (final (index, item) in photos.indexed) {
        if (_disposed) return null;
        final preview = await prepareHistoryPreviewPath(
          item,
          historyPreviewDir: _historyPreviewDir,
          mediaCore: _mediaCore,
        );
        frames.add(await captureHistoryFrame(item, index, preview));
      }
      final cover =
          frames.where((m) => m.mediaId == group.coverMediaId).firstOrNull ??
          frames.firstOrNull;
      run = run.copyWith(
        coverPreviewPath: cover?.previewPath,
        coverArtAssetPath: cover?.artAssetPath,
      );
    }
    final drafts = {...?original?.targets};
    for (final t in active) {
      final platform = t.platform;
      if (previous?.targets.containsKey(platform) == true ||
          drafts.containsKey(platform)) {
        continue;
      }
      drafts[platform] = historyTarget(group, t, boardsForAccount(t.accountId));
    }
    final watermark = await prepareWatermark(
      group.watermarkOverride,
      copies: copies,
      expectedDigest: original?.watermarkLogoSha256,
    );
    PublishedPostSnapshot? snapshot;
    if (drafts.length > (original?.targets.length ?? 0)) {
      snapshot = PublishedPostSnapshot(
        runId: run.id,
        groupTitle: run.groupTitle,
        paletteSeed: run.paletteSeed,
        capturedAt: original?.capturedAt ?? run.createdAt,
        stripGps: group.stripGps,
        watermark: group.watermarkOverride,
        watermarkLogoSha256: watermark.digest,
        coverMediaId: group.coverMediaId,
        skipOversizedTelegramOriginals:
            original?.skipOversizedTelegramOriginals ?? skipOversized,
        media: frames,
        targets: drafts,
      );
    }
    await _persistTail;
    if (_disposed) return null;
    try {
      if (previous == null) {
        await repo?.createPublishRun(run, snapshot: snapshot);
      } else {
        if (snapshot != null) await repo?.savePublishSnapshot(snapshot);
        await repo?.savePublishRun(run);
      }
    } catch (_) {
      _persistenceError();
      return null;
    }
    group = group.copyWith(
      title: run.groupTitle,
      watermarkOverride: watermark.mark,
      paletteSeed: run.paletteSeed,
      drafts: {
        ...group.drafts,
        for (final t in drafts.values) t.platform: restoreHistoryDraft(t),
      },
    );
    historyController.upsertRun(run, snapshot: snapshot);
    return (run, group, photos);
  }

  Null _refuseRetry() {
    _emitNotice(StudioNoticeKind.historyRetryUnsafe);
    notifyListeners();
    return null;
  }

  Future<bool> _duplicateHistoryRunToStudio(String runId) async {
    final snapshot = await historyController.loadSnapshot(runId);
    if (_disposed) return false;
    if (snapshot == null) {
      _emitNotice(StudioNoticeKind.historyUnavailable);
      notifyListeners();
      return false;
    }
    final cover = historyCover(
      historyController.runById(runId),
      snapshot.media,
      coverMediaId: snapshot.coverMediaId,
    );
    String? coverId;
    final photos = <MediaItem>[];
    final originalIds = snapshot.media.map((m) => m.mediaId).toSet();
    for (final frame in snapshot.media) {
      if (_disposed) return false;
      final photo = await verifiedHistoryMedia(
        frame,
        existing: _mediaById[frame.mediaId],
      );
      if (photo == null) continue;
      String id;
      do {
        id = 'm_${++_importSeq}';
      } while (originalIds.contains(id) || _mediaById.containsKey(id));
      photos.add(photo.copyWith(id: id));
      if (frame == cover) coverId = id;
    }
    if (_disposed) return false;
    for (final photo in photos) {
      _mediaOrder.add(photo);
      _mediaById[photo.id] = photo;
    }
    final drafts = <PlatformKind, PlatformDraft>{};
    for (final platform in PlatformKind.values) {
      final target = snapshot.targets[platform];
      drafts[platform] = target == null
          ? PlatformDraft(platform: platform, enabled: false)
          : restoreHistoryDraft(target).copyWith(
              enabled: PlatformRules.isPlatformEligible(
                platform,
                hasMedia: photos.isNotEmpty,
              ),
            );
    }
    final group = PostGroup(
      id: 'g_manual_${++_manualGroupSeq}',
      title: snapshot.groupTitle,
      stripGps: snapshot.stripGps,
      watermarkOverride: snapshot.watermark,
      mediaIds: photos.map((m) => m.id).toList(),
      coverMediaId: coverId ?? photos.firstOrNull?.id,
      isManualLocked: true,
      paletteSeed: snapshot.paletteSeed,
      drafts: drafts,
      tgAttachOriginals:
          snapshot.targets[PlatformKind.telegram]?.tgAttachOriginals ?? false,
      igCropMode:
          snapshot.targets[PlatformKind.instagram]?.igCropMode ??
          InstagramCropMode.original,
    );
    _groups = [
      group,
      for (final (i, other) in _groups.indexed)
        other.copyWith(sortOrder: i + 1),
    ];
    _showHistoryGroup(group);
    _persistWorkspaceSnapshot();
    _emitNotice(
      photos.length == snapshot.media.length
          ? StudioNoticeKind.historyDuplicated
          : StudioNoticeKind.historyMissingMedia,
    );
    notifyListeners();
    await flushPersistence();
    return true;
  }

  Future<void> _retryHistoryRun(
    String runId, {
    required bool confirmUnknownOutcomes,
  }) async {
    if (_disposed || _applyingUpdate) return;
    final run = historyController.runById(runId);
    if (run == null ||
        (_publishEngine != null && StudioViewModel._isDemoSyntheticRun(run)) ||
        (run.scheduleId != null && !scheduleController.available)) {
      _emitNotice(StudioNoticeKind.historyUnavailable);
      notifyListeners();
      return;
    }
    if (run.overallStatus == PublishRunStatus.inProgress ||
        isPublishingGroup(run.groupId) ||
        (run.scheduleId != null && scheduleController.busy(run.scheduleId!))) {
      return;
    }
    final snapshot = await historyController.loadSnapshot(runId);
    if (_disposed ||
        _applyingUpdate ||
        isPublishingGroup(run.groupId) ||
        historyController.runById(runId) != run) {
      return;
    }
    // Only legacy runs without a snapshot need a live Studio group.
    final group = snapshot != null
        ? PostGroup(
            id: run.groupId,
            watermarkOverride: snapshot.watermark,
            mediaIds: snapshot.media.map((m) => m.mediaId).toList(),
            drafts: {
              for (final t in snapshot.targets.values)
                t.platform: restoreHistoryDraft(t),
            },
          )
        : _publishRuns[run.groupId]?.id == runId && run.scheduleId == null
        ? _groups.where((g) => g.id == run.groupId).firstOrNull
        : null;
    if (group == null) {
      _emitNotice(StudioNoticeKind.historyUnavailable);
      notifyListeners();
      return;
    }
    final retry = PublishStateMachine.planRetryFailed(
      run,
      group,
      now: DateTime.now(),
      confirmUnknownOutcomes: confirmUnknownOutcomes,
    );
    if (!retry.targets.values.any(
      (t) => t.status == PublishTargetStatus.queued,
    )) {
      _emitNotice(StudioNoticeKind.noPending);
      notifyListeners();
      return;
    }
    await _executePublish(group, retry, run, true, null);
    await _persistTail;
  }

  void _showHistoryGroup(PostGroup group) {
    setNavigationPage(AppSection.studio);
    _searchQuery = '';
    selectGroup(group.id);
  }
}
