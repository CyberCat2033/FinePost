import 'dart:async';

import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/foundation.dart';

enum AppSection { studio, history, settings }

enum PreviewDeviceMode { phone, wide }

enum GroupStatusKind {
  ready,
  published,
  sending,
  failed,
  reviewDuplicate,
  noTargets,
}

enum StudioNoticeKind {
  themeDynamic,
  themeNeutral,
  coverSet,
  clusterSplit,
  clusterMerged,
  movedPhoto,
  importedPhoto,
  createdTextPost,
  aiGenerating,
  aiUpdated,
  noTargets,
  noPending,
  publishPartial,
  publishSuccess,
}

@immutable
final class StudioNotice {
  const StudioNotice({
    required this.seq,
    required this.kind,
    this.arg1,
    this.arg2,
    this.stylePreset,
  });

  final int seq;
  final StudioNoticeKind kind;
  final String? arg1;
  final String? arg2;
  final CaptionStylePreset? stylePreset;
}

@immutable
final class PublishHistoryEntry {
  const PublishHistoryEntry({
    required this.id,
    required this.title,
    required this.photoCount,
    required this.dateLabel,
    required this.targets,
    required this.tgAttachOriginals,
    required this.isWarning,
  });

  final String id;
  final String title;
  final int photoCount;
  final String dateLabel;
  final Map<PlatformKind, PublishTargetStatus> targets;
  final bool tgAttachOriginals;
  final bool isWarning;
}

/// Desktop Studio MVVM state backed strictly by `finepost_domain` models.
class StudioViewModel extends ChangeNotifier {
  StudioViewModel({AppSettings? initialSettings})
    : _settings = initialSettings ?? const AppSettings() {
    _seedDemoData();
  }

  static const Duration defaultAiDelay = Duration(milliseconds: 600);
  static const Duration defaultPublishDelay = Duration(milliseconds: 650);

  static const List<PinterestBoard> defaultBoards = <PinterestBoard>[
    PinterestBoard(
      id: 'board_autumn',
      name: 'Autumn Landscapes',
      description: 'Golden hour forest trails and warm seasonal light',
    ),
    PinterestBoard(
      id: 'board_neon',
      name: 'Night & Cyberpunk',
      description: 'Wet city reflections and neon night photography',
    ),
    PinterestBoard(
      id: 'board_minimal',
      name: 'Minimal Nature',
      description: 'Quiet alpine lakes, mist, and minimalist horizons',
    ),
    PinterestBoard(
      id: 'board_street',
      name: 'Street Stories',
      description: 'Candid urban scenes and editorial architecture',
    ),
  ];

  static const List<String> availableAiModels = <String>[
    'gemma4:e4b',
    'gemma4:e2b',
    'qwen3-vl:4b',
  ];

  AppSettings _settings;
  AppSection _section = AppSection.studio;
  PreviewDeviceMode _previewDevice = PreviewDeviceMode.phone;
  PlatformKind _previewChannel = PlatformKind.instagram;
  String _searchQuery = '';
  bool _showCropGrid = true;
  bool _simulateIgError = true;
  bool _aiLoading = false;
  bool _disposed = false;

  int _noticeSeq = 0;
  int _runSeq = 0;
  int _importSeq = 0;
  int _textPostSeq = 0;
  StudioNotice? _latestNotice;

  final List<MediaItem> _mediaOrder = <MediaItem>[];
  final Map<String, MediaItem> _mediaById = <String, MediaItem>{};
  List<PostGroup> _groups = <PostGroup>[];
  final Map<String, PostGroup> _templatesByLeadMedia = <String, PostGroup>{};
  final Map<String, PublishRun> _publishRuns = <String, PublishRun>{};
  final List<PublishHistoryEntry> _historyEntries = <PublishHistoryEntry>[];

  String _selectedGroupId = 'g1';
  String? _selectedPhotoId = 'p1';

  // --- Public getters ---

  AppSettings get settings => _settings;
  AppSection get section => _section;
  PreviewDeviceMode get previewDevice => _previewDevice;
  String get searchQuery => _searchQuery;
  bool get showCropGrid => _showCropGrid;
  bool get simulateIgError => _simulateIgError;
  bool get aiLoading => _aiLoading;
  StudioNotice? get latestNotice => _latestNotice;

  List<PinterestBoard> get boards => defaultBoards;
  List<PostGroup> get groups => List<PostGroup>.unmodifiable(_groups);
  List<PublishHistoryEntry> get historyEntries =>
      List<PublishHistoryEntry>.unmodifiable(_historyEntries);

  List<PostGroup> get filteredGroups {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return List<PostGroup>.unmodifiable(_groups);
    return List<PostGroup>.unmodifiable(
      _groups.where((group) => _matchesSearch(group, query)),
    );
  }

  PostGroup get activeGroup {
    for (final group in _groups) {
      if (group.id == _selectedGroupId) return group;
    }
    return _groups.first;
  }

  String? get selectedPhotoId => _selectedPhotoId;

  PlatformKind get activePreviewChannel {
    final group = activeGroup;
    if (group.mediaIds.isEmpty) return PlatformKind.telegram;
    return _previewChannel;
  }

  MediaItem? mediaById(String id) => _mediaById[id];

  MediaItem? coverPhotoOf(PostGroup group) {
    if (group.mediaIds.isEmpty) return null;
    if (group.coverMediaId != null &&
        group.mediaIds.contains(group.coverMediaId)) {
      return _mediaById[group.coverMediaId!];
    }
    return _mediaById[group.mediaIds.first];
  }

  /// Cover first, then remaining media in group order.
  List<MediaItem> orderedPhotosOf(PostGroup group) {
    if (group.mediaIds.isEmpty) return const <MediaItem>[];
    final cover = coverPhotoOf(group);
    final result = <MediaItem>[];
    if (cover != null) result.add(cover);
    for (final id in group.mediaIds) {
      if (cover != null && id == cover.id) continue;
      final item = _mediaById[id];
      if (item != null) result.add(item);
    }
    return result;
  }

  MediaItem? activePhotoOf(PostGroup group) {
    final photos = orderedPhotosOf(group);
    if (photos.isEmpty) return null;
    if (_selectedPhotoId != null) {
      for (final photo in photos) {
        if (photo.id == _selectedPhotoId) return photo;
      }
    }
    return photos.first;
  }

  bool groupHasDuplicates(PostGroup group) {
    return group.mediaIds.any((id) => _mediaById[id]?.isDuplicate == true);
  }

  PublishRun? publishRunFor(String groupId) => _publishRuns[groupId];

  GroupStatusKind statusOf(PostGroup group) {
    final eligible = PublishStateMachine.eligibleTargets(group);
    if (eligible.isEmpty) return GroupStatusKind.noTargets;
    final run = _publishRuns[group.id];
    if (run != null) {
      final activeStates = <PublishTargetState>[
        for (final p in eligible)
          if (run.targets[p] != null) run.targets[p]!,
      ];
      if (activeStates.any((t) => t.status.isInFlight)) {
        return GroupStatusKind.sending;
      }
      if (activeStates.any((t) => t.status.canRetry)) {
        return GroupStatusKind.failed;
      }
      if (activeStates.length == eligible.length &&
          activeStates.every(
            (t) => t.status == PublishTargetStatus.published,
          )) {
        return GroupStatusKind.published;
      }
    }
    if (groupHasDuplicates(group)) return GroupStatusKind.reviewDuplicate;
    return GroupStatusKind.ready;
  }

  GroupStatusKind get activeGroupStatus => statusOf(activeGroup);

  PinterestBoard boardById(String? id) {
    if (id != null) {
      for (final board in defaultBoards) {
        if (board.id == id) return board;
      }
    }
    return defaultBoards.first;
  }

  List<String> relatedAssetsForBoard(String? boardId) {
    return switch (boardId) {
      'board_neon' => const <String>[
        'assets/demo/neon2.png',
        'assets/demo/neon1.png',
      ],
      'board_minimal' => const <String>[
        'assets/demo/alpine2.png',
        'assets/demo/alpine1.png',
      ],
      'board_street' => const <String>[
        'assets/demo/neon1.png',
        'assets/demo/autumn2.png',
      ],
      _ => const <String>['assets/demo/autumn2.png', 'assets/demo/autumn3.png'],
    };
  }

  // --- Navigation & selection ---

  void setNavigationPage(AppSection next) {
    if (_section == next) return;
    _section = next;
    notifyListeners();
  }

  void selectGroup(String id) {
    final index = _groups.indexWhere((g) => g.id == id);
    if (index == -1) return;
    _selectedGroupId = id;
    final group = _groups[index];
    final cover = coverPhotoOf(group);
    _selectedPhotoId = cover?.id;
    notifyListeners();
  }

  void stepGroup(int delta) {
    final visible = filteredGroups;
    if (visible.isEmpty) return;
    final currentIndex = visible.indexWhere((g) => g.id == activeGroup.id);
    final nextIndex = currentIndex < 0
        ? 0
        : (currentIndex + delta) % visible.length;
    selectGroup(visible[nextIndex].id);
  }

  void selectPhoto(String groupId, String photoId) {
    final groupIndex = _groups.indexWhere((g) => g.id == groupId);
    if (groupIndex == -1) return;
    if (!_groups[groupIndex].mediaIds.contains(photoId)) return;
    _selectedGroupId = groupId;
    _selectedPhotoId = photoId;
    notifyListeners();
  }

  void stepPhoto(int delta) {
    final group = activeGroup;
    final photos = orderedPhotosOf(group);
    if (photos.isEmpty) return;
    final current = activePhotoOf(group);
    final currentIndex = current == null ? 0 : photos.indexOf(current);
    final nextIndex = (currentIndex + delta) % photos.length;
    selectPhoto(group.id, photos[nextIndex].id);
  }

  void setActivePhotoAsCover() {
    final group = activeGroup;
    final photo = activePhotoOf(group);
    if (photo == null || group.coverMediaId == photo.id) return;
    _replaceGroup(group.copyWith(coverMediaId: photo.id));
    _emitNotice(StudioNoticeKind.coverSet, arg1: photo.fileName);
    notifyListeners();
  }

  void movePhotoToGroup(String photoId, String targetGroupId) {
    final targetIdx = _groups.indexWhere((g) => g.id == targetGroupId);
    if (targetIdx == -1) return;
    final sourceIdx = _groups.indexWhere((g) => g.mediaIds.contains(photoId));
    if (sourceIdx == -1 || sourceIdx == targetIdx) return;

    final photo = _mediaById[photoId];
    if (photo == null) return;

    final source = _groups[sourceIdx];
    final target = _groups[targetIdx];

    final nextSourceIds = <String>[
      for (final id in source.mediaIds)
        if (id != photoId) id,
    ];
    final nextSourceCover = nextSourceIds.isEmpty
        ? null
        : (source.coverMediaId == photoId || source.coverMediaId == null
              ? nextSourceIds.first
              : source.coverMediaId);

    var nextSourceDrafts = source.drafts;
    if (nextSourceIds.isEmpty) {
      nextSourceDrafts = <PlatformKind, PlatformDraft>{
        for (final entry in source.drafts.entries)
          entry.key:
              PlatformRules.isPlatformEligible(entry.key, hasMedia: false)
              ? entry.value
              : entry.value.copyWith(enabled: false),
      };
    }

    final updatedSource = source.copyWith(
      mediaIds: nextSourceIds,
      coverMediaId: nextSourceCover,
      drafts: nextSourceDrafts,
      isManualLocked: true,
    );

    final nextTargetIds = <String>[...target.mediaIds, photoId];
    final updatedTarget = target.copyWith(
      mediaIds: nextTargetIds,
      coverMediaId: target.mediaIds.isEmpty ? photoId : target.coverMediaId,
      isManualLocked: true,
    );

    final nextGroups = List<PostGroup>.of(_groups);
    nextGroups[sourceIdx] = updatedSource;
    nextGroups[targetIdx] = updatedTarget;
    _groups = nextGroups;
    _rememberTemplate(updatedSource);
    _rememberTemplate(updatedTarget);

    _selectedGroupId = updatedTarget.id;
    _selectedPhotoId = photoId;
    _emitNotice(
      StudioNoticeKind.movedPhoto,
      arg1: photo.fileName,
      arg2: updatedTarget.title,
    );
    notifyListeners();
  }

  // --- Search & sensitivity clustering ---

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    final visible = filteredGroups;
    if (visible.isNotEmpty && !visible.any((g) => g.id == _selectedGroupId)) {
      _selectedGroupId = visible.first.id;
      _selectedPhotoId = coverPhotoOf(visible.first)?.id;
    }
    notifyListeners();
  }

  void setSensitivity(double value) {
    final clamped = value.clamp(0.50, 0.95);
    if ((_settings.clusteringSensitivity - clamped).abs() < 0.0005) return;
    _settings = _settings.copyWith(clusteringSensitivity: clamped);

    final previousCount = _groups.length;
    final clustered = PhotoClusterer.cluster(
      _mediaOrder,
      sensitivity: clamped,
      existingGroups: _groups,
    );

    final restored = <PostGroup>[];
    for (var i = 0; i < clustered.length; i++) {
      final cluster = clustered[i];
      if (cluster.isManualLocked) {
        restored.add(cluster.copyWith(sortOrder: i));
        continue;
      }
      final leadId = cluster.mediaIds.isNotEmpty ? cluster.mediaIds.first : '';
      final template = _templatesByLeadMedia[leadId];
      if (template != null) {
        final preservedCover =
            template.coverMediaId != null &&
                cluster.mediaIds.contains(template.coverMediaId)
            ? template.coverMediaId
            : cluster.coverMediaId;
        restored.add(
          template.copyWith(
            mediaIds: cluster.mediaIds,
            coverMediaId: preservedCover,
            capturedAt: cluster.capturedAt ?? template.capturedAt,
            sortOrder: i,
          ),
        );
      } else {
        restored.add(
          cluster.copyWith(
            title: 'Auto Group ${i + 1}',
            sortOrder: i,
            igCropMode: InstagramCropMode.crop4x5,
            drafts: _defaultPhotoDrafts(),
          ),
        );
      }
    }

    _groups = restored;

    // Keep selection anchored on the active photo or active group cleanly.
    if (!_groups.any((g) => g.id == _selectedGroupId)) {
      PostGroup? owner;
      if (_selectedPhotoId != null) {
        for (final group in _groups) {
          if (group.mediaIds.contains(_selectedPhotoId)) {
            owner = group;
            break;
          }
        }
      }
      owner ??= _groups.first;
      _selectedGroupId = owner.id;
      _selectedPhotoId =
          (_selectedPhotoId != null &&
              owner.mediaIds.contains(_selectedPhotoId))
          ? _selectedPhotoId
          : coverPhotoOf(owner)?.id;
    } else {
      final current = activeGroup;
      if (_selectedPhotoId != null &&
          !current.mediaIds.contains(_selectedPhotoId)) {
        // Active photo moved into a split cluster — follow it!
        for (final group in _groups) {
          if (group.mediaIds.contains(_selectedPhotoId)) {
            _selectedGroupId = group.id;
            break;
          }
        }
      }
    }

    if (_groups.length > previousCount) {
      _emitNotice(StudioNoticeKind.clusterSplit);
    } else if (_groups.length < previousCount) {
      _emitNotice(StudioNoticeKind.clusterMerged);
    }
    notifyListeners();
  }

  // --- Demo import & text post ---

  void simulateImportPhoto() {
    final group = activeGroup;
    final seq = ++_importSeq;
    final id = 'p_imp_$seq';
    final fileNumber = 4600 + seq * 7;
    final seed = group.paletteSeed ?? 'autumn';
    final asset = switch (seed) {
      'neon' => 'assets/demo/neon1.png',
      'alpine' => 'assets/demo/alpine1.png',
      _ => 'assets/demo/autumn1.png',
    };

    final anchor = group.mediaIds.isNotEmpty
        ? _mediaById[group.mediaIds.first]
        : null;
    final item = MediaItem(
      id: id,
      sourcePath: '/demo/DSCF$fileNumber.JPG',
      fileName: 'DSCF$fileNumber.JPG',
      fileSizeBytes: (15.4 * 1024 * 1024).round(),
      width: 800,
      height: 600,
      capturedAt: (anchor?.capturedAt ?? DateTime(2026, 10, 20, 12, 0)).add(
        Duration(minutes: seq),
      ),
      exif: const ExifSummary(
        cameraModel: 'Fujifilm X-T5',
        lensModel: '35mm f/1.4',
        focalLengthMm: 35,
        aperture: 1.4,
        iso: 160,
        hasGps: true,
      ),
      embedding: anchor?.embedding ?? const <double>[1.0, 0.0, 0.0, 0.0],
      artAssetPath: asset,
    );

    _mediaOrder.add(item);
    _mediaById[id] = item;

    final updated = group.copyWith(
      mediaIds: <String>[...group.mediaIds, id],
      coverMediaId: group.mediaIds.isEmpty ? id : group.coverMediaId,
    );
    _replaceGroup(updated);
    _selectedPhotoId = id;
    _section = AppSection.studio;
    _emitNotice(StudioNoticeKind.importedPhoto);
    notifyListeners();
  }

  void createTextPost() {
    final seq = ++_textPostSeq;
    final id = 'gt_$seq';
    final textGroup = PostGroup(
      id: id,
      title: 'Quick Text Announcement',
      isManualLocked: true,
      sortOrder: 0,
      stylePreset: CaptionStylePreset.minimal,
      contextHint: 'Short update for Telegram subscribers',
      tgAttachOriginals: false,
      stripGps: true,
      includeExifInAi: false,
      paletteSeed: 'alpine',
      drafts: <PlatformKind, PlatformDraft>{
        PlatformKind.telegram: PlatformDraft(
          platform: PlatformKind.telegram,
          enabled: true,
          caption:
              'New print series drops this Friday — full high-res wallpapers will be attached in comments as usual.',
        ),
        PlatformKind.instagram: PlatformDraft(
          platform: PlatformKind.instagram,
          enabled: PlatformRules.isPlatformEligible(
            PlatformKind.instagram,
            hasMedia: false,
          ),
        ),
        PlatformKind.pinterest: PlatformDraft(
          platform: PlatformKind.pinterest,
          enabled: PlatformRules.isPlatformEligible(
            PlatformKind.pinterest,
            hasMedia: false,
          ),
          boardId: defaultBoards.first.id,
        ),
      },
    );

    final reindexed = <PostGroup>[
      textGroup,
      for (var i = 0; i < _groups.length; i++)
        _groups[i].copyWith(sortOrder: i + 1),
    ];
    _groups = reindexed;
    _selectedGroupId = id;
    _selectedPhotoId = null;
    _searchQuery = '';
    _section = AppSection.studio;
    _emitNotice(StudioNoticeKind.createdTextPost);
    notifyListeners();
  }

  // --- Composer & preview actions ---

  void togglePlatform(PlatformKind platform) {
    final group = activeGroup;
    final eligible = PlatformRules.isPlatformEligible(
      platform,
      hasMedia: group.mediaIds.isNotEmpty,
    );
    if (!eligible) return;

    final existing =
        group.drafts[platform] ?? PlatformDraft(platform: platform);
    final updatedDrafts = <PlatformKind, PlatformDraft>{
      ...group.drafts,
      platform: existing.copyWith(enabled: !existing.enabled),
    };
    _replaceGroup(group.copyWith(drafts: updatedDrafts));
    notifyListeners();
  }

  void setCropMode(InstagramCropMode mode) {
    final group = activeGroup;
    _replaceGroup(group.copyWith(igCropMode: mode));
    if (group.mediaIds.isNotEmpty) {
      _previewChannel = PlatformKind.instagram;
    }
    notifyListeners();
  }

  void toggleCropGrid() {
    _showCropGrid = !_showCropGrid;
    if (activeGroup.mediaIds.isNotEmpty) {
      _previewChannel = PlatformKind.instagram;
    }
    notifyListeners();
  }

  void setPreviewChannel(PlatformKind channel) {
    if (!PlatformRules.isPlatformEligible(
      channel,
      hasMedia: activeGroup.mediaIds.isNotEmpty,
    )) {
      return;
    }
    if (_previewChannel == channel) return;
    _previewChannel = channel;
    notifyListeners();
  }

  void cyclePreviewChannel() {
    final group = activeGroup;
    final channels = <PlatformKind>[
      for (final p in PlatformKind.values)
        if (PlatformRules.isPlatformEligible(
          p,
          hasMedia: group.mediaIds.isNotEmpty,
        ))
          p,
    ];
    if (channels.length <= 1) return;
    final index = channels.indexOf(activePreviewChannel);
    _previewChannel = channels[(index + 1) % channels.length];
    notifyListeners();
  }

  void setPreviewDevice(PreviewDeviceMode mode) {
    if (_previewDevice == mode) return;
    _previewDevice = mode;
    notifyListeners();
  }

  void setTgOriginals(bool value) {
    _replaceGroup(activeGroup.copyWith(tgAttachOriginals: value));
    notifyListeners();
  }

  void setStripGps(bool value) {
    _replaceGroup(activeGroup.copyWith(stripGps: value));
    notifyListeners();
  }

  void setIncludeExifInAi(bool value) {
    _replaceGroup(activeGroup.copyWith(includeExifInAi: value));
    notifyListeners();
  }

  void setPinterestAllPhotos(bool value) {
    final group = activeGroup;
    final draft =
        group.drafts[PlatformKind.pinterest] ??
        PlatformDraft(
          platform: PlatformKind.pinterest,
          boardId: defaultBoards.first.id,
        );
    _replaceGroup(
      group.copyWith(
        drafts: <PlatformKind, PlatformDraft>{
          ...group.drafts,
          PlatformKind.pinterest: draft.copyWith(pinterestAllPhotos: value),
        },
      ),
    );
    notifyListeners();
  }

  void setStylePreset(CaptionStylePreset preset) {
    _replaceGroup(activeGroup.copyWith(stylePreset: preset));
    notifyListeners();
  }

  void setContextHint(String value) {
    if (activeGroup.contextHint == value) return;
    _replaceGroup(activeGroup.copyWith(contextHint: value));
    notifyListeners();
  }

  void updateDraftCaption(PlatformKind platform, String value) {
    final group = activeGroup;
    final existing =
        group.drafts[platform] ?? PlatformDraft(platform: platform);
    if (existing.caption == value) return;
    _replaceGroup(
      group.copyWith(
        drafts: <PlatformKind, PlatformDraft>{
          ...group.drafts,
          platform: existing.copyWith(caption: value),
        },
      ),
    );
    notifyListeners();
  }

  void updateDraftTitle(PlatformKind platform, String value) {
    final group = activeGroup;
    final existing =
        group.drafts[platform] ?? PlatformDraft(platform: platform);
    if (existing.title == value) return;
    _replaceGroup(
      group.copyWith(
        drafts: <PlatformKind, PlatformDraft>{
          ...group.drafts,
          platform: existing.copyWith(title: value),
        },
      ),
    );
    notifyListeners();
  }

  void updateDraftHashtags(PlatformKind platform, String rawTags) {
    final parsed = parseHashtags(rawTags);
    final group = activeGroup;
    final existing =
        group.drafts[platform] ?? PlatformDraft(platform: platform);
    if (listEquals(existing.hashtags, parsed)) return;
    _replaceGroup(
      group.copyWith(
        drafts: <PlatformKind, PlatformDraft>{
          ...group.drafts,
          platform: existing.copyWith(hashtags: parsed),
        },
      ),
    );
    notifyListeners();
  }

  void updateDraftBoard(String boardId) {
    final group = activeGroup;
    final existing =
        group.drafts[PlatformKind.pinterest] ??
        PlatformDraft(platform: PlatformKind.pinterest);
    if (existing.boardId == boardId) return;
    _replaceGroup(
      group.copyWith(
        drafts: <PlatformKind, PlatformDraft>{
          ...group.drafts,
          PlatformKind.pinterest: existing.copyWith(boardId: boardId),
        },
      ),
    );
    notifyListeners();
  }

  void setSimulateIgError(bool value) {
    if (_simulateIgError == value) return;
    _simulateIgError = value;
    notifyListeners();
  }

  // --- Demo Local AI Caption Generation ---

  Future<void> generateAiCaptions({Duration? delay}) async {
    if (_aiLoading) return;
    final targetGroup = activeGroup;
    _aiLoading = true;
    _emitNotice(
      StudioNoticeKind.aiGenerating,
      arg1: _settings.aiModel,
      stylePreset: targetGroup.stylePreset,
    );
    notifyListeners();

    final effectiveDelay = delay ?? defaultAiDelay;
    if (effectiveDelay > Duration.zero) {
      await Future<void>.delayed(effectiveDelay);
    }
    if (_disposed) return;

    final current = _groups.firstWhere(
      (g) => g.id == targetGroup.id,
      orElse: () => targetGroup,
    );
    final leadPhoto = coverPhotoOf(current);
    final exifNote =
        current.includeExifInAi && leadPhoto?.exif.cameraModel != null
        ? ' (${leadPhoto!.exif.cameraModel})'
        : '';
    final cleanHint = current.contextHint.trim().replaceAll(RegExp(r'\.$'), '');
    final hintPart = cleanHint.isNotEmpty ? ' — $cleanHint' : '';
    final styleLabel = _presetEnglishName(current.stylePreset);
    final origPart = current.tgAttachOriginals && current.mediaIds.isNotEmpty
        ? ' Originals attached below in comments.'
        : '';
    final seedTag = current.paletteSeed ?? 'studio';

    final tgDraft =
        current.drafts[PlatformKind.telegram] ??
        PlatformDraft(platform: PlatformKind.telegram, enabled: true);
    final igDraft =
        current.drafts[PlatformKind.instagram] ??
        PlatformDraft(platform: PlatformKind.instagram);
    final pinDraft =
        current.drafts[PlatformKind.pinterest] ??
        PlatformDraft(
          platform: PlatformKind.pinterest,
          boardId: defaultBoards.first.id,
        );

    final updated = current.copyWith(
      drafts: <PlatformKind, PlatformDraft>{
        PlatformKind.telegram: tgDraft.copyWith(
          caption: '[$styleLabel] ${current.title}$hintPart.$exifNote$origPart',
        ),
        PlatformKind.instagram: igDraft.copyWith(
          caption:
              '${current.title}: quiet textures and natural color$hintPart. Swipe through the full set.',
          hashtags: <String>[
            '#finepost',
            '#${seedTag}tones',
            '#editorialphoto',
            '#35mmframe',
            '#colorgrade',
          ],
        ),
        PlatformKind.pinterest: pinDraft.copyWith(
          title: '${current.title} — Editorial Photo Series',
          caption:
              'Curated ${styleLabel.toLowerCase()} photography set: ${current.title.toLowerCase()}$hintPart.',
        ),
      },
    );

    _aiLoading = false;
    _replaceGroup(updated);
    _emitNotice(StudioNoticeKind.aiUpdated);
    notifyListeners();
  }

  // --- Publishing with PublishStateMachine & Partial Retry ---

  Future<void> publishActiveGroup({
    bool retryFailedOnly = false,
    Duration? delay,
  }) async {
    final group = activeGroup;
    final eligible = PublishStateMachine.eligibleTargets(group);
    if (eligible.isEmpty) {
      _emitNotice(StudioNoticeKind.noTargets);
      notifyListeners();
      return;
    }

    final existingRun = _publishRuns[group.id];
    if (existingRun != null &&
        existingRun.overallStatus == PublishRunStatus.inProgress) {
      return;
    }

    final now = DateTime.now();
    PublishRun run;
    if (retryFailedOnly && existingRun != null) {
      run = PublishStateMachine.planRetryFailed(existingRun, group, now: now);
      if (identical(run, existingRun)) {
        _emitNotice(StudioNoticeKind.noPending);
        notifyListeners();
        return;
      }
    } else if (existingRun != null) {
      final mergedTargets = <PlatformKind, PublishTargetState>{
        ...existingRun.targets,
      };
      var queuedAny = false;
      for (final platform in eligible) {
        final prev = existingRun.targets[platform];
        if (prev != null && prev.status == PublishTargetStatus.published) {
          continue;
        }
        queuedAny = true;
        mergedTargets[platform] = PublishTargetState(
          platform: platform,
          status: PublishTargetStatus.queued,
          attemptCount: prev == null ? 1 : prev.attemptCount + 1,
          commentStatus:
              platform == PlatformKind.telegram &&
                  group.tgAttachOriginals &&
                  group.mediaIds.isNotEmpty
              ? CommentDeliveryStatus.pending
              : CommentDeliveryStatus.notApplicable,
          updatedAt: now,
        );
      }
      if (!queuedAny) {
        _emitNotice(StudioNoticeKind.noPending);
        notifyListeners();
        return;
      }
      run = existingRun.copyWith(targets: mergedTargets, completedAt: null);
    } else {
      run = PublishStateMachine.planInitialRun(
        group,
        runId: 'run_${++_runSeq}',
        now: now,
      );
    }

    // Move queued targets into active upload/staging state.
    final activePlatforms = <PlatformKind>[];
    for (final entry in run.targets.entries) {
      if (entry.value.status != PublishTargetStatus.queued) continue;
      activePlatforms.add(entry.key);
      final nextStatus = entry.key == PlatformKind.instagram
          ? PublishTargetStatus.staging
          : PublishTargetStatus.publishing;
      run = PublishStateMachine.applyTargetTransition(
        run,
        entry.value.copyWith(
          status: nextStatus,
          detail: entry.key == PlatformKind.instagram
              ? 'staging_r2'
              : 'uploading',
        ),
        now: now,
      );
    }
    if (activePlatforms.isEmpty) {
      _emitNotice(StudioNoticeKind.noPending);
      notifyListeners();
      return;
    }

    _publishRuns[group.id] = run;
    notifyListeners();

    final effectiveDelay = delay ?? defaultPublishDelay;
    if (effectiveDelay > Duration.zero) {
      await Future<void>.delayed(effectiveDelay);
    }
    if (_disposed) return;

    final finishTime = DateTime.now();
    for (final platform in activePlatforms) {
      final currentTarget = run.targets[platform];
      if (currentTarget == null) continue;
      if (platform == PlatformKind.instagram &&
          _simulateIgError &&
          !retryFailedOnly) {
        run = PublishStateMachine.applyTargetTransition(
          run,
          currentTarget.copyWith(
            status: PublishTargetStatus.failed,
            errorCode: 'ig_container_timeout',
            errorMessageSafe: 'IG container timeout (R2 temp file deleted)',
            detail: 'ig_timeout',
          ),
          now: finishTime,
        );
      } else if (platform == PlatformKind.telegram) {
        run = PublishStateMachine.applyTargetTransition(
          run,
          currentTarget.copyWith(
            status: PublishTargetStatus.published,
            remotePostId: 'tg_${group.id}_${run.id}',
            commentStatus: group.tgAttachOriginals && group.mediaIds.isNotEmpty
                ? CommentDeliveryStatus.delivered
                : CommentDeliveryStatus.notApplicable,
            detail: 'tg_posted',
          ),
          now: finishTime,
        );
      } else if (platform == PlatformKind.instagram) {
        run = PublishStateMachine.applyTargetTransition(
          run,
          currentTarget.copyWith(
            status: PublishTargetStatus.published,
            remotePostId:
                'ig_${group.id}_${run.id}_a${currentTarget.attemptCount}',
            detail: 'ig_published',
          ),
          now: finishTime,
        );
      } else {
        run = PublishStateMachine.applyTargetTransition(
          run,
          currentTarget.copyWith(
            status: PublishTargetStatus.published,
            remotePostId: 'pin_${group.id}_${run.id}',
            detail: 'pin_published',
          ),
          now: finishTime,
        );
      }
    }

    _publishRuns[group.id] = run;
    _recordHistoryEntry(group, run);

    final anyFailed = run.targets.values.any((t) => t.status.canRetry);
    _emitNotice(
      anyFailed
          ? StudioNoticeKind.publishPartial
          : StudioNoticeKind.publishSuccess,
    );
    notifyListeners();
  }

  // --- Appearance & Settings ---

  void setCanvasMode(CanvasModePreference mode) {
    if (_settings.canvasMode == mode) return;
    _settings = _settings.copyWith(canvasMode: mode);
    _emitNotice(
      mode == CanvasModePreference.dynamicMaterialYou
          ? StudioNoticeKind.themeDynamic
          : StudioNoticeKind.themeNeutral,
    );
    notifyListeners();
  }

  void toggleCanvasMode() {
    setCanvasMode(
      _settings.canvasMode == CanvasModePreference.neutral
          ? CanvasModePreference.dynamicMaterialYou
          : CanvasModePreference.neutral,
    );
  }

  void setBrightness(AppBrightnessPreference brightness) {
    if (_settings.brightness == brightness) return;
    _settings = _settings.copyWith(brightness: brightness);
    notifyListeners();
  }

  void setAiBaseUrl(String url) {
    if (_settings.aiBaseUrl == url) return;
    _settings = _settings.copyWith(aiBaseUrl: url);
    notifyListeners();
  }

  void setAiModel(String model) {
    if (_settings.aiModel == model) return;
    _settings = _settings.copyWith(aiModel: model);
    notifyListeners();
  }

  void setStagingProvider(StagingProviderKind provider) {
    if (_settings.stagingProvider == provider) return;
    _settings = _settings.copyWith(stagingProvider: provider);
    notifyListeners();
  }

  // --- Helpers ---

  static List<String> parseHashtags(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const <String>[];
    return trimmed.split(RegExp(r'\s+'));
  }

  void _emitNotice(
    StudioNoticeKind kind, {
    String? arg1,
    String? arg2,
    CaptionStylePreset? stylePreset,
  }) {
    _latestNotice = StudioNotice(
      seq: ++_noticeSeq,
      kind: kind,
      arg1: arg1,
      arg2: arg2,
      stylePreset: stylePreset,
    );
  }

  void _replaceGroup(PostGroup updated) {
    final index = _groups.indexWhere((g) => g.id == updated.id);
    if (index == -1) return;
    final next = List<PostGroup>.of(_groups);
    next[index] = updated;
    _groups = next;
    _rememberTemplate(updated);
  }

  void _rememberTemplate(PostGroup group) {
    if (group.mediaIds.isNotEmpty) {
      _templatesByLeadMedia[group.mediaIds.first] = group;
    }
  }

  void _recordHistoryEntry(PostGroup group, PublishRun run) {
    final entry = PublishHistoryEntry(
      id: run.id,
      title: group.title,
      photoCount: group.mediaIds.length,
      dateLabel: 'Just now',
      targets: <PlatformKind, PublishTargetStatus>{
        for (final t in run.targets.entries) t.key: t.value.status,
      },
      tgAttachOriginals: group.tgAttachOriginals && group.mediaIds.isNotEmpty,
      isWarning: run.targets.values.any((t) => t.status.canRetry),
    );
    final existingIdx = _historyEntries.indexWhere((e) => e.id == run.id);
    if (existingIdx != -1) {
      _historyEntries.removeAt(existingIdx);
    }
    _historyEntries.insert(0, entry);
  }

  bool _matchesSearch(PostGroup group, String query) {
    if (group.title.toLowerCase().contains(query)) return true;
    if (group.contextHint.toLowerCase().contains(query)) return true;
    for (final draft in group.drafts.values) {
      if (draft.caption.toLowerCase().contains(query)) return true;
      if (draft.title.toLowerCase().contains(query)) return true;
      if (draft.hashtags.any((tag) => tag.toLowerCase().contains(query))) {
        return true;
      }
    }
    for (final mediaId in group.mediaIds) {
      final media = _mediaById[mediaId];
      if (media == null) continue;
      if (media.fileName.toLowerCase().contains(query)) return true;
      final camera = media.exif.cameraModel?.toLowerCase() ?? '';
      final lens = media.exif.lensModel?.toLowerCase() ?? '';
      if (camera.contains(query) || lens.contains(query)) return true;
    }
    return false;
  }

  static Map<PlatformKind, PlatformDraft> _defaultPhotoDrafts() =>
      <PlatformKind, PlatformDraft>{
        PlatformKind.telegram: PlatformDraft(
          platform: PlatformKind.telegram,
          enabled: true,
        ),
        PlatformKind.instagram: PlatformDraft(
          platform: PlatformKind.instagram,
          enabled: true,
        ),
        PlatformKind.pinterest: PlatformDraft(
          platform: PlatformKind.pinterest,
          enabled: true,
          boardId: defaultBoards.first.id,
        ),
      };

  static String _presetEnglishName(CaptionStylePreset preset) =>
      switch (preset) {
        CaptionStylePreset.editorial => 'Editorial',
        CaptionStylePreset.minimal => 'Minimal',
        CaptionStylePreset.storytelling => 'Storytelling',
        CaptionStylePreset.photojournalism => 'Photojournalism',
        CaptionStylePreset.custom => 'Custom',
      };

  void _seedDemoData() {
    // Normalized 4D embeddings calibrated so PhotoClusterer splits p3 at >=0.85
    // and merges it back below 0.85 while keeping each pair intact up to 0.95.
    final demoMedia = <MediaItem>[
      MediaItem(
        id: 'p1',
        sourcePath: '/demo/DSCF4102.JPG',
        fileName: 'DSCF4102.JPG',
        fileSizeBytes: (14.8 * 1024 * 1024).round(),
        width: 800,
        height: 600,
        capturedAt: DateTime(2026, 10, 14, 17, 42),
        exif: const ExifSummary(
          cameraModel: 'Fujifilm X-T5',
          lensModel: '35mm f/1.4',
          focalLengthMm: 35,
          aperture: 1.4,
          iso: 160,
          hasGps: true,
        ),
        embedding: const <double>[1.0, 0.0, 0.0, 0.0],
        artAssetPath: 'assets/demo/autumn1.png',
      ),
      MediaItem(
        id: 'p2',
        sourcePath: '/demo/DSCF4108.JPG',
        fileName: 'DSCF4108.JPG',
        fileSizeBytes: (15.2 * 1024 * 1024).round(),
        width: 800,
        height: 600,
        capturedAt: DateTime(2026, 10, 14, 17, 48),
        exif: const ExifSummary(
          cameraModel: 'Fujifilm X-T5',
          lensModel: '35mm f/1.4',
          focalLengthMm: 35,
          aperture: 1.4,
          iso: 200,
          hasGps: true,
        ),
        embedding: const <double>[0.998, 0.06321392, 0.0, 0.0],
        artAssetPath: 'assets/demo/autumn2.png',
      ),
      MediaItem(
        id: 'p3',
        sourcePath: '/demo/DSCF4114.JPG',
        fileName: 'DSCF4114.JPG',
        fileSizeBytes: (13.9 * 1024 * 1024).round(),
        width: 800,
        height: 600,
        capturedAt: DateTime(2026, 10, 14, 17, 58),
        exif: const ExifSummary(
          cameraModel: 'Fujifilm X-T5',
          lensModel: '56mm f/1.2',
          focalLengthMm: 56,
          aperture: 1.2,
          iso: 125,
          hasGps: true,
        ),
        embedding: const <double>[0.962, -0.06, 0.26637567, 0.0],
        isDuplicate: true,
        duplicateNote: 'Matches published frame from Oct 10',
        artAssetPath: 'assets/demo/autumn3.png',
      ),
      MediaItem(
        id: 'p4',
        sourcePath: '/demo/DSCF4311.JPG',
        fileName: 'DSCF4311.JPG',
        fileSizeBytes: (18.4 * 1024 * 1024).round(),
        width: 800,
        height: 600,
        capturedAt: DateTime(2026, 10, 16, 22, 18),
        exif: const ExifSummary(
          cameraModel: 'Fujifilm X-T5',
          lensModel: '23mm f/1.4',
          focalLengthMm: 23,
          aperture: 1.4,
          iso: 1600,
          hasGps: true,
        ),
        embedding: const <double>[0.0, 0.0, 0.0, 1.0],
        artAssetPath: 'assets/demo/neon1.png',
      ),
      MediaItem(
        id: 'p5',
        sourcePath: '/demo/DSCF4319.JPG',
        fileName: 'DSCF4319.JPG',
        fileSizeBytes: (16.1 * 1024 * 1024).round(),
        width: 800,
        height: 600,
        capturedAt: DateTime(2026, 10, 16, 22, 22),
        exif: const ExifSummary(
          cameraModel: 'Fujifilm X-T5',
          lensModel: '23mm f/1.4',
          focalLengthMm: 23,
          aperture: 1.4,
          iso: 1250,
          hasGps: true,
        ),
        embedding: const <double>[0.0, 0.0, 0.05, 0.99874922],
        artAssetPath: 'assets/demo/neon2.png',
      ),
      MediaItem(
        id: 'p6',
        sourcePath: '/demo/DSCF4501.JPG',
        fileName: 'DSCF4501.JPG',
        fileSizeBytes: (19.3 * 1024 * 1024).round(),
        width: 800,
        height: 600,
        capturedAt: DateTime(2026, 10, 19, 6, 35),
        exif: const ExifSummary(
          cameraModel: 'Fujifilm X-T5',
          lensModel: '16-55mm',
          focalLengthMm: 24,
          aperture: 2.8,
          iso: 100,
          hasGps: true,
        ),
        embedding: const <double>[0.0, 0.0, 1.0, 0.0],
        artAssetPath: 'assets/demo/alpine1.png',
      ),
      MediaItem(
        id: 'p7',
        sourcePath: '/demo/DSCF4504.JPG',
        fileName: 'DSCF4504.JPG',
        fileSizeBytes: (17.6 * 1024 * 1024).round(),
        width: 800,
        height: 600,
        capturedAt: DateTime(2026, 10, 19, 6, 38),
        exif: const ExifSummary(
          cameraModel: 'Fujifilm X-T5',
          lensModel: '16-55mm',
          focalLengthMm: 35,
          aperture: 2.8,
          iso: 100,
          hasGps: true,
        ),
        embedding: const <double>[0.0, 0.05, 0.99874922, 0.0],
        artAssetPath: 'assets/demo/alpine2.png',
      ),
    ];

    for (final item in demoMedia) {
      _mediaOrder.add(item);
      _mediaById[item.id] = item;
    }

    final g1 = PostGroup(
      id: 'g1',
      title: 'Golden Autumn Ridge',
      mediaIds: const <String>['p1', 'p2', 'p3'],
      coverMediaId: 'p1',
      sortOrder: 0,
      capturedAt: DateTime(2026, 10, 14, 17, 42),
      stylePreset: CaptionStylePreset.editorial,
      contextHint: 'Late afternoon hike, warm golden light through pines',
      tgAttachOriginals: true,
      igCropMode: InstagramCropMode.crop4x5,
      stripGps: true,
      includeExifInAi: true,
      paletteSeed: 'autumn',
      drafts: <PlatformKind, PlatformDraft>{
        PlatformKind.telegram: PlatformDraft(
          platform: PlatformKind.telegram,
          enabled: true,
          caption:
              'Last golden light over the pine ridge before dusk settled in. Shot on Fujifilm X-T5, 35mm f/1.4.',
        ),
        PlatformKind.instagram: PlatformDraft(
          platform: PlatformKind.instagram,
          enabled: true,
          caption:
              'Chasing the last twenty minutes of autumn light along the upper ridge. Warm air, quiet trail, zero rush.',
          hashtags: const <String>[
            '#autumnlight',
            '#goldenhour',
            '#fujifilmxt5',
            '#landscapephotography',
            '#foresttrail',
          ],
        ),
        PlatformKind.pinterest: PlatformDraft(
          platform: PlatformKind.pinterest,
          enabled: true,
          title: 'Golden Hour Autumn Pine Ridge Landscape',
          caption:
              'Warm late-afternoon sunlight illuminating an autumn forest trail. Captured in natural tones on 35mm prime lens.',
          boardId: 'board_autumn',
        ),
      },
    );

    final gSplitTemplate = PostGroup(
      id: 'g_split',
      title: 'Autumn Close-up (Auto-split)',
      mediaIds: const <String>['p3'],
      coverMediaId: 'p3',
      sortOrder: 1,
      capturedAt: DateTime(2026, 10, 14, 17, 58),
      stylePreset: CaptionStylePreset.editorial,
      contextHint: '',
      tgAttachOriginals: true,
      igCropMode: InstagramCropMode.crop4x5,
      stripGps: true,
      includeExifInAi: true,
      paletteSeed: 'autumn',
      drafts: <PlatformKind, PlatformDraft>{
        PlatformKind.telegram: PlatformDraft(
          platform: PlatformKind.telegram,
          enabled: true,
          caption: 'Warm golden bokeh through the branches.',
        ),
        PlatformKind.instagram: PlatformDraft(
          platform: PlatformKind.instagram,
          enabled: true,
          caption: 'Small details caught in the last warm rays.',
          hashtags: const <String>['#autumnvibes', '#56mm', '#goldenbokeh'],
        ),
        PlatformKind.pinterest: PlatformDraft(
          platform: PlatformKind.pinterest,
          enabled: true,
          title: 'Warm Autumn Forest Close-up',
          caption: 'Rich amber autumn details captured at f/1.2.',
          boardId: 'board_autumn',
        ),
      },
    );

    final g2 = PostGroup(
      id: 'g2',
      title: 'Rainy Neon District',
      mediaIds: const <String>['p4', 'p5'],
      coverMediaId: 'p4',
      sortOrder: 1,
      capturedAt: DateTime(2026, 10, 16, 22, 18),
      stylePreset: CaptionStylePreset.minimal,
      contextHint: 'After-rain reflections in downtown alley',
      tgAttachOriginals: true,
      igCropMode: InstagramCropMode.crop4x5,
      stripGps: true,
      includeExifInAi: false,
      paletteSeed: 'neon',
      drafts: <PlatformKind, PlatformDraft>{
        PlatformKind.telegram: PlatformDraft(
          platform: PlatformKind.telegram,
          enabled: true,
          caption: 'Wet asphalt turns every storefront into a second skyline.',
        ),
        PlatformKind.instagram: PlatformDraft(
          platform: PlatformKind.instagram,
          enabled: true,
          caption: 'After the rain stops, the street doubles in color.',
          hashtags: const <String>[
            '#nightphotography',
            '#neonstreet',
            '#cyberpunkvibes',
            '#streetphoto',
            '#rainycity',
          ],
        ),
        PlatformKind.pinterest: PlatformDraft(
          platform: PlatformKind.pinterest,
          enabled: true,
          title: 'Cyberpunk Rainy Night Street Reflections',
          caption:
              'Cyan and magenta neon lights reflecting across wet pavement during a late-night walk in the city.',
          boardId: 'board_neon',
        ),
      },
    );

    final g3 = PostGroup(
      id: 'g3',
      title: 'Alpine Morning Mist',
      mediaIds: const <String>['p6', 'p7'],
      coverMediaId: 'p6',
      sortOrder: 2,
      capturedAt: DateTime(2026, 10, 19, 6, 35),
      stylePreset: CaptionStylePreset.storytelling,
      contextHint: 'First blue-hour fog lifting off the mountain lake',
      tgAttachOriginals: false,
      igCropMode: InstagramCropMode.crop4x5,
      stripGps: true,
      includeExifInAi: true,
      paletteSeed: 'alpine',
      drafts: <PlatformKind, PlatformDraft>{
        PlatformKind.telegram: PlatformDraft(
          platform: PlatformKind.telegram,
          enabled: true,
          caption:
              'Six thirty by the lake — cold air and slow mist drifting off the ridges.',
        ),
        PlatformKind.instagram: PlatformDraft(
          platform: PlatformKind.instagram,
          enabled: true,
          caption:
              'Before the wind wakes up, the lake holds the whole ridge still.',
          hashtags: const <String>[
            '#alpinemorning',
            '#mountainmist',
            '#bluehour',
            '#natureminimal',
            '#quietplaces',
          ],
        ),
        PlatformKind.pinterest: PlatformDraft(
          platform: PlatformKind.pinterest,
          enabled: true,
          title: 'Minimalist Alpine Mountain Lake in Morning Mist',
          caption:
              'Calm early morning mountain silhouettes shrouded in cool teal mist above a still alpine lake.',
          boardId: 'board_minimal',
        ),
      },
    );

    _groups = <PostGroup>[g1, g2, g3];
    _templatesByLeadMedia['p1'] = g1;
    _templatesByLeadMedia['p3'] = gSplitTemplate;
    _templatesByLeadMedia['p4'] = g2;
    _templatesByLeadMedia['p6'] = g3;

    _historyEntries.addAll(const <PublishHistoryEntry>[
      PublishHistoryEntry(
        id: 'hist_1',
        title: 'Misty Pine Trail',
        photoCount: 4,
        dateLabel: 'Oct 10',
        targets: <PlatformKind, PublishTargetStatus>{
          PlatformKind.telegram: PublishTargetStatus.published,
          PlatformKind.instagram: PublishTargetStatus.published,
          PlatformKind.pinterest: PublishTargetStatus.published,
        },
        tgAttachOriginals: true,
        isWarning: false,
      ),
      PublishHistoryEntry(
        id: 'hist_2',
        title: 'Subway Architecture',
        photoCount: 3,
        dateLabel: 'Oct 08',
        targets: <PlatformKind, PublishTargetStatus>{
          PlatformKind.telegram: PublishTargetStatus.published,
          PlatformKind.instagram: PublishTargetStatus.published,
          PlatformKind.pinterest: PublishTargetStatus.published,
        },
        tgAttachOriginals: true,
        isWarning: false,
      ),
      PublishHistoryEntry(
        id: 'hist_3',
        title: 'Studio Portrait Test',
        photoCount: 1,
        dateLabel: 'Oct 05',
        targets: <PlatformKind, PublishTargetStatus>{
          PlatformKind.telegram: PublishTargetStatus.published,
          PlatformKind.instagram: PublishTargetStatus.failed,
        },
        tgAttachOriginals: false,
        isWarning: true,
      ),
    ]);
  }

  @override
  void notifyListeners() {
    if (!_disposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
