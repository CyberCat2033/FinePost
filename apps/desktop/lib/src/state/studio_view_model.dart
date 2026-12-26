import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'history_controller.dart';

part 'studio_history.dart';

enum AppSection { studio, history, settings }

enum ConnectionServiceKind { ai, telegram, instagram, staging, pinterest }

enum PreviewDeviceMode { phone, wide }

enum AiGenerationStage { idle, preparingImages, generating }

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
  aiPlatformUpdated,
  aiHashtagsUpdated,
  aiCancelled,
  aiFailed,
  noTargets,
  noPending,
  publishPartial,
  publishSuccess,
  publishFailed,
  publishCancelled,
  boardsSynced,
  boardsSyncFailed,
  importedBatch,
  importedBatchWithSkipped,
  importUnsupportedOnly,
  importNoneFound,
  importCancelled,
  importFailed,
  mediaCoreUnavailable,
  groupSplit,
  groupMerged,
  groupsUnlocked,
  siglipReady,
  siglipDownloadCancelled,
  siglipReembedded,
  secretSaved,
  secretCleared,
  connectionOk,
  connectionFailed,
  historyDuplicated,
  historyMissingMedia,
  historyUnavailable,
  historyRetryUnsafe,
  persistenceError,
}

@immutable
final class StudioNotice {
  const StudioNotice({
    required this.seq,
    required this.kind,
    this.arg1,
    this.arg2,
    this.stylePreset,
    this.platform,
  });

  final int seq;
  final StudioNoticeKind kind;
  final String? arg1;
  final String? arg2;
  final CaptionStylePreset? stylePreset;
  final PlatformKind? platform;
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
    this.errorSummary,
  });

  final String id;
  final String title;
  final int photoCount;
  final String dateLabel;
  final Map<PlatformKind, PublishTargetStatus> targets;
  final bool tgAttachOriginals;
  final bool isWarning;
  final String? errorSummary;
}

/// Desktop Studio MVVM state backed strictly by `finepost_domain` models.
class StudioViewModel extends ChangeNotifier {
  StudioViewModel({
    AppSettings? initialSettings,
    MediaCoreClient? mediaCore,
    VlmClient? vlmClient,
    PublishEngine? publishEngine,
    Map<PlatformKind, PlatformAnalyticsProvider>? analyticsProviders,
    PinterestBoardCatalog? pinterestBoardCatalog,
    Future<List<int>?> Function(String assetPath)? demoAssetLoader,
    String? thumbnailCacheDir,
    String? historyPreviewDir,
    List<PublishedHashRecord>? publishedHashes,
    WorkspaceRepository? repository,
    SecretVault? secretVault,
    Future<SecretVault> Function()? secretVaultFactory,
    ServiceConnectionTester? connectionTester,
    bool loadDemoData = true,
  }) : _settings = initialSettings ?? const AppSettings(),
       _mediaCore = mediaCore,
       _vlmClient = vlmClient,
       _publishEngine = publishEngine,
       _pinterestBoardCatalog = pinterestBoardCatalog,
       _demoAssetLoader = demoAssetLoader,
       _thumbnailCacheDir = thumbnailCacheDir,
       _historyPreviewDir = historyPreviewDir,
       _repository = repository,
       _secretVault = secretVault,
       _secretVaultFactory = secretVaultFactory,
       _connectionTester = connectionTester,
       _publishedHashes = List<PublishedHashRecord>.of(
         publishedHashes ?? const <PublishedHashRecord>[],
       ) {
    historyController = HistoryController(
      repository: repository,
      analyticsProviders: analyticsProviders ?? const {},
      instagramGeneration: () =>
          secretGeneration(ConnectionServiceKind.instagram),
      onInstagramRevoked: markInstagramTokenRevoked,
      loadDemoData:
          loadDemoData && publishEngine == null && analyticsProviders == null,
    );
    if (loadDemoData) {
      _seedDemoData();
      _isDemoDataOnly = true;
    } else {
      _selectedGroupId = '';
      _selectedPhotoId = null;
    }
  }

  static final PostGroup _emptyGroup = PostGroup(id: '');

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
  WorkspaceRepository? _repository;
  SecretVault? _secretVault;
  final Future<SecretVault> Function()? _secretVaultFactory;
  final ServiceConnectionTester? _connectionTester;
  final _savedSecretKeys = <String>{};
  final _secretGenerations = <ConnectionServiceKind, int>{};
  final _testingServices = <ConnectionServiceKind>{};
  final _connectionResults = <ConnectionServiceKind, ConnectionCheckResult>{};
  final _invalidatedTests = <ConnectionServiceKind>{};
  List<String> _discoveredAiModels = const [];
  List<PinterestBoard> _boards = defaultBoards;
  bool _hasRealCachedBoards = false;
  bool _hydrated = false;
  Future<void>? _hydration;
  late Future<void> _persistTail = Future<void>.value();

  final MediaCoreClient? _mediaCore;
  final VlmClient? _vlmClient;
  final PublishEngine? _publishEngine;
  final PinterestBoardCatalog? _pinterestBoardCatalog;
  final Future<List<int>?> Function(String assetPath)? _demoAssetLoader;
  final String? _thumbnailCacheDir;
  final String? _historyPreviewDir;
  final _publishing = <Future<void>>{};
  Future<void> _vaultTail = Future.value();
  final List<PublishedHashRecord> _publishedHashes;
  final Map<String, CancelToken> _publishCancelTokens = <String, CancelToken>{};
  CancelToken? _boardSyncCancelToken;
  bool _isSyncingBoards = false;
  String? _boardSyncError;
  final Set<String> _skipOversizedGroups = <String>{};

  AppSection _section = AppSection.studio;
  final List<AppSection> _backHistory = [];
  final List<AppSection> _forwardHistory = [];
  PreviewDeviceMode _previewDevice = PreviewDeviceMode.phone;
  PlatformKind _previewChannel = PlatformKind.instagram;
  String _searchQuery = '';
  bool _showCropGrid = true;
  bool _simulateIgError = true;
  AiGenerationStage _aiStage = AiGenerationStage.idle;
  VlmGenerationTarget _aiActiveTarget = VlmGenerationTarget.allPlatforms;
  PlatformKind? _aiActivePlatform;
  String _aiActiveModel = '';
  String _aiActiveGroupId = '';
  String _aiActiveGroupTitle = '';
  int _aiPrepDone = 0;
  int _aiPrepTotal = 0;
  String? _aiErrorMessage;
  CancelToken? _aiCancelToken;
  bool _disposed = false;
  bool _isDemoDataOnly = false;

  bool _isImporting = false;
  int _importDone = 0;
  int _importTotal = 0;
  CancelToken? _importCancelToken;

  SiglipModelStatus? _siglipStatus;
  CancelToken? _siglipDownloadCancelToken;
  bool _isReembedding = false;
  int _reembedDone = 0;
  int _reembedTotal = 0;

  int _noticeSeq = 0;
  int _importSeq = 0;
  int _textPostSeq = 0;
  int _manualGroupSeq = 0;
  StudioNotice? _latestNotice;

  final List<MediaItem> _mediaOrder = <MediaItem>[];
  final Map<String, MediaItem> _mediaById = <String, MediaItem>{};
  List<PostGroup> _groups = <PostGroup>[];
  final Map<String, PostGroup> _templatesByLeadMedia = <String, PostGroup>{};
  final Map<String, PublishRun> _publishRuns = <String, PublishRun>{};
  late final HistoryController historyController;

  String _selectedGroupId = 'g1';
  String? _selectedPhotoId = 'p1';

  // --- Public getters ---

  AppSettings get settings => _settings;
  AppSection get section => _section;
  bool get canGoBack => _backHistory.isNotEmpty;
  bool get canGoForward => _forwardHistory.isNotEmpty;
  PreviewDeviceMode get previewDevice => _previewDevice;
  String get searchQuery => _searchQuery;
  bool get showCropGrid => _showCropGrid;
  bool get simulateIgError => _simulateIgError;
  bool get isLivePublishEnabled => _publishEngine != null;
  bool get isPublishingActiveGroup =>
      _publishCancelTokens.containsKey(activeGroup.id);
  bool isPublishingGroup(String groupId) =>
      _publishCancelTokens.containsKey(groupId);
  bool get isSyncingBoards => _isSyncingBoards;
  String? get boardSyncError => _boardSyncError;
  bool get hasRealCachedBoards => _hasRealCachedBoards;
  bool get skipOversizedTelegramOriginals =>
      _skipOversizedGroups.contains(activeGroup.id);
  bool skipOversizedTelegramOriginalsFor(String groupId) =>
      _skipOversizedGroups.contains(groupId);
  int secretGeneration(ConnectionServiceKind service) =>
      _secretGenerations[service] ?? 0;
  String? get connectedInstagramUsername =>
      _connectionResults[ConnectionServiceKind.instagram]?.metadata['username'];
  String? get connectedTelegramChannelTitle =>
      _connectionResults[ConnectionServiceKind.telegram]
          ?.metadata['channelTitle'];
  List<MediaItem> oversizedTelegramOriginalsOf(PostGroup group) =>
      PlatformRules.findOversizedTelegramOriginals(orderedPhotosOf(group));
  bool get aiLoading => _aiStage != AiGenerationStage.idle;
  AiGenerationStage get aiStage => _aiStage;
  VlmGenerationTarget get aiActiveTarget => _aiActiveTarget;
  PlatformKind? get aiActivePlatform => _aiActivePlatform;
  String get aiActiveModel =>
      _aiActiveModel.isNotEmpty ? _aiActiveModel : _settings.aiModel;
  String get aiActiveGroupId => _aiActiveGroupId;
  String get aiActiveGroupTitle => _aiActiveGroupTitle;
  int get aiPrepDone => _aiPrepDone;
  int get aiPrepTotal => _aiPrepTotal;
  String? get aiErrorMessage => _aiErrorMessage;
  StudioNotice? get latestNotice => _latestNotice;
  bool get hasGroups => _groups.isNotEmpty;
  bool get hasMedia => _mediaOrder.isNotEmpty;
  bool get isDemoWorkspace => _isDemoDataOnly;
  bool get isMediaCoreAvailable => _mediaCore?.isNativeAvailable ?? false;
  String? get mediaCoreVersion => _mediaCore?.engineVersion;
  bool get isImporting => _isImporting;
  int get importDone => _importDone;
  int get importTotal => _importTotal;
  SiglipModelStatus? get siglipStatus => _siglipStatus;
  bool get isSiglipDownloading =>
      _siglipStatus?.state == SiglipModelState.downloading;
  bool get isReembedding => _isReembedding;
  int get reembedDone => _reembedDone;
  int get reembedTotal => _reembedTotal;
  bool get hasManualLockedPhotoGroups =>
      _groups.any((g) => g.isManualLocked && g.mediaIds.isNotEmpty);

  bool get isPersistentStorageActive => _repository != null;
  String? get secretVaultBackendName => _secretVault?.backendName;
  bool get isHydrated => _hydrated;
  bool hasSecret(String key) => _savedSecretKeys.contains(key);
  bool isTestingConnection(ConnectionServiceKind service) =>
      _testingServices.contains(service);
  ConnectionCheckResult? connectionResult(ConnectionServiceKind service) =>
      _connectionResults[service];
  List<String> get discoveredAiModels => List.unmodifiable(_discoveredAiModels);
  List<String> get selectableAiModels => List.unmodifiable(<String>{
    ...availableAiModels,
    ..._discoveredAiModels,
    if (_settings.aiModel.isNotEmpty) _settings.aiModel,
  });
  List<PinterestBoard> get boards => _boards;
  List<PostGroup> get groups => List<PostGroup>.unmodifiable(_groups);
  List<PublishHistoryEntry> get historyEntries =>
      List<PublishHistoryEntry>.unmodifiable(
        historyController.runs.map(_historyEntry),
      );

  List<PostGroup> get filteredGroups {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return List<PostGroup>.unmodifiable(_groups);
    return List<PostGroup>.unmodifiable(
      _groups.where((group) => _matchesSearch(group, query)),
    );
  }

  PostGroup get activeGroup {
    if (_groups.isEmpty) return _emptyGroup;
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

  /// Photos in manual/group filmstrip order.
  List<MediaItem> orderedPhotosOf(PostGroup group) {
    if (group.mediaIds.isEmpty) return const <MediaItem>[];
    return <MediaItem>[
      for (final id in group.mediaIds)
        if (_mediaById[id] != null) _mediaById[id]!,
    ];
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
    if (isPublishingGroup(group.id)) return GroupStatusKind.sending;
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
      for (final board in boards) {
        if (board.id == id) return board;
      }
    }
    if (boards.isEmpty) {
      return const PinterestBoard(id: '', name: '—');
    }
    return boards.first;
  }

  bool hasValidBoard(String? id) =>
      id != null && id.isNotEmpty && boards.any((b) => b.id == id);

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

  // --- Local workspace and vault ---

  Future<void> hydrate() => _hydration ??= _hydrate();

  Future<void> _hydrate() async {
    await Future.wait([_loadWorkspace(), _loadVault()]);
    if (_disposed) return;
    _hydrated = true;
    notifyListeners();
  }

  Future<void> _loadVault() async {
    try {
      _secretVault ??= await _secretVaultFactory?.call();
      final vault = _secretVault;
      if (vault == null) return;
      for (final key in SecretKeys.all) {
        if (_disposed) return;
        try {
          if (await vault.containsKey(key)) _savedSecretKeys.add(key);
        } catch (_) {
          _emitNotice(StudioNoticeKind.persistenceError);
        }
      }
    } catch (_) {
      _emitNotice(StudioNoticeKind.persistenceError);
    }
  }

  Future<void> _loadWorkspace() async {
    final repo = _repository;
    if (repo == null) return;
    try {
      final (settings, boards, hashes, runs, media, groups) = await (
        repo.loadSettings(),
        repo.loadCachedBoards(),
        repo.loadPublishedHashes(),
        historyController.hydrate(),
        repo.loadMediaItems(),
        repo.loadGroups(),
      ).wait;
      if (_disposed) return;
      _settings = settings;
      if (boards.isNotEmpty) {
        _boards = List.unmodifiable(boards);
        _hasRealCachedBoards = true;
      }
      _publishedHashes
        ..clear()
        ..addAll(hashes);

      if (runs.isNotEmpty) {
        // SQLite returns newest first, including ties on creation time.
        final recoveryTime = DateTime.now().toUtc();
        for (final rawRun in runs) {
          final run = _recoverInterruptedRun(rawRun, now: recoveryTime);
          if (!identical(run, rawRun)) {
            historyController.upsertRun(run);
            _enqueuePersist(() => _repository!.savePublishRun(run));
          }
          final current = _publishRuns[run.groupId];
          if (current == null || run.createdAt.isAfter(current.createdAt)) {
            _publishRuns[run.groupId] = run;
          }
        }
      }
      // History can outlive a removed group and its original media.
      final groupIds = [
        ...groups.map((g) => g.id),
        ...runs.map((r) => r.groupId),
      ];
      _textPostSeq = _maxSuffix(groupIds.where((id) => id.startsWith('gt_')));
      _manualGroupSeq = _maxSuffix(
        groupIds.where((id) => id.startsWith('g_manual_')),
      );
      _importSeq = _maxSuffix([
        ...media.map((item) => item.id),
        ...groupIds.where(
          (id) => id.startsWith('auto-m_') || id.startsWith('g_demo_'),
        ),
      ]);

      if (groups.isEmpty && media.isEmpty) return;
      _isDemoDataOnly = false;
      _mediaOrder
        ..clear()
        ..addAll(media);
      _mediaById
        ..clear()
        ..addEntries(media.map((item) => MapEntry(item.id, item)));
      _groups = List.of(groups);
      _templatesByLeadMedia.clear();
      for (final group in groups) {
        _rememberTemplate(group);
      }
      _selectedGroupId = groups.firstOrNull?.id ?? '';
      _selectedPhotoId = coverPhotoOf(activeGroup)?.id;
    } catch (_) {
      // Never replace an unreadable workspace with a snapshot of the demo.
      _repository = null;
      _emitNotice(StudioNoticeKind.persistenceError);
    }
  }

  static int _maxSuffix(Iterable<String> ids) {
    final suffix = RegExp(r'\d+$');
    var max = 0;
    for (final id in ids) {
      final match = suffix.firstMatch(id);
      if (match == null) continue;
      final value = int.tryParse(match[0]!) ?? 0;
      if (value > max) max = value;
    }
    return max;
  }

  Future<void> flushPersistence() async {
    // During normal use callers can flush a confirmed ID mid-publish.
    if (_disposed) await Future.wait(_publishing);
    await _vaultTail;
    await _persistTail;
  }

  void _enqueuePersist(Future<void> Function() task) {
    if (_repository == null) return;
    _persistTail = _persistTail.then((_) async {
      try {
        await task();
      } catch (_) {
        _persistenceError();
      }
    });
  }

  void _persistenceError() {
    if (_disposed) return;
    _emitNotice(StudioNoticeKind.persistenceError);
    notifyListeners();
  }

  void _persistSettings() {
    final settings = _settings;
    _enqueuePersist(() => _repository!.saveSettings(settings));
  }

  void _persistGroup(PostGroup group) {
    if (_isDemoDataOnly) {
      _persistWorkspaceSnapshot();
    } else {
      _enqueuePersist(() => _repository!.saveGroup(group));
    }
  }

  void _persistWorkspaceSnapshot() {
    final repo = _repository;
    if (repo == null) return;
    _isDemoDataOnly = false;
    final media = List.of(_mediaOrder);
    final groups = List.of(_groups);
    _enqueuePersist(
      () => repo.replaceWorkspace(mediaItems: media, groups: groups),
    );
  }

  // --- Navigation & selection ---

  void setNavigationPage(AppSection next) {
    if (_pushSection(next)) notifyListeners();
  }

  bool _pushSection(AppSection next) {
    if (_section == next) return false;
    _forwardHistory.clear();
    _changeSection(next, _backHistory);
    return true;
  }

  void _changeSection(AppSection next, List<AppSection> history) {
    if (_section == AppSection.history) historyController.closeDrawer();
    history.add(_section);
    if (history.length > 64) history.removeAt(0);
    _section = next;
  }

  bool navigateBack() {
    if (!canGoBack) return false;
    _changeSection(_backHistory.removeLast(), _forwardHistory);
    notifyListeners();
    return true;
  }

  bool navigateForward() {
    if (!canGoForward) return false;
    _changeSection(_forwardHistory.removeLast(), _backHistory);
    notifyListeners();
    return true;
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
    _replaceGroup(
      group.copyWith(
        coverMediaId: photo.id,
        paletteSeed: photo.dominantColorHex ?? group.paletteSeed,
      ),
    );
    _emitNotice(StudioNoticeKind.coverSet, arg1: photo.fileName);
    notifyListeners();
  }

  void reorderPhoto(String groupId, String draggedPhotoId, int targetIndex) {
    if (isPublishingGroup(groupId)) return;
    final groupIdx = _groups.indexWhere((g) => g.id == groupId);
    if (groupIdx == -1) return;
    final group = _groups[groupIdx];
    final currentIndex = group.mediaIds.indexOf(draggedPhotoId);
    if (currentIndex == -1) return;
    final clampedTarget = targetIndex.clamp(0, group.mediaIds.length - 1);
    if (currentIndex == clampedTarget) return;

    final nextIds = List<String>.of(group.mediaIds);
    final moved = nextIds.removeAt(currentIndex);
    nextIds.insert(clampedTarget, moved);

    _replaceGroup(group.copyWith(mediaIds: nextIds, isManualLocked: true));
    _selectedGroupId = groupId;
    _selectedPhotoId = draggedPhotoId;
    notifyListeners();
  }

  void nudgeActivePhoto(int delta) {
    if (_groups.isEmpty) return;
    final group = activeGroup;
    final photo = activePhotoOf(group);
    if (photo == null || group.mediaIds.length < 2) return;
    final currentIndex = group.mediaIds.indexOf(photo.id);
    if (currentIndex == -1) return;
    final nextIndex = currentIndex + delta;
    if (nextIndex < 0 || nextIndex >= group.mediaIds.length) return;
    reorderPhoto(group.id, photo.id, nextIndex);
  }

  void splitGroupAtActivePhoto() {
    if (_groups.isEmpty) return;
    final group = activeGroup;
    if (isPublishingGroup(group.id)) return;
    if (group.mediaIds.length < 2) return;
    final groupIdx = _groups.indexWhere((g) => g.id == group.id);
    if (groupIdx == -1) return;

    final active = activePhotoOf(group);
    final idx = active == null ? 0 : group.mediaIds.indexOf(active.id);
    final splitIndex = idx > 0 ? idx : 1;

    final leftIds = group.mediaIds.sublist(0, splitIndex);
    final rightIds = group.mediaIds.sublist(splitIndex);

    final leftCover =
        group.coverMediaId != null && leftIds.contains(group.coverMediaId)
        ? group.coverMediaId
        : leftIds.first;
    final rightCover =
        group.coverMediaId != null && rightIds.contains(group.coverMediaId)
        ? group.coverMediaId
        : rightIds.first;

    final leftGroup = group.copyWith(
      mediaIds: leftIds,
      coverMediaId: leftCover,
      paletteSeed: _mediaById[leftCover]?.dominantColorHex ?? group.paletteSeed,
      isManualLocked: true,
    );

    final rightId = 'g_manual_${++_manualGroupSeq}';
    final rightTitle = '${group.title} (2)';
    final rightDrafts = <PlatformKind, PlatformDraft>{
      for (final platform in PlatformKind.values)
        platform: PlatformDraft(
          platform: platform,
          enabled: group.drafts[platform]?.enabled ?? true,
          boardId: platform == PlatformKind.pinterest
              ? (group.drafts[PlatformKind.pinterest]?.boardId ??
                    boards.first.id)
              : null,
          pinterestAllPhotos: platform == PlatformKind.pinterest
              ? (group.drafts[PlatformKind.pinterest]?.pinterestAllPhotos ??
                    _settings.pinterestDefaultAllPhotos)
              : false,
        ),
    };

    final rightGroup = PostGroup(
      id: rightId,
      title: rightTitle,
      mediaIds: rightIds,
      coverMediaId: rightCover,
      isManualLocked: true,
      sortOrder: groupIdx + 1,
      capturedAt: _mediaById[rightIds.first]?.capturedAt ?? group.capturedAt,
      stylePreset: group.stylePreset,
      tgAttachOriginals: group.tgAttachOriginals,
      igCropMode: group.igCropMode,
      stripGps: group.stripGps,
      includeExifInAi: group.includeExifInAi,
      paletteSeed:
          _mediaById[rightCover]?.dominantColorHex ?? group.paletteSeed,
      drafts: rightDrafts,
    );

    final nextGroups = List<PostGroup>.of(_groups);
    nextGroups[groupIdx] = leftGroup;
    nextGroups.insert(groupIdx + 1, rightGroup);
    _groups = <PostGroup>[
      for (var i = 0; i < nextGroups.length; i++)
        nextGroups[i].copyWith(sortOrder: i),
    ];
    _rememberTemplate(leftGroup);
    _rememberTemplate(rightGroup);
    _selectedGroupId = rightGroup.id;
    _selectedPhotoId = rightIds.first;
    _persistWorkspaceSnapshot();
    _emitNotice(StudioNoticeKind.groupSplit, arg1: rightGroup.title);
    notifyListeners();
  }

  void mergeActiveGroupWith(String targetGroupId) {
    if (_groups.length < 2) return;
    if (isPublishingGroup(activeGroup.id) || isPublishingGroup(targetGroupId)) {
      return;
    }
    final activeIdx = _groups.indexWhere((g) => g.id == activeGroup.id);
    final targetIdx = _groups.indexWhere((g) => g.id == targetGroupId);
    if (activeIdx == -1 || targetIdx == -1 || activeIdx == targetIdx) return;

    final current = _groups[activeIdx];
    final target = _groups[targetIdx];

    final mergedIds = <String>[
      ...current.mediaIds,
      for (final id in target.mediaIds)
        if (!current.mediaIds.contains(id)) id,
    ];
    final nextCover =
        current.coverMediaId != null && mergedIds.contains(current.coverMediaId)
        ? current.coverMediaId
        : (mergedIds.isNotEmpty ? mergedIds.first : null);
    final nextPaletteSeed =
        current.paletteSeed ??
        (nextCover != null ? _mediaById[nextCover]?.dominantColorHex : null) ??
        target.paletteSeed;

    final merged = current.copyWith(
      mediaIds: mergedIds,
      coverMediaId: nextCover,
      paletteSeed: nextPaletteSeed,
      isManualLocked: true,
    );

    final nextGroups = List<PostGroup>.of(_groups);
    nextGroups[activeIdx] = merged;
    nextGroups.removeAt(targetIdx);
    _groups = <PostGroup>[
      for (var i = 0; i < nextGroups.length; i++)
        nextGroups[i].copyWith(sortOrder: i),
    ];
    _publishRuns.remove(target.id);
    _rememberTemplate(merged);
    _selectedGroupId = merged.id;
    _selectedPhotoId ??= nextCover;
    _persistWorkspaceSnapshot();
    _emitNotice(
      StudioNoticeKind.groupMerged,
      arg1: target.title,
      arg2: merged.title,
    );
    notifyListeners();
  }

  void unlockManualGroupsAndRecluster() {
    if (_groups.isEmpty || _publishCancelTokens.isNotEmpty) return;
    _groups = <PostGroup>[
      for (final group in _groups)
        group.mediaIds.isEmpty
            ? group.copyWith(isManualLocked: true)
            : group.copyWith(isManualLocked: false),
    ];
    _reclusterWithCurrentSensitivity(emitClusterNotice: false);
    _persistWorkspaceSnapshot();
    _emitNotice(StudioNoticeKind.groupsUnlocked, arg1: '${_groups.length}');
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
    _persistWorkspaceSnapshot();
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
    _persistSettings();
    final before = _groups;
    _reclusterWithCurrentSensitivity(emitClusterNotice: true);
    if (!listEquals(before, _groups)) _persistWorkspaceSnapshot();
    notifyListeners();
  }

  void _reclusterWithCurrentSensitivity({required bool emitClusterNotice}) {
    final previousCount = _groups.length;
    final clustered = PhotoClusterer.cluster(
      _mediaOrder,
      sensitivity: _settings.clusteringSensitivity,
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
        final coverColor = preservedCover != null
            ? _mediaById[preservedCover]?.dominantColorHex
            : null;
        restored.add(
          template.copyWith(
            mediaIds: cluster.mediaIds,
            coverMediaId: preservedCover,
            isManualLocked: false,
            capturedAt: cluster.capturedAt ?? template.capturedAt,
            paletteSeed: template.paletteSeed ?? coverColor,
            sortOrder: i,
          ),
        );
      } else {
        final coverId =
            cluster.coverMediaId ?? (leadId.isNotEmpty ? leadId : null);
        final coverColor = coverId != null
            ? _mediaById[coverId]?.dominantColorHex
            : null;
        final created = cluster.copyWith(
          title: 'Auto Group ${i + 1}',
          sortOrder: i,
          isManualLocked: false,
          igCropMode: InstagramCropMode.crop4x5,
          stripGps: _settings.defaultStripGps,
          includeExifInAi: _settings.defaultIncludeExifInAi,
          tgAttachOriginals: _settings.defaultTgAttachOriginals,
          paletteSeed: coverColor,
          drafts: _defaultPhotoDrafts(
            pinterestAllPhotos: _settings.pinterestDefaultAllPhotos,
          ),
        );
        _rememberTemplate(created);
        restored.add(created);
      }
    }

    _groups = restored;

    if (_groups.isEmpty) {
      _selectedGroupId = '';
      _selectedPhotoId = null;
      return;
    }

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

    if (emitClusterNotice) {
      if (_groups.length > previousCount) {
        _emitNotice(StudioNoticeKind.clusterSplit);
      } else if (_groups.length < previousCount) {
        _emitNotice(StudioNoticeKind.clusterMerged);
      }
    }
  }

  // --- Real Photo & Folder Import + SigLIP ONNX management ---

  void cancelImport() {
    _importCancelToken?.cancel();
  }

  Future<void> importPaths(List<String> paths) async {
    if (_isImporting || paths.isEmpty || _disposed) return;

    final scan = await _scanInputPaths(paths);
    if (_disposed) return;

    if (scan.supported.isEmpty) {
      if (scan.skippedUnsupported > 0) {
        _emitNotice(
          StudioNoticeKind.importUnsupportedOnly,
          arg1: '${scan.skippedUnsupported}',
        );
      } else {
        _emitNotice(StudioNoticeKind.importNoneFound);
      }
      notifyListeners();
      return;
    }

    final core = _mediaCore;
    if (core == null || !core.isNativeAvailable) {
      _emitNotice(StudioNoticeKind.mediaCoreUnavailable);
      notifyListeners();
      return;
    }

    if (_siglipStatus == null) {
      await refreshSiglipStatus();
      if (_disposed) return;
    }

    final token = CancelToken();
    _importCancelToken = token;
    _isImporting = true;
    _importDone = 0;
    _importTotal = scan.supported.length;
    notifyListeners();

    List<MediaProbeResult> results;
    try {
      final cacheDir =
          _thumbnailCacheDir ??
          p.join(Directory.systemTemp.path, 'finepost_thumbs');
      final modelPath = _siglipStatus?.state == SiglipModelState.ready
          ? _siglipStatus!.modelPath
          : null;
      results = await core.importBatch(
        MediaImportRequest(
          sourcePaths: scan.supported,
          thumbnailCacheDir: cacheDir,
          siglipModelPath: modelPath,
        ),
        cancelToken: token,
        onProgress: (done, total) {
          if (_disposed) return;
          _importDone = done;
          _importTotal = total;
          notifyListeners();
        },
      );
    } catch (_) {
      if (_disposed) return;
      _emitNotice(
        token.isCancelled
            ? StudioNoticeKind.importCancelled
            : StudioNoticeKind.importFailed,
      );
      return;
    } finally {
      _isImporting = false;
      _importCancelToken = null;
      notifyListeners();
    }

    if (_disposed) return;
    if (token.isCancelled) {
      _emitNotice(StudioNoticeKind.importCancelled);
      notifyListeners();
      return;
    }

    final okResults = results.where((r) => r.ok).toList();
    if (okResults.isEmpty) {
      _emitNotice(StudioNoticeKind.importFailed);
      notifyListeners();
      return;
    }

    if (_isDemoDataOnly) {
      _mediaOrder.clear();
      _mediaById.clear();
      _groups = <PostGroup>[];
      _templatesByLeadMedia.clear();
      _publishRuns.clear();
      _selectedGroupId = '';
      _selectedPhotoId = null;
      _isDemoDataOnly = false;
    }

    final existingItems = List<MediaItem>.of(_mediaOrder);
    final importedIds = <String>[];

    for (final probe in okResults) {
      final id = 'm_${++_importSeq}';
      var item = MediaItem(
        id: id,
        sourcePath: probe.sourcePath,
        fileName: probe.fileName,
        fileSizeBytes: probe.fileSizeBytes,
        width: probe.width,
        height: probe.height,
        capturedAt: probe.capturedAt,
        exif: probe.exif,
        sha256: probe.sha256,
        pHash: probe.pHash,
        thumbnailPath: probe.thumbnailPath,
        embedding: probe.embedding,
        embeddingModel: probe.embeddingModel,
        dominantColorHex: probe.dominantColorHex,
      );

      final dupMatch = DuplicateDetector.checkItem(
        item,
        published: _publishedHashes,
        workspaceItems: existingItems,
      );
      if (dupMatch != null) {
        final note = dupMatch.reason == DuplicateReason.exactSha256
            ? 'Exact match (SHA-256): ${dupMatch.matchedLabel}'
            : 'Near match (pHash d=${dupMatch.hammingDistance}): ${dupMatch.matchedLabel}';
        item = item.copyWith(isDuplicate: true, duplicateNote: note);
      }

      existingItems.add(item);
      _mediaOrder.add(item);
      _mediaById[id] = item;
      importedIds.add(id);
    }

    _reclusterWithCurrentSensitivity(emitClusterNotice: false);

    _persistWorkspaceSnapshot();
    if (importedIds.isNotEmpty) {
      final firstImportedId = importedIds.first;
      for (final group in _groups) {
        if (group.mediaIds.contains(firstImportedId)) {
          _selectedGroupId = group.id;
          _selectedPhotoId = coverPhotoOf(group)?.id ?? firstImportedId;
          break;
        }
      }
    }

    _searchQuery = '';
    _pushSection(AppSection.studio);
    if (scan.skippedUnsupported > 0) {
      _emitNotice(
        StudioNoticeKind.importedBatchWithSkipped,
        arg1: '${okResults.length}',
        arg2: '${scan.skippedUnsupported}',
      );
    } else {
      _emitNotice(
        StudioNoticeKind.importedBatch,
        arg1: '${okResults.length}',
        arg2: '${_groups.length}',
      );
    }
    notifyListeners();
  }

  Future<({List<String> supported, int skippedUnsupported})> _scanInputPaths(
    List<String> inputPaths,
  ) async {
    final seen = <String>{};
    final supported = <String>[];
    var skippedUnsupported = 0;

    bool hasHiddenRelativeSegment(String relativePath) => p
        .split(relativePath)
        .any((part) => part.startsWith('.') && part != '.' && part != '..');

    void classifyFile(String filePath, {String? relativeTo}) {
      final normalized = p.normalize(filePath);
      final rel = relativeTo == null
          ? p.basename(normalized)
          : p.relative(normalized, from: relativeTo);
      if (hasHiddenRelativeSegment(rel) || !seen.add(normalized)) return;
      final ext = p.extension(normalized).toLowerCase();
      final cleanExt = ext.startsWith('.') ? ext.substring(1) : ext;
      if (supportedImageExtensions.contains(cleanExt)) {
        supported.add(normalized);
      } else {
        skippedUnsupported++;
      }
    }

    for (final rawPath in inputPaths) {
      if (rawPath.trim().isEmpty) continue;
      try {
        final entityType = await FileSystemEntity.type(
          rawPath,
          followLinks: false,
        );
        if (entityType == FileSystemEntityType.file) {
          classifyFile(rawPath);
        } else if (entityType == FileSystemEntityType.directory) {
          final dir = Directory(rawPath);
          await for (final entity in dir.list(
            recursive: true,
            followLinks: false,
          )) {
            if (entity is File) {
              classifyFile(entity.path, relativeTo: rawPath);
            }
          }
        }
      } on FileSystemException {
        continue;
      }
    }

    supported.sort();
    return (supported: supported, skippedUnsupported: skippedUnsupported);
  }

  Future<void> refreshSiglipStatus() async {
    final core = _mediaCore;
    if (core == null || !core.isNativeAvailable) {
      _siglipStatus = null;
      notifyListeners();
      return;
    }
    try {
      final status = await core.getSiglipStatus();
      if (_disposed) return;
      _siglipStatus = status;
    } catch (error) {
      if (_disposed) return;
      _siglipStatus = SiglipModelStatus(
        state: SiglipModelState.error,
        modelId: _siglipStatus?.modelId ?? 'siglip-base-patch16-224-int8',
        errorMessage: '$error',
      );
    }
    notifyListeners();
  }

  Future<void> downloadSiglipModel() async {
    final core = _mediaCore;
    if (core == null || !core.isNativeAvailable || isSiglipDownloading) return;

    final modelId = _siglipStatus?.modelId ?? 'siglip-base-patch16-224-int8';
    final token = CancelToken();
    _siglipDownloadCancelToken = token;
    _siglipStatus = SiglipModelStatus(
      state: SiglipModelState.downloading,
      modelId: modelId,
      bytesDownloaded: 0,
      totalBytes: _siglipStatus?.totalBytes,
    );
    notifyListeners();

    try {
      final result = await core.downloadSiglipModel(
        cancelToken: token,
        onProgress: (downloaded, total) {
          if (_disposed) return;
          _siglipStatus = SiglipModelStatus(
            state: SiglipModelState.downloading,
            modelId: modelId,
            bytesDownloaded: downloaded,
            totalBytes: total,
          );
          notifyListeners();
        },
      );
      if (_disposed) return;
      _siglipStatus = result;
      if (result.state == SiglipModelState.ready) {
        _emitNotice(StudioNoticeKind.siglipReady);
      } else if (token.isCancelled) {
        _emitNotice(StudioNoticeKind.siglipDownloadCancelled);
      }
    } catch (error) {
      if (_disposed) return;
      if (token.isCancelled) {
        _siglipStatus = SiglipModelStatus(
          state: SiglipModelState.notDownloaded,
          modelId: modelId,
        );
        _emitNotice(StudioNoticeKind.siglipDownloadCancelled);
      } else {
        _siglipStatus = SiglipModelStatus(
          state: SiglipModelState.error,
          modelId: modelId,
          errorMessage: '$error',
        );
      }
    } finally {
      _siglipDownloadCancelToken = null;
      notifyListeners();
    }
  }

  void cancelSiglipDownload() {
    _siglipDownloadCancelToken?.cancel();
  }

  Future<void> recomputeEmbeddingsWithSiglip() async {
    final core = _mediaCore;
    if (core == null ||
        !core.isNativeAvailable ||
        _isReembedding ||
        _isDemoDataOnly ||
        _mediaOrder.isEmpty) {
      return;
    }

    if (_siglipStatus == null) {
      await refreshSiglipStatus();
      if (_disposed) return;
    }

    final modelPath = _siglipStatus?.state == SiglipModelState.ready
        ? _siglipStatus!.modelPath
        : null;
    final modelId = _siglipStatus?.modelId ?? 'siglip-onnx';

    _isReembedding = true;
    _reembedDone = 0;
    _reembedTotal = _mediaOrder.length;
    notifyListeners();

    try {
      for (var i = 0; i < _mediaOrder.length; i++) {
        final item = _mediaOrder[i];
        final embedding = await core.computeEmbedding(
          item.sourcePath,
          siglipModelPath: modelPath,
        );
        if (_disposed) return;
        if (embedding != null && embedding.isNotEmpty) {
          final updated = item.copyWith(
            embedding: embedding,
            embeddingModel: modelPath != null ? modelId : item.embeddingModel,
          );
          _mediaOrder[i] = updated;
          _mediaById[updated.id] = updated;
        }
        _reembedDone = i + 1;
        notifyListeners();
      }
      _reclusterWithCurrentSensitivity(emitClusterNotice: false);
      _persistWorkspaceSnapshot();
      _emitNotice(
        StudioNoticeKind.siglipReembedded,
        arg1: '${_mediaOrder.length}',
      );
    } finally {
      _isReembedding = false;
      notifyListeners();
    }
  }

  // --- Demo import & text post ---

  void simulateImportPhoto() {
    final seq = ++_importSeq;
    final id = 'p_imp_$seq';
    final fileNumber = 4600 + seq * 7;
    if (_groups.isEmpty) {
      final item = MediaItem(
        id: id,
        sourcePath: '/demo/DSCF$fileNumber.JPG',
        fileName: 'DSCF$fileNumber.JPG',
        fileSizeBytes: (15.4 * 1024 * 1024).round(),
        width: 800,
        height: 600,
        capturedAt: DateTime(2026, 10, 20, 12, 0).add(Duration(minutes: seq)),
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
      );
      _mediaOrder.add(item);
      _mediaById[id] = item;
      final created = PostGroup(
        id: 'g_demo_$seq',
        title: 'Auto Group 1',
        mediaIds: <String>[id],
        coverMediaId: id,
        capturedAt: item.capturedAt,
        igCropMode: InstagramCropMode.crop4x5,
        paletteSeed: 'autumn',
        drafts: _defaultPhotoDrafts(),
      );
      _groups = <PostGroup>[created];
      _rememberTemplate(created);
      _selectedGroupId = created.id;
      _selectedPhotoId = id;
      _pushSection(AppSection.studio);
      _persistWorkspaceSnapshot();
      _emitNotice(StudioNoticeKind.importedPhoto);
      notifyListeners();
      return;
    }
    final group = activeGroup;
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
    _replaceGroup(updated, mediaChanged: true);
    _selectedPhotoId = id;
    _pushSection(AppSection.studio);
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
      stripGps: _settings.defaultStripGps,
      includeExifInAi: _settings.defaultIncludeExifInAi,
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
          boardId: boards.first.id,
          pinterestAllPhotos: _settings.pinterestDefaultAllPhotos,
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
    _pushSection(AppSection.studio);
    _persistWorkspaceSnapshot();
    _emitNotice(StudioNoticeKind.createdTextPost);
    notifyListeners();
  }

  // --- Composer & preview actions ---

  void togglePlatform(PlatformKind platform) {
    final group = activeGroup;
    if (isPublishingGroup(group.id)) return;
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
    if (isPublishingGroup(group.id)) return;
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

  void cyclePreviewChannel({int delta = 1}) {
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
    _previewChannel = channels[(index + delta) % channels.length];
    notifyListeners();
  }

  void setPreviewDevice(PreviewDeviceMode mode) {
    if (_previewDevice == mode) return;
    _previewDevice = mode;
    notifyListeners();
  }

  void setTgOriginals(bool value) {
    if (isPublishingActiveGroup) return;
    _replaceGroup(activeGroup.copyWith(tgAttachOriginals: value));
    notifyListeners();
  }

  void setStripGps(bool value) {
    if (isPublishingActiveGroup) return;
    _replaceGroup(activeGroup.copyWith(stripGps: value));
    notifyListeners();
  }

  void setIncludeExifInAi(bool value) {
    _replaceGroup(activeGroup.copyWith(includeExifInAi: value));
    notifyListeners();
  }

  void setPinterestAllPhotos(bool value) {
    final group = activeGroup;
    if (isPublishingGroup(group.id)) return;
    final draft =
        group.drafts[PlatformKind.pinterest] ??
        PlatformDraft(
          platform: PlatformKind.pinterest,
          boardId: boards.firstOrNull?.id,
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
    if (isPublishingGroup(group.id)) return;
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

  void setSkipOversizedTelegramOriginals(bool value) {
    final groupId = activeGroup.id;
    if (groupId.isEmpty) return;
    final changed = value
        ? _skipOversizedGroups.add(groupId)
        : _skipOversizedGroups.remove(groupId);
    if (!changed) return;
    notifyListeners();
  }

  void cancelActivePublish() {
    _publishCancelTokens[activeGroup.id]?.cancel();
  }

  Future<T> _serializeVault<T>(Future<T> Function() task) {
    final result = _vaultTail.then((_) => task());
    _vaultTail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> handleInstagramTokenRefreshed(
    String accessToken,
    DateTime? expiresAt, {
    int? expectedGeneration,
  }) async {
    if (_settings.instagramAuthMode != InstagramAuthMode.instagramLogin) return;
    await _refreshCredentials(
      ConnectionServiceKind.instagram,
      expectedGeneration,
      expiresAt,
      {SecretKeys.instagramAccessToken: accessToken.trim()},
    );
  }

  Future<void> handlePinterestTokenRefreshed({
    required String accessToken,
    String? refreshToken,
    DateTime? expiresAt,
    int? expectedGeneration,
  }) => _refreshCredentials(
    ConnectionServiceKind.pinterest,
    expectedGeneration,
    expiresAt,
    {
      SecretKeys.pinterestAccessToken: accessToken.trim(),
      if (refreshToken?.trim().isNotEmpty == true)
        SecretKeys.pinterestRefreshToken: refreshToken!.trim(),
    },
  );

  Future<void> _refreshCredentials(
    ConnectionServiceKind service,
    int? expectedGeneration,
    DateTime? expiresAt,
    Map<String, String> tokens,
  ) {
    final generation = expectedGeneration ?? secretGeneration(service);
    bool stale() =>
        _disposed ||
        secretGeneration(service) != generation ||
        (service == ConnectionServiceKind.instagram &&
            _settings.instagramAuthMode != InstagramAuthMode.instagramLogin);
    return _serializeVault(() async {
      final vault = _secretVault;
      if (vault == null || tokens.values.first.isEmpty) return;
      try {
        for (final entry in tokens.entries) {
          if (stale()) return;
          await vault.write(entry.key, entry.value);
          _savedSecretKeys.add(entry.key);
        }
      } catch (_) {
        // Failed writes must never advance expiry metadata.
        return;
      }
      if (stale()) return;
      final expiry = expiresAt?.toUtc().toIso8601String() ?? '';
      final next = service == ConnectionServiceKind.instagram
          ? _settings.copyWith(instagramSessionExpiresAt: expiry)
          : _settings.copyWith(pinterestSessionExpiresAt: expiry);
      if (next != _settings) {
        _settings = next;
        _persistSettings();
      }
      notifyListeners();
    });
  }

  Future<bool> syncPinterestBoards({bool silent = false}) async {
    final catalog = _pinterestBoardCatalog;
    if (catalog == null || _disposed || _isSyncingBoards) return false;
    final startGen = secretGeneration(ConnectionServiceKind.pinterest);
    final startTier = _settings.pinterestStandardAccess;
    final token = CancelToken();
    _boardSyncCancelToken = token;
    _isSyncingBoards = true;
    _boardSyncError = null;
    notifyListeners();
    try {
      final fetched = await catalog.listBoards(cancelToken: token);
      if (_disposed ||
          token.isCancelled ||
          startGen != secretGeneration(ConnectionServiceKind.pinterest) ||
          startTier != _settings.pinterestStandardAccess) {
        return false;
      }
      _boards = List<PinterestBoard>.unmodifiable(fetched);
      _hasRealCachedBoards = true;
      _enqueuePersist(() => _repository!.saveCachedBoards(_boards));
      if (!silent) {
        _emitNotice(StudioNoticeKind.boardsSynced, arg1: '${fetched.length}');
      }
      return true;
    } catch (error) {
      if (_disposed || token.isCancelled) return false;
      final safe = SecretSanitizer.redact(
        error is Exception
            ? error.toString()
            : 'Could not sync Pinterest boards',
      );
      _boardSyncError = safe;
      if (!silent) {
        _emitNotice(StudioNoticeKind.boardsSyncFailed, arg1: safe);
      }
      return false;
    } finally {
      _isSyncingBoards = false;
      if (identical(_boardSyncCancelToken, token)) {
        _boardSyncCancelToken = null;
      }
      notifyListeners();
    }
  }

  // --- Local AI Caption & Hashtag Generation ---

  void clearAiError() {
    if (_aiErrorMessage == null) return;
    _aiErrorMessage = null;
    notifyListeners();
  }

  void cancelAiGeneration() {
    _aiCancelToken?.cancel();
  }

  Future<void> generateAiCaptions({Duration? delay}) =>
      _runAiGeneration(target: VlmGenerationTarget.allPlatforms, delay: delay);

  Future<void> regeneratePlatformDraft(
    PlatformKind platform, {
    Duration? delay,
  }) => _runAiGeneration(
    target: VlmGenerationTarget.singlePlatform,
    targetPlatform: platform,
    delay: delay,
  );

  Future<void> regenerateHashtags(PlatformKind platform, {Duration? delay}) =>
      _runAiGeneration(
        target: VlmGenerationTarget.hashtagsOnly,
        targetPlatform: platform,
        delay: delay,
      );

  Future<void> _runAiGeneration({
    required VlmGenerationTarget target,
    PlatformKind? targetPlatform,
    Duration? delay,
  }) async {
    if (aiLoading || _disposed || _groups.isEmpty) return;
    final targetGroup = activeGroup;
    final hasMedia = targetGroup.mediaIds.isNotEmpty;

    if (target == VlmGenerationTarget.singlePlatform) {
      if (targetPlatform == null ||
          !PlatformRules.isPlatformEligible(
            targetPlatform,
            hasMedia: hasMedia,
          )) {
        return;
      }
    } else if (target == VlmGenerationTarget.hashtagsOnly) {
      if (!hasMedia || targetPlatform == PlatformKind.telegram) return;
    }

    final token = CancelToken();
    _aiCancelToken = token;
    _aiActiveTarget = target;
    _aiActivePlatform = targetPlatform;
    _aiActiveModel = _settings.aiModel;
    _aiActiveGroupId = targetGroup.id;
    _aiActiveGroupTitle = targetGroup.title;
    _aiErrorMessage = null;
    _aiPrepDone = 0;
    _aiPrepTotal = 0;

    final client = _vlmClient;
    if (client == null) {
      await _runDemoAiGeneration(
        targetGroup: targetGroup,
        target: target,
        targetPlatform: targetPlatform,
        token: token,
        delay: delay,
      );
      return;
    }

    try {
      final ordered = orderedPhotosOf(targetGroup);
      final selectedFrames = VlmFrameSelector.select(targetGroup, ordered);
      final preparedImages = <List<int>>[];

      if (selectedFrames.isNotEmpty) {
        _aiStage = AiGenerationStage.preparingImages;
        _aiPrepDone = 0;
        _aiPrepTotal = selectedFrames.length;
        notifyListeners();

        for (final frame in selectedFrames) {
          if (token.isCancelled || _disposed) break;
          final bytes = await _prepareVlmFrameBytes(frame);
          if (token.isCancelled || _disposed) break;
          preparedImages.add(bytes);
          _aiPrepDone++;
          notifyListeners();
        }
      }

      if (_disposed) return;
      if (token.isCancelled) {
        _emitNotice(StudioNoticeKind.aiCancelled);
        return;
      }

      _aiStage = AiGenerationStage.generating;
      _emitNotice(
        StudioNoticeKind.aiGenerating,
        arg1: _aiActiveModel,
        stylePreset: targetGroup.stylePreset,
      );
      notifyListeners();

      final promptBoards = (_isDemoDataOnly || _hasRealCachedBoards)
          ? _boards
          : const <PinterestBoard>[];
      final request = VlmGenerationRequest(
        group: targetGroup,
        images: preparedImages,
        localeCode: _settings.localeCode,
        exif: <ExifSummary>[for (final frame in selectedFrames) frame.exif],
        boards: promptBoards,
        target: target,
        targetPlatform: targetPlatform,
        totalMediaCount: ordered.length,
      );
      final result = await client.generateDrafts(request, token);
      if (_disposed) return;
      if (token.isCancelled) {
        _emitNotice(StudioNoticeKind.aiCancelled);
        return;
      }

      _applyGeneratedDrafts(
        snapshot: targetGroup,
        incomingDrafts: result.drafts,
        target: target,
        targetPlatform: targetPlatform,
      );
    } on VlmException catch (error) {
      if (_disposed) return;
      if (error.isCancelled || token.isCancelled) {
        _emitNotice(StudioNoticeKind.aiCancelled);
      } else {
        _aiErrorMessage = error.messageSafe;
        _emitNotice(StudioNoticeKind.aiFailed, arg1: error.messageSafe);
      }
    } catch (_) {
      if (_disposed) return;
      if (token.isCancelled) {
        _emitNotice(StudioNoticeKind.aiCancelled);
      } else {
        const safeMessage = 'AI generation failed';
        _aiErrorMessage = safeMessage;
        _emitNotice(StudioNoticeKind.aiFailed, arg1: safeMessage);
      }
    } finally {
      _aiStage = AiGenerationStage.idle;
      _aiCancelToken = null;
      _aiActiveModel = '';
      _aiActiveGroupId = '';
      _aiActiveGroupTitle = '';
      _aiPrepDone = 0;
      _aiPrepTotal = 0;
      notifyListeners();
    }
  }

  Future<List<int>> _prepareVlmFrameBytes(MediaItem frame) async {
    final sourceExists = File(frame.sourcePath).existsSync();
    final core = _mediaCore;
    if (!sourceExists &&
        frame.artAssetPath != null &&
        _demoAssetLoader != null) {
      try {
        final assetBytes = await _demoAssetLoader(frame.artAssetPath!);
        if (assetBytes != null && assetBytes.isNotEmpty) {
          if (core != null && core.isNativeAvailable) {
            final tempDir = await Directory.systemTemp.createTemp(
              'finepost_demo_vlm_',
            );
            try {
              final tempFile = File(
                p.join(tempDir.path, p.basename(frame.artAssetPath!)),
              );
              await tempFile.writeAsBytes(assetBytes, flush: true);
              final resized = await core.prepareVlmImage(
                tempFile.path,
                maxEdge: 768,
                jpegQuality: 82,
              );
              if (resized.isNotEmpty) return resized;
            } finally {
              await tempDir.delete(recursive: true);
            }
          }
          return assetBytes;
        }
      } catch (_) {
        // Fall through to error handling below.
      }
    }
    if (core == null || !core.isNativeAvailable) {
      throw const VlmException(
        VlmErrorCode.imagePrepFailed,
        'Native media core is unavailable to prepare photos for AI',
      );
    }
    try {
      final bytes = await core.prepareVlmImage(
        frame.sourcePath,
        maxEdge: 768,
        jpegQuality: 82,
      );
      if (bytes.isEmpty) {
        throw VlmException(
          VlmErrorCode.imagePrepFailed,
          'Could not prepare "${frame.fileName}" for AI',
        );
      }
      return bytes;
    } on VlmException {
      rethrow;
    } catch (_) {
      throw VlmException(
        VlmErrorCode.imagePrepFailed,
        'Could not prepare "${frame.fileName}" for AI',
      );
    }
  }

  Future<void> _runDemoAiGeneration({
    required PostGroup targetGroup,
    required VlmGenerationTarget target,
    required PlatformKind? targetPlatform,
    required CancelToken token,
    required Duration? delay,
  }) async {
    _aiStage = AiGenerationStage.generating;
    _emitNotice(
      StudioNoticeKind.aiGenerating,
      arg1: _settings.aiModel,
      stylePreset: targetGroup.stylePreset,
    );
    notifyListeners();

    try {
      final effectiveDelay = delay ?? defaultAiDelay;
      if (effectiveDelay > Duration.zero) {
        await Future.any<void>([
          Future<void>.delayed(effectiveDelay),
          token.onCancel,
        ]);
      }
      if (_disposed) return;
      if (token.isCancelled) {
        _emitNotice(StudioNoticeKind.aiCancelled);
        return;
      }

      final currentIdx = _groups.indexWhere((g) => g.id == targetGroup.id);
      if (currentIdx == -1) return;
      final current = _groups[currentIdx];
      final leadPhoto = coverPhotoOf(current);
      final exifNote =
          current.includeExifInAi && leadPhoto?.exif.cameraModel != null
          ? ' (${leadPhoto!.exif.cameraModel})'
          : '';
      final cleanHint = current.contextHint.trim().replaceAll(
        RegExp(r'\.$'),
        '',
      );
      final hintPart = cleanHint.isNotEmpty ? ' — $cleanHint' : '';
      final styleLabel = _presetEnglishName(current.stylePreset);
      final origPart = current.tgAttachOriginals && current.mediaIds.isNotEmpty
          ? ' Originals attached below in comments.'
          : '';
      final rawSeed = current.paletteSeed ?? 'studio';
      final seedTag = rawSeed.startsWith('#') ? 'studio' : rawSeed;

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
            boardId: boards.first.id,
          );

      final demoDrafts = <PlatformKind, PlatformDraft>{};
      if (target == VlmGenerationTarget.allPlatforms ||
          (target == VlmGenerationTarget.singlePlatform &&
              targetPlatform == PlatformKind.telegram)) {
        demoDrafts[PlatformKind.telegram] = tgDraft.copyWith(
          caption: '[$styleLabel] ${current.title}$hintPart.$exifNote$origPart',
        );
      }
      if (current.mediaIds.isNotEmpty) {
        if (target == VlmGenerationTarget.allPlatforms ||
            (target == VlmGenerationTarget.singlePlatform &&
                targetPlatform == PlatformKind.instagram) ||
            (target == VlmGenerationTarget.hashtagsOnly &&
                (targetPlatform == null ||
                    targetPlatform == PlatformKind.instagram))) {
          demoDrafts[PlatformKind.instagram] = igDraft.copyWith(
            caption: target == VlmGenerationTarget.hashtagsOnly
                ? igDraft.caption
                : '${current.title}: quiet textures and natural color$hintPart. Swipe through the full set.',
            hashtags: <String>[
              '#finepost',
              '#${seedTag}tones',
              '#editorialphoto',
              '#35mmframe',
              '#colorgrade',
            ],
          );
        }
        if (target == VlmGenerationTarget.allPlatforms ||
            (target == VlmGenerationTarget.singlePlatform &&
                targetPlatform == PlatformKind.pinterest) ||
            (target == VlmGenerationTarget.hashtagsOnly &&
                (targetPlatform == null ||
                    targetPlatform == PlatformKind.pinterest))) {
          demoDrafts[PlatformKind.pinterest] = pinDraft.copyWith(
            title: target == VlmGenerationTarget.hashtagsOnly
                ? pinDraft.title
                : '${current.title} — Editorial Photo Series',
            caption: target == VlmGenerationTarget.hashtagsOnly
                ? pinDraft.caption
                : 'Curated ${styleLabel.toLowerCase()} photography set: ${current.title.toLowerCase()}$hintPart.',
            hashtags: <String>[
              '#${seedTag}aesthetic',
              '#fineartphoto',
              '#editorialset',
            ],
          );
        }
      }

      _applyGeneratedDrafts(
        snapshot: targetGroup,
        incomingDrafts: demoDrafts,
        target: target,
        targetPlatform: targetPlatform,
      );
    } finally {
      _aiStage = AiGenerationStage.idle;
      _aiCancelToken = null;
      _aiActiveModel = '';
      _aiActiveGroupId = '';
      _aiActiveGroupTitle = '';
      notifyListeners();
    }
  }

  void _applyGeneratedDrafts({
    required PostGroup snapshot,
    required Map<PlatformKind, PlatformDraft> incomingDrafts,
    required VlmGenerationTarget target,
    required PlatformKind? targetPlatform,
  }) {
    final idx = _groups.indexWhere((g) => g.id == snapshot.id);
    if (idx == -1) return;
    final current = _groups[idx];
    // Discard stale results if photos in this group changed while AI ran.
    if (!listEquals(current.mediaIds, snapshot.mediaIds)) return;

    final merged = <PlatformKind, PlatformDraft>{...current.drafts};
    var changedAny = false;
    for (final entry in incomingDrafts.entries) {
      final platform = entry.key;
      final incoming = entry.value;
      final existing =
          current.drafts[platform] ??
          PlatformDraft(
            platform: platform,
            enabled: PlatformRules.isPlatformEligible(
              platform,
              hasMedia: current.mediaIds.isNotEmpty,
            ),
            boardId: platform == PlatformKind.pinterest
                ? boards.first.id
                : null,
          );
      final original =
          snapshot.drafts[platform] ?? PlatformDraft(platform: platform);

      // Preserve any field manually edited by the user while AI was running.
      final nextCaption =
          target != VlmGenerationTarget.hashtagsOnly &&
              existing.caption == original.caption
          ? incoming.caption
          : existing.caption;
      final nextTitle =
          target != VlmGenerationTarget.hashtagsOnly &&
              platform == PlatformKind.pinterest &&
              existing.title == original.title
          ? incoming.title
          : existing.title;
      final nextHashtags =
          platform != PlatformKind.telegram &&
              listEquals(existing.hashtags, original.hashtags)
          ? incoming.hashtags
          : existing.hashtags;
      final nextBoardId =
          target != VlmGenerationTarget.hashtagsOnly &&
              platform == PlatformKind.pinterest &&
              existing.boardId == original.boardId
          ? (incoming.boardId ?? existing.boardId)
          : existing.boardId;

      final nextDraft = existing.copyWith(
        caption: nextCaption,
        title: nextTitle,
        hashtags: nextHashtags,
        boardId: nextBoardId,
      );
      if (nextDraft != existing) {
        merged[platform] = nextDraft;
        changedAny = true;
      }
    }

    if (!changedAny) return;
    _replaceGroup(current.copyWith(drafts: merged));
    switch (target) {
      case VlmGenerationTarget.allPlatforms:
        _emitNotice(StudioNoticeKind.aiUpdated);
      case VlmGenerationTarget.singlePlatform:
        _emitNotice(
          StudioNoticeKind.aiPlatformUpdated,
          platform: targetPlatform,
        );
      case VlmGenerationTarget.hashtagsOnly:
        _emitNotice(
          StudioNoticeKind.aiHashtagsUpdated,
          platform: targetPlatform ?? PlatformKind.instagram,
        );
    }
  }

  // --- Publishing with PublishStateMachine & Partial Retry ---

  Future<bool> duplicateHistoryRunToStudio(String runId) =>
      _duplicateHistoryRunToStudio(runId);

  Future<void> retryHistoryRun(String runId) => _retryHistoryRun(runId);

  Future<void> publishActiveGroup({
    bool retryFailedOnly = false,
    Duration? delay,
  }) async {
    if (_disposed) return;
    final group = activeGroup;
    if (isPublishingGroup(group.id)) return;
    final eligible = PublishStateMachine.eligibleTargets(group);
    if (eligible.isEmpty) {
      _emitNotice(StudioNoticeKind.noTargets);
      notifyListeners();
      return;
    }

    final rawExistingRun = _publishRuns[group.id];
    // Never treat synthetic Stage 1-4 demo IDs as live confirmed posts.
    final existingRun =
        _publishEngine != null &&
            rawExistingRun != null &&
            _isDemoSyntheticRun(rawExistingRun)
        ? null
        : rawExistingRun;
    if (retryFailedOnly && existingRun == null) {
      _emitNotice(StudioNoticeKind.noPending);
      notifyListeners();
      return;
    }
    if (existingRun != null &&
        existingRun.overallStatus == PublishRunStatus.inProgress) {
      return;
    }

    final now = DateTime.now();
    PublishRun run;
    if (existingRun != null) {
      run = PublishStateMachine.planRetryFailed(existingRun, group, now: now);
      if (!retryFailedOnly) {
        final initial = PublishStateMachine.planInitialRun(
          group,
          runId: run.id,
          now: now,
        );
        final additions = Map.of(initial.targets)
          ..removeWhere((p, _) => run.targets.containsKey(p));
        if (additions.isNotEmpty) {
          run = run.copyWith(
            targets: {...run.targets, ...additions},
            tgAttachOriginals: additions.containsKey(PlatformKind.telegram)
                ? initial.tgAttachOriginals
                : run.tgAttachOriginals,
            completedAt: null,
          );
        }
      }
      if (identical(run, existingRun)) {
        _emitNotice(StudioNoticeKind.noPending);
        notifyListeners();
        return;
      }
    } else {
      final random = Random.secure();
      final suffix = List.generate(
        8,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      run = PublishStateMachine.planInitialRun(
        group,
        runId: 'run_${now.toUtc().microsecondsSinceEpoch}_$suffix',
        now: now,
      );
    }

    final token = CancelToken();
    final done = Completer<void>();
    _publishing.add(done.future);
    final instagramGeneration = secretGeneration(
      ConnectionServiceKind.instagram,
    );
    _publishCancelTokens[group.id] = token;
    notifyListeners();
    try {
      final prepared = await _prepareHistory(group, run, existingRun);
      if (prepared == null || _disposed) return;
      final (planned, frozen, photos) = prepared;
      final engine = _publishEngine;
      if (engine != null) {
        await _publishWithEngine(
          engine,
          frozen,
          planned,
          photos,
          token,
          instagramGeneration,
        );
      } else {
        await _publishDemo(
          frozen,
          planned,
          photos,
          retryFailedOnly,
          delay,
          token,
        );
      }
    } finally {
      _publishCancelTokens.remove(group.id);
      _publishing.remove(done.future);
      done.complete();
      notifyListeners();
    }
  }

  Future<void> _publishDemo(
    PostGroup group,
    PublishRun run,
    List<MediaItem> photos,
    bool retryFailedOnly,
    Duration? delay,
    CancelToken token,
  ) async {
    final now = DateTime.now();
    // Demo-only publish path (used when no PublishEngine is wired in tests).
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
      if (token.isCancelled) {
        run = PublishStateMachine.applyTargetTransition(
          run,
          currentTarget.copyWith(
            status: PublishTargetStatus.failed,
            errorCode: 'cancelled',
          ),
          now: finishTime,
        );
      } else if (platform == PlatformKind.instagram &&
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
    historyController.upsertRun(run);
    _enqueuePersist(() => _repository!.savePublishRun(run));
    _recordPublishedHashes(group, run, activePlatforms, photos);

    final anyFailed = run.targets.values.any((t) => t.status.canRetry);
    _emitNotice(
      token.isCancelled
          ? StudioNoticeKind.publishCancelled
          : anyFailed
          ? StudioNoticeKind.publishPartial
          : StudioNoticeKind.publishSuccess,
    );
    notifyListeners();
  }

  Future<void> _publishWithEngine(
    PublishEngine engine,
    PostGroup group,
    PublishRun plannedRun,
    List<MediaItem> photos,
    CancelToken token,
    int instagramGeneration,
  ) async {
    final activePlatforms = <PlatformKind>[
      for (final entry in plannedRun.targets.entries)
        if (entry.value.status == PublishTargetStatus.queued) entry.key,
    ];
    if (activePlatforms.isEmpty) {
      _emitNotice(StudioNoticeKind.noPending);
      notifyListeners();
      return;
    }

    final persistedIds = <PlatformKind, List<String>>{
      for (final entry in plannedRun.targets.entries)
        entry.key: entry.value.effectiveRemotePostIds,
    };
    notifyListeners();
    final finalRun = await engine.execute(
      run: plannedRun,
      group: group,
      mediaItems: photos,
      cancelToken: token,
      skipOversizedTelegramOriginals: _skipOversizedGroups.contains(group.id),
      onUpdate: (updatedRun) {
        const ig = PlatformKind.instagram;
        final wasPublishing =
            _publishRuns[group.id]?.targets[ig]?.status.isInFlight;
        _publishRuns[group.id] = updatedRun;
        if (wasPublishing == true &&
            updatedRun.targets[ig]?.errorCode == 'ig_token_revoked') {
          markInstagramTokenRevoked(expectedGeneration: instagramGeneration);
        }
        historyController.upsertRun(updatedRun);
        // Immediately persist confirmed remotePostId to SQLite so even an
        // unexpected exit mid-comment never causes duplicate posts on retry.
        var shouldPersist = false;
        for (final entry in updatedRun.targets.entries) {
          final ids = entry.value.effectiveRemotePostIds;
          if (ids.isNotEmpty && !listEquals(persistedIds[entry.key], ids)) {
            persistedIds[entry.key] = ids;
            shouldPersist = true;
          }
        }
        if (shouldPersist) {
          _enqueuePersist(() => _repository!.savePublishRun(updatedRun));
        }
        notifyListeners();
      },
    );

    _publishRuns[group.id] = finalRun;
    historyController.upsertRun(finalRun);
    _enqueuePersist(() => _repository!.savePublishRun(finalRun));
    _recordPublishedHashes(group, finalRun, activePlatforms, photos);
    if (_disposed) return;

    final anyRetryable = finalRun.targets.values.any((t) => t.status.canRetry);
    final anySucceeded = finalRun.targets.values.any(
      (t) =>
          t.status == PublishTargetStatus.published ||
          t.status == PublishTargetStatus.partialFailed,
    );
    if (token.isCancelled && !anySucceeded) {
      _emitNotice(StudioNoticeKind.publishCancelled);
    } else if (!anyRetryable) {
      _emitNotice(StudioNoticeKind.publishSuccess);
    } else if (anySucceeded) {
      _emitNotice(StudioNoticeKind.publishPartial);
    } else {
      _emitNotice(StudioNoticeKind.publishFailed);
    }
  }

  // --- Appearance & Settings ---

  void setCanvasMode(CanvasModePreference mode) {
    if (_settings.canvasMode == mode) return;
    _settings = _settings.copyWith(canvasMode: mode);
    _persistSettings();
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

  void _updateSettings(AppSettings next, [ConnectionServiceKind? service]) {
    if (next == _settings) return;
    // Reject pasted credentials before a URL or model ID reaches state or notices.
    for (final url in [next.aiBaseUrl, next.r2PublicBaseUrl]) {
      final uri = Uri.tryParse(url);
      if (uri == null ||
          uri.userInfo.isNotEmpty ||
          uri.hasQuery ||
          uri.hasFragment) {
        _persistenceError();
        return;
      }
    }
    for (final value in [
      next.aiBaseUrl,
      next.aiModel,
      next.telegramChannelId,
      next.telegramDiscussionGroupId,
      next.instagramUserId,
      next.instagramAppId,
      next.r2AccountId,
      next.r2BucketName,
      next.r2PublicBaseUrl,
      next.cloudflaredBinaryPath,
      next.pinterestAppId,
    ]) {
      if (SecretSanitizer.redact(value) != value) {
        _persistenceError();
        return;
      }
    }
    _settings = next;
    if (service != null) _invalidateConnection(service);
    _persistSettings();
    notifyListeners();
  }

  void setBrightness(AppBrightnessPreference brightness) =>
      _updateSettings(_settings.copyWith(brightness: brightness));

  void setLocaleCode(String code) {
    if (code == 'en' || code == 'ru') {
      _updateSettings(_settings.copyWith(localeCode: code));
    }
  }

  void setDefaultStripGps(bool value) =>
      _updateSettings(_settings.copyWith(defaultStripGps: value));

  void setDefaultIncludeExifInAi(bool value) =>
      _updateSettings(_settings.copyWith(defaultIncludeExifInAi: value));

  void setDefaultTgAttachOriginals(bool value) =>
      _updateSettings(_settings.copyWith(defaultTgAttachOriginals: value));

  void setPinterestDefaultAllPhotos(bool value) =>
      _updateSettings(_settings.copyWith(pinterestDefaultAllPhotos: value));

  void setAiBaseUrl(String url) => _updateSettings(
    _settings.copyWith(aiBaseUrl: url),
    ConnectionServiceKind.ai,
  );

  void setAiModel(String model) {
    final id = model.trim();
    if (id.isNotEmpty && id != _settings.aiModel) {
      _aiCancelToken?.cancel();
      _aiErrorMessage = null;
      _updateSettings(_settings.copyWith(aiModel: id));
    }
  }

  void setTelegramConfig({String? channelId, String? discussionGroupId}) =>
      _updateSettings(
        _settings.copyWith(
          telegramChannelId: channelId,
          telegramDiscussionGroupId: discussionGroupId,
        ),
        ConnectionServiceKind.telegram,
      );

  void setInstagramConfig({
    String? userId,
    String? appId,
    InstagramAuthMode? authMode,
  }) {
    const service = ConnectionServiceKind.instagram;
    final mode = authMode ?? _settings.instagramAuthMode;
    final modeChanged = mode != _settings.instagramAuthMode;
    var id = (userId ?? _settings.instagramUserId).trim();
    if (mode == InstagramAuthMode.facebookBusinessSystemUser &&
        id.isNotEmpty &&
        !RegExp(r'^\d+$').hasMatch(id)) {
      if (!modeChanged || userId != null) {
        notifyListeners(); // Restore the last valid ID in the text field.
        return;
      }
      id = '';
    }
    if (modeChanged || id != _settings.instagramUserId.trim()) {
      _secretGenerations[service] = secretGeneration(service) + 1;
    }
    _updateSettings(
      _settings.copyWith(
        instagramUserId: id,
        instagramAppId: appId,
        instagramAuthMode: mode,
        instagramSessionExpiresAt:
            modeChanged &&
                authMode == InstagramAuthMode.facebookBusinessSystemUser
            ? ''
            : null,
      ),
      service,
    );
  }

  void setStagingProvider(StagingProviderKind provider) => _updateSettings(
    _settings.copyWith(stagingProvider: provider),
    ConnectionServiceKind.staging,
  );

  void setR2Config({
    String? accountId,
    String? bucketName,
    String? publicBaseUrl,
  }) => _updateSettings(
    _settings.copyWith(
      r2AccountId: accountId,
      r2BucketName: bucketName,
      r2PublicBaseUrl: publicBaseUrl,
    ),
    ConnectionServiceKind.staging,
  );

  void setCloudflaredBinaryPath(String path) => _updateSettings(
    _settings.copyWith(cloudflaredBinaryPath: path),
    ConnectionServiceKind.staging,
  );

  void setPinterestConfig({String? appId, bool? standardAccess}) {
    final tierChanged =
        standardAccess != null &&
        standardAccess != _settings.pinterestStandardAccess;
    _updateSettings(
      _settings.copyWith(
        pinterestAppId: appId,
        pinterestStandardAccess: standardAccess,
      ),
      ConnectionServiceKind.pinterest,
    );
    if (tierChanged) {
      _resetPinterestBoards();
      notifyListeners();
    }
  }

  void _resetPinterestBoards() {
    _boardSyncCancelToken?.cancel();
    _hasRealCachedBoards = false;
    _boards = _isDemoDataOnly ? defaultBoards : const <PinterestBoard>[];
    _enqueuePersist(() => _repository!.saveCachedBoards(const []));
  }

  void _invalidateConnection(ConnectionServiceKind service) {
    _connectionResults.remove(service);
    if (_testingServices.contains(service)) _invalidatedTests.add(service);
    if (service == ConnectionServiceKind.ai) {
      _aiCancelToken?.cancel();
      _discoveredAiModels = const [];
      _aiErrorMessage = null;
    }
  }

  Future<bool> saveSecret(String key, String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return false;
    return _changeSecret(key, trimmed);
  }

  Future<bool> clearSecret(String key) => _changeSecret(key, null);

  Future<bool> _changeSecret(String key, String? value) =>
      _serializeVault(() => _writeSecret(key, value));

  Future<bool> _writeSecret(String key, String? value) async {
    final service = switch (key) {
      SecretKeys.aiApiKey => ConnectionServiceKind.ai,
      SecretKeys.telegramBotToken => ConnectionServiceKind.telegram,
      SecretKeys.instagramAccessToken ||
      SecretKeys.instagramSystemUserAccessToken ||
      SecretKeys.instagramAppSecret => ConnectionServiceKind.instagram,
      SecretKeys.r2AccessKeyId ||
      SecretKeys.r2SecretAccessKey => ConnectionServiceKind.staging,
      SecretKeys.pinterestAppSecret ||
      SecretKeys.pinterestAccessToken ||
      SecretKeys.pinterestRefreshToken => ConnectionServiceKind.pinterest,
      _ => null,
    };
    if (service == null || _disposed) return false;
    final vault = _secretVault;
    if (vault == null) {
      _persistenceError();
      return false;
    }
    try {
      if (value == null) {
        await vault.delete(key);
        _savedSecretKeys.remove(key);
      } else {
        await vault.write(key, value);
        _savedSecretKeys.add(key);
      }
    } catch (_) {
      _persistenceError();
      return false;
    }
    _secretGenerations[service] = secretGeneration(service) + 1;
    if (key == SecretKeys.instagramAccessToken) {
      final nextExpiry =
          value == null ||
              _settings.instagramAuthMode != InstagramAuthMode.instagramLogin
          ? ''
          : DateTime.now()
                .toUtc()
                .add(const Duration(days: 55))
                .toIso8601String();
      if (nextExpiry != _settings.instagramSessionExpiresAt) {
        _settings = _settings.copyWith(instagramSessionExpiresAt: nextExpiry);
        _persistSettings();
      }
    } else if (key == SecretKeys.pinterestAccessToken ||
        key == SecretKeys.pinterestRefreshToken) {
      if (_settings.pinterestSessionExpiresAt.isNotEmpty) {
        _settings = _settings.copyWith(pinterestSessionExpiresAt: '');
        _persistSettings();
      }
      _resetPinterestBoards();
    }
    _invalidateConnection(service);
    _emitNotice(
      value == null
          ? StudioNoticeKind.secretCleared
          : StudioNoticeKind.secretSaved,
    );
    notifyListeners();
    return true;
  }

  Future<String> _secret(String key) async =>
      await _secretVault?.read(key) ?? '';

  Future<ConnectionCheckResult> testAiConnection() => _testConnection(
    ConnectionServiceKind.ai,
    (tester, settings) async => tester.testAi(
      baseUrl: settings.aiBaseUrl,
      apiKey: await _secretVault?.read(SecretKeys.aiApiKey),
    ),
  );

  Future<ConnectionCheckResult> testTelegramConnection() => _testConnection(
    ConnectionServiceKind.telegram,
    (tester, settings) async => tester.testTelegram(
      botToken: await _secret(SecretKeys.telegramBotToken),
      channelId: settings.telegramChannelId,
    ),
  );

  void markInstagramTokenRevoked({required int expectedGeneration}) {
    const service = ConnectionServiceKind.instagram;
    if (_disposed || secretGeneration(service) != expectedGeneration) return;
    _invalidateConnection(service);
    _connectionResults[service] = ConnectionCheckResult(
      ok: false,
      messageSafe: 'Instagram token expired or revoked',
      metadata: const {'code': 'ig_token_revoked'},
    );
    notifyListeners();
  }

  Future<ConnectionCheckResult> testInstagramConnection() => _testConnection(
    ConnectionServiceKind.instagram,
    (tester, settings) async {
      const service = ConnectionServiceKind.instagram;
      final generation = secretGeneration(service);
      final mode = settings.instagramAuthMode;
      final token = await _secret(SecretKeys.instagramTokenFor(mode));
      if (_disposed ||
          secretGeneration(service) != generation ||
          _settings.instagramAuthMode != mode) {
        return ConnectionCheckResult(ok: false, messageSafe: '');
      }
      return tester.testInstagram(
        accessToken: token,
        userId: settings.instagramUserId,
        authMode: mode,
      );
    },
  );

  Future<ConnectionCheckResult> testStagingConnection() => _testConnection(
    ConnectionServiceKind.staging,
    (tester, settings) async => switch (settings.stagingProvider) {
      StagingProviderKind.cloudflaredTunnel => tester.testCloudflared(
        binaryPath: settings.cloudflaredBinaryPath,
      ),
      StagingProviderKind.cloudflareR2 => tester.testR2(
        accountId: settings.r2AccountId,
        bucketName: settings.r2BucketName,
        publicBaseUrl: settings.r2PublicBaseUrl,
        accessKeyId: await _secret(SecretKeys.r2AccessKeyId),
        secretAccessKey: await _secret(SecretKeys.r2SecretAccessKey),
      ),
    },
  );

  Future<ConnectionCheckResult> testPinterestConnection() => _testConnection(
    ConnectionServiceKind.pinterest,
    (tester, settings) async => tester.testPinterest(
      appId: settings.pinterestAppId,
      standardAccess: settings.pinterestStandardAccess,
      accessToken: await _secret(SecretKeys.pinterestAccessToken),
      appSecret: await _secret(SecretKeys.pinterestAppSecret),
    ),
  );

  Future<ConnectionCheckResult> _testConnection(
    ConnectionServiceKind service,
    Future<ConnectionCheckResult> Function(ServiceConnectionTester, AppSettings)
    probe,
  ) async {
    final failure = ConnectionCheckResult(ok: false, messageSafe: '');
    if (_disposed || !_testingServices.add(service)) return failure;
    _connectionResults.remove(service);
    notifyListeners();
    final tester = _connectionTester;
    final startGen = secretGeneration(service);
    ConnectionCheckResult result;
    try {
      result = tester == null ? failure : await probe(tester, _settings);
    } catch (_) {
      // Exceptions can contain authorization headers, arguments or full URLs.
      result = failure;
    }
    _testingServices.remove(service);
    if (_disposed) return result;
    if (_invalidatedTests.remove(service) ||
        secretGeneration(service) != startGen) {
      notifyListeners();
      return failure;
    }
    _connectionResults[service] = result;
    if (service == ConnectionServiceKind.ai) {
      _discoveredAiModels = result.ok ? result.discoveredModels : const [];
    }
    if (result.ok) {
      var next = _settings;
      if (service == ConnectionServiceKind.telegram) {
        next = _settings.copyWith(
          telegramDiscussionGroupId: result.metadata['discussionGroupId'],
        );
      } else if (service == ConnectionServiceKind.instagram &&
          _settings.instagramAuthMode == InstagramAuthMode.instagramLogin) {
        final discovered = result.metadata['instagramUserId']?.trim() ?? '';
        if (discovered.isNotEmpty &&
            discovered != _settings.instagramUserId.trim()) {
          _secretGenerations[service] = startGen + 1;
          next = _settings.copyWith(instagramUserId: discovered);
        }
      }
      if (next != _settings) {
        _settings = next;
        _persistSettings();
      }
      if (service == ConnectionServiceKind.pinterest &&
          result.metadata['mode'] != 'app_only' &&
          _pinterestBoardCatalog != null) {
        unawaited(syncPinterestBoards(silent: true));
      }
    }
    _emitNotice(
      result.ok
          ? StudioNoticeKind.connectionOk
          : StudioNoticeKind.connectionFailed,
    );
    notifyListeners();
    return result;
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
    PlatformKind? platform,
  }) {
    _latestNotice = StudioNotice(
      seq: ++_noticeSeq,
      kind: kind,
      arg1: arg1,
      arg2: arg2,
      stylePreset: stylePreset,
      platform: platform,
    );
  }

  void _replaceGroup(PostGroup updated, {bool mediaChanged = false}) {
    final index = _groups.indexWhere((g) => g.id == updated.id);
    if (index == -1) return;
    final next = List<PostGroup>.of(_groups);
    next[index] = updated;
    _groups = next;
    _rememberTemplate(updated);
    if (mediaChanged) {
      _persistWorkspaceSnapshot();
    } else {
      _persistGroup(updated);
    }
  }

  void _rememberTemplate(PostGroup group) {
    if (group.mediaIds.isNotEmpty) {
      _templatesByLeadMedia[group.mediaIds.first] = group;
    }
  }

  PublishHistoryEntry _historyEntry(PublishRun run) {
    final errors = <String>[
      for (final target in run.targets.values)
        if (target.status.canRetry &&
            (target.errorMessageSafe?.trim().isNotEmpty ?? false))
          target.errorMessageSafe!.trim(),
    ];
    return PublishHistoryEntry(
      id: run.id,
      title: run.groupTitle,
      photoCount: run.photoCount,
      dateLabel: run.createdAt.toLocal().toString().substring(0, 16),
      targets: run.targets.map((key, target) => MapEntry(key, target.status)),
      tgAttachOriginals: run.tgAttachOriginals,
      isWarning: run.targets.values.any((t) => t.status.canRetry),
      errorSummary: errors.isEmpty ? null : errors.join(' · '),
    );
  }

  void _recordPublishedHashes(
    PostGroup group,
    PublishRun run,
    List<PlatformKind> active,
    List<MediaItem> ordered,
  ) {
    final records = <PublishedHashRecord>[];
    final cover =
        ordered.where((item) => item.id == group.coverMediaId).firstOrNull ??
        ordered.firstOrNull;
    for (final platform in active) {
      final target = run.targets[platform]!;
      final confirmedPost =
          target.status == PublishTargetStatus.published ||
          (target.status == PublishTargetStatus.partialFailed &&
              (target.remotePostId?.isNotEmpty ?? false));
      if (!confirmedPost) continue;
      if (platform == PlatformKind.pinterest && target.isSandboxTier) {
        // Keep Pinterest Trial sandbox pins out of production duplicate guard.
        continue;
      }
      final Iterable<MediaItem> publishedItems;
      if (platform == PlatformKind.pinterest) {
        final pinDraft = group.drafts[PlatformKind.pinterest];
        if (pinDraft?.pinterestAllPhotos == true) {
          final confirmedCount = target.effectiveRemotePostIds.length;
          publishedItems = target.status == PublishTargetStatus.published
              ? ordered
              : ordered.take(confirmedCount);
        } else {
          publishedItems = cover == null
              ? const <MediaItem>[]
              : <MediaItem>[cover];
        }
      } else {
        publishedItems = ordered;
      }
      for (final item in publishedItems) {
        if ((item.sha256 ?? '').isEmpty && (item.pHash ?? '').isEmpty) continue;
        records.add(
          PublishedHashRecord(
            sha256: item.sha256,
            pHash: item.pHash,
            label: run.groupTitle,
            platform: platform,
            publishedAt: target.updatedAt,
            remoteUrl: target.remoteUrl,
          ),
        );
      }
    }
    if (records.isEmpty) return;
    _publishedHashes.addAll(records);
    _enqueuePersist(() => _repository!.savePublishedHashes(records));
  }

  static final RegExp _demoSyntheticIdPattern = RegExp(
    r'^(tg|ig|pin)_.*_run_\d+(?:_[a-f0-9]{16})?(?:_a\d+)?$',
  );

  static bool _isDemoSyntheticRun(PublishRun run) => run.targets.values.any(
    (t) =>
        t.remotePostId != null &&
        _demoSyntheticIdPattern.hasMatch(t.remotePostId!),
  );

  static PublishRun _recoverInterruptedRun(
    PublishRun run, {
    required DateTime now,
  }) {
    if (!run.targets.values.any((t) => t.status.isInFlight)) return run;
    var recovered = run;
    for (final entry in run.targets.entries) {
      final target = entry.value;
      if (!target.status.isInFlight) continue;
      final confirmed = target.remotePostId != null;
      recovered = PublishStateMachine.applyTargetTransition(
        recovered,
        target.copyWith(
          status: confirmed
              ? PublishTargetStatus.partialFailed
              : PublishTargetStatus.failed,
          commentStatus: target.commentStatus == CommentDeliveryStatus.pending
              ? CommentDeliveryStatus.failed
              : target.commentStatus,
          detail: null,
          errorCode: 'interrupted',
          errorMessageSafe: confirmed
              ? 'Interrupted on previous session — retry post-actions only'
              : 'Interrupted on previous session — check platform before retrying',
        ),
        now: now,
      );
    }
    return recovered;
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

  Map<PlatformKind, PlatformDraft> _defaultPhotoDrafts({
    bool pinterestAllPhotos = false,
  }) => <PlatformKind, PlatformDraft>{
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
      boardId: boards.first.id,
      pinterestAllPhotos: pinterestAllPhotos,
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
    historyController.dispose();
    _aiCancelToken?.cancel();
    _importCancelToken?.cancel();
    _siglipDownloadCancelToken?.cancel();
    _boardSyncCancelToken?.cancel();
    for (final token in _publishCancelTokens.values) {
      token.cancel();
    }
    _publishCancelTokens.clear();
    super.dispose();
  }
}
