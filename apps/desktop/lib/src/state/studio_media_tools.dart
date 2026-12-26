part of 'studio_view_model.dart';

extension StudioMediaTools on StudioViewModel {
  List<MediaItem> keptPhotosOf(PostGroup group) =>
      activeMediaItems(orderedPhotosOf(group));

  BurstCullAnalysis get cullAnalysis {
    final photos = orderedPhotosOf(activeGroup);
    final blur = settings.cullBlurThreshold;
    final burst = settings.cullBurstHammingThreshold;
    // Caption typing and preview changes must not repeat pairwise comparisons.
    final cache = _cullCache;
    if (cache != null &&
        cache.blur == blur &&
        cache.burst == burst &&
        listEquals(cache.photos, photos)) {
      return cache.analysis;
    }
    final analysis = BurstCuller.analyze(
      photos,
      config: BurstCullingConfig(
        blurThreshold: blur,
        burstHammingThreshold: burst,
      ),
    );
    _cullCache = (photos: photos, blur: blur, burst: burst, analysis: analysis);
    return analysis;
  }

  void updateCullingThresholds({
    double? blurThreshold,
    int? burstHammingThreshold,
  }) => _updateSettings(
    settings.copyWith(
      cullBlurThreshold: blurThreshold?.clamp(0.0, 100.0),
      cullBurstHammingThreshold: burstHammingThreshold?.clamp(0, 64),
    ),
  );

  void toggleMediaCulled(String mediaId) {
    final photo = mediaById(mediaId);
    if (photo == null ||
        photo.isVideo ||
        !activeGroup.mediaIds.contains(mediaId)) {
      return;
    }
    _saveCuration([
      photo.copyWith(
        isCulled: !photo.isCulled,
        cullReason: photo.isCulled ? null : CullReason.manual,
        burstGroupId: null,
      ),
    ]);
  }

  void applyRecommendedCulls() => _saveCuration(
    BurstCuller.applyRecommendations(
      orderedPhotosOf(activeGroup),
      cullAnalysis,
    ),
  );

  void restoreAllCulled() => _saveCuration([
    for (final m in orderedPhotosOf(activeGroup))
      m.copyWith(isCulled: false, cullReason: null, burstGroupId: null),
  ]);

  void _saveCuration(List<MediaItem> photos) {
    final group = activeGroup;
    if (photos.isEmpty) return;
    for (final m in photos) {
      _mediaById[m.id] = m;
    }
    for (var i = 0; i < _mediaOrder.length; i++) {
      _mediaOrder[i] = _mediaById[_mediaOrder[i].id]!;
    }
    final cover = coverPhotoOf(group);
    if (_mediaById[_selectedPhotoId]?.isCulled != false) {
      _selectedPhotoId = cover?.id;
    }
    _replaceGroup(
      group.copyWith(
        coverMediaId: cover?.id,
        paletteSeed: cover?.dominantColorHex ?? group.paletteSeed,
      ),
      mediaChanged: true,
    );
    notifyListeners();
  }

  MediaItem? previewPhotoOf(PostGroup group) {
    final photo = activePhotoOf(group);
    return photo?.isCulled == true ? coverPhotoOf(group) : photo;
  }

  void stepPreviewPhoto(int delta) {
    final group = activeGroup;
    final photos = keptPhotosOf(group);
    if (photos.isEmpty) return;
    final current = previewPhotoOf(group);
    final index = photos.indexWhere((m) => m.id == current?.id);
    selectPhoto(group.id, photos[(index + delta) % photos.length].id);
  }

  WatermarkConfig effectiveWatermarkFor(PostGroup group) =>
      group.watermarkOverride ?? settings.defaultWatermark;

  void setUseGlobalDefault(bool useGlobalDefault) => setWatermarkOverride(
    useGlobalDefault ? null : effectiveWatermarkFor(activeGroup),
  );

  void setWatermarkOverride(WatermarkConfig? value) {
    if (!hasGroups || activeGroup.watermarkOverride == value) return;
    if (value != null && !_safeWatermark(value)) return;
    _replaceGroup(activeGroup.copyWith(watermarkOverride: value));
    notifyListeners();
  }

  // Incomplete forms are invalid on decode. Store them disabled so a
  // half-entered override cannot turn into an inherited mark on restart.
  WatermarkConfig _storedWatermark(WatermarkConfig mark) =>
      mark.validate() == null ? mark : mark.copyWith(mode: WatermarkMode.off);

  bool _safeWatermark(WatermarkConfig mark) {
    if (StudioViewModel.isSafeMetadata(mark.text) &&
        StudioViewModel.isSafeMetadata(mark.logoPath ?? '')) {
      return true;
    }
    _persistenceError();
    return false;
  }

  void setDefaultWatermark(WatermarkConfig value) {
    if (_safeWatermark(value)) {
      _updateSettings(settings.copyWith(defaultWatermark: value));
    }
  }

  PlatformLanguageConfig defaultLanguageFor(PlatformKind platform) =>
      settings.defaultCaptionLanguages[platform] ?? PlatformLanguageConfig();

  PlatformLanguageConfig effectiveLanguageFor(
    PostGroup group,
    PlatformKind platform,
  ) => group.drafts[platform]?.languageConfig ?? defaultLanguageFor(platform);

  void setDefaultCaptionLanguage(
    PlatformKind platform,
    PlatformLanguageConfig next,
  ) {
    final old = defaultLanguageFor(platform);
    // Inherited drafts follow Settings, but their existing text still belongs
    // to the old language. Explicit platform overrides remain independent.
    if (old.storageKey != next.storageKey) {
      PostGroup migrate(PostGroup group) {
        final draft = group.drafts[platform];
        if (draft == null || draft.languageConfig != null) return group;
        final switched = draft.switchLanguage(next, currentEffective: old);
        return group.copyWith(
          drafts: {
            ...group.drafts,
            platform: switched.copyWith(languageConfig: null),
          },
        );
      }

      // Merged leads can reappear when sensitivity changes. Migrate the
      // cache first because _replaceGroup also writes the visible templates.
      _templatesByLeadMedia.updateAll((_, group) => migrate(group));
      for (final group in groups) {
        final updated = migrate(group);
        if (!identical(updated, group)) _replaceGroup(updated);
      }
    }
    _updateSettings(
      settings.copyWith(
        defaultCaptionLanguages: {
          ...settings.defaultCaptionLanguages,
          platform: next,
        },
      ),
    );
  }

  void setCaptionLanguage(PlatformKind platform, PlatformLanguageConfig? next) {
    final group = activeGroup;
    final draft = group.drafts[platform] ?? PlatformDraft(platform: platform);
    final switched = draft.switchLanguage(
      next ?? defaultLanguageFor(platform),
      currentEffective: effectiveLanguageFor(group, platform),
    );
    _replaceGroup(
      group.copyWith(
        drafts: {
          ...group.drafts,
          platform: switched.copyWith(languageConfig: next),
        },
      ),
    );
    notifyListeners();
  }

  PlatformDraft _syncVariant(PlatformDraft draft) {
    final language = draft.languageConfig ?? defaultLanguageFor(draft.platform);
    return draft.copyWith(
      languageVariants: {
        ...draft.languageVariants,
        language.storageKey: CaptionVariant(
          caption: draft.caption,
          title: draft.title,
          hashtags: draft.hashtags,
        ),
      },
    );
  }

  PostGroup _dispatchGroup(PostGroup group) {
    final ids = group.mediaIds
        .where((id) => mediaById(id)?.isCulled != true)
        .toList();
    return group.copyWith(
      mediaIds: ids,
      coverMediaId: ids.contains(group.coverMediaId)
          ? group.coverMediaId
          : ids.firstOrNull,
      watermarkOverride: group.mediaIds.isEmpty || videoOf(group) != null
          ? null
          : effectiveWatermarkFor(group),
    );
  }

  PostGroup? _activeDispatchGroup() {
    final group = _dispatchGroup(activeGroup);
    if (activeGroup.mediaIds.isNotEmpty && group.mediaIds.isEmpty) {
      _emitNotice(StudioNoticeKind.allCulled);
      notifyListeners();
      return null;
    }
    return group;
  }
}

typedef _CullCache = ({
  List<MediaItem> photos,
  double blur,
  int burst,
  BurstCullAnalysis analysis,
});
