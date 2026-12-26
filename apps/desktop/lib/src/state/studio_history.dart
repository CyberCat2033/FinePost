part of 'studio_view_model.dart';

extension _StudioHistory on StudioViewModel {
  Future<MediaItem?> _verifiedMedia(PublishedMediaSnapshot frame) async {
    final existing = _mediaById[frame.mediaId];
    final matches =
        existing != null &&
        existing.sourcePath == frame.sourcePath &&
        existing.artAssetPath == frame.artAssetPath &&
        (frame.sha256 == null || existing.sha256 == frame.sha256);
    final photo = matches
        ? existing
        : MediaItem(
            id: frame.mediaId,
            fileName: frame.fileName,
            sourcePath: frame.sourcePath,
            width: frame.width,
            height: frame.height,
            thumbnailPath: frame.previewPath,
            artAssetPath: frame.artAssetPath,
            sha256: frame.sha256,
          );
    if (frame.artAssetPath != null) return photo;
    try {
      final file = File(frame.sourcePath);
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file) return null;
      final expected = photo.sha256;
      if (expected != null && expected.isNotEmpty) {
        final digest = await sha256.bind(file.openRead()).first;
        if (digest.toString() != expected.toLowerCase()) return null;
      }
      return photo.copyWith(fileSizeBytes: stat.size);
    } on FileSystemException {
      return null;
    }
  }

  PublishedMediaSnapshot _frame(MediaItem item, int index, String? preview) =>
      PublishedMediaSnapshot(
        mediaId: item.id,
        fileName: item.fileName,
        sourcePath: item.sourcePath,
        previewPath: preview,
        artAssetPath: item.artAssetPath,
        width: item.width,
        height: item.height,
        sha256: item.sha256,
        position: index,
      );

  PlatformDraft _restoreDraft(PublishedTargetSnapshot target) => PlatformDraft(
    platform: target.platform,
    accountId: target.accountId,
    telegramChannelId: target.platform == PlatformKind.telegram
        ? target.destinationId
        : null,
    enabled: true,
    caption: target.caption,
    title: target.title,
    hashtags: target.hashtags,
    boardId: target.boardId,
    pinterestAllPhotos: target.pinterestAllPhotos,
  );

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

  Future<(PublishRun, PostGroup, List<MediaItem>)?> _prepareHistory(
    PostGroup group,
    PublishRun run,
    PublishRun? previous,
  ) async {
    final repo = _repository;
    if (repo == null && _publishEngine != null) {
      _persistenceError();
      return null;
    }
    final original = previous == null
        ? null
        : await historyController.loadSnapshot(run.id);
    if (_disposed) return null;
    if (previous != null) {
      if (!historyController.snapshotLoaded(run.id)) {
        _persistenceError();
        return null;
      }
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
      group = group.copyWith(stripGps: original?.stripGps ?? true);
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
            _frame(m, i, null),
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
        group = group.copyWith(
          title: original.groupTitle,
          mediaIds: frames.map((f) => f.mediaId).toList(),
          coverMediaId: historyCover(run, frames)?.mediaId,
          drafts: {
            ...group.drafts,
            for (final t in original.targets.values)
              t.platform: _restoreDraft(t),
          },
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
        final photo = await _verifiedMedia(frame);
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
        frames.add(_frame(item, index, preview));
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
      final draft = group.drafts[platform]!;
      drafts[platform] = PublishedTargetSnapshot(
        platform: platform,
        accountId: t.accountId,
        destinationId: t.destinationId,
        destinationLabel: t.destinationLabel,
        destinationAddress: t.destinationAddress,
        instagramAuthMode: t.instagramAuthMode,
        caption: draft.caption,
        title: draft.title,
        hashtags: draft.hashtags,
        boardId: draft.boardId,
        boardName: boardsForAccount(
          t.accountId,
        ).where((b) => b.id == draft.boardId).firstOrNull?.name,
        pinterestAllPhotos: draft.pinterestAllPhotos,
        tgAttachOriginals:
            platform == PlatformKind.telegram &&
            group.tgAttachOriginals &&
            frames.isNotEmpty,
        igCropMode: group.igCropMode,
      );
    }
    PublishedPostSnapshot? snapshot;
    if (drafts.length > (original?.targets.length ?? 0)) {
      snapshot = PublishedPostSnapshot(
        runId: run.id,
        groupTitle: run.groupTitle,
        paletteSeed: run.paletteSeed,
        capturedAt: original?.capturedAt ?? run.createdAt,
        stripGps: group.stripGps,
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
    _publishRuns[group.id] = run;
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
    );
    String? coverId;
    final photos = <MediaItem>[];
    final originalIds = snapshot.media.map((m) => m.mediaId).toSet();
    for (final frame in snapshot.media) {
      if (_disposed) return false;
      final photo = await _verifiedMedia(frame);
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
          : _restoreDraft(target).copyWith(
              enabled: PlatformRules.isPlatformEligible(
                platform,
                hasMedia: photos.isNotEmpty,
              ),
            );
    }
    final group = PostGroup(
      id: 'g_manual_${++_manualGroupSeq}',
      title: snapshot.groupTitle,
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
    final run = historyController.runById(runId);
    final group = _groups.where((g) => g.id == run?.groupId).firstOrNull;
    if (run == null ||
        group == null ||
        _publishRuns[group.id]?.id != runId ||
        (_publishEngine != null && StudioViewModel._isDemoSyntheticRun(run))) {
      _emitNotice(StudioNoticeKind.historyUnavailable);
      notifyListeners();
      return;
    }
    if (!PublishStateMachine.eligibleTargets(
      group,
    ).any((p) => run.targets[p]?.status.canRetry == true)) {
      _emitNotice(StudioNoticeKind.noPending);
      notifyListeners();
      return;
    }
    _showHistoryGroup(group);
    await publishActiveGroup(
      retryFailedOnly: true,
      confirmUnknownOutcomes: confirmUnknownOutcomes,
    );
  }

  void _showHistoryGroup(PostGroup group) {
    setNavigationPage(AppSection.studio);
    _searchQuery = '';
    selectGroup(group.id);
  }
}
