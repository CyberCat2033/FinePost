import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:finepost_ai_client/finepost_ai_client.dart'
    show VlmVideoContext;
import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:path/path.dart' as p;

import '../../l10n/app_localizations.dart';
import 'history_controller.dart';
import 'schedule_controller.dart';

part 'studio_ai_credentials.dart';
part 'studio_history.dart';
part 'studio_media_tools.dart';
part 'studio_video_tools.dart';

enum AppSection { studio, schedule, history, settings }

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
  allCulled,
  invalidWatermark,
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
  videoUnavailable,
  videoEditFailed,
  videoBlocked,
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
  accountAdded,
  accountDeleted,
  telegramChannelAdded,
  telegramChannelDeleted,
  presetSaved,
  presetDeleted,
  presetApplied,
  presetDefaultChanged,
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
    this.targetDestinations = const <PlatformKind, String>{},
    required this.tgAttachOriginals,
    required this.isWarning,
    this.errorSummary,
  });

  final String id;
  final String title;
  final int photoCount;
  final String dateLabel;
  final Map<PlatformKind, PublishTargetStatus> targets;
  final Map<PlatformKind, String> targetDestinations;
  final bool tgAttachOriginals;
  final bool isWarning;
  final String? errorSummary;
}

/// Desktop Studio MVVM state backed strictly by `finepost_domain` models.
class StudioViewModel extends ChangeNotifier {
  StudioViewModel({
    AppSettings? initialSettings,
    MediaCoreClient? mediaCore,
    VideoMediaClient? videoMediaClient,
    VlmClient? vlmClient,
    PublishEngine? publishEngine,
    Map<PlatformKind, PlatformAnalyticsProvider>? analyticsProviders,
    PinterestBoardCatalog? pinterestBoardCatalog,
    Future<List<int>?> Function(String assetPath)? demoAssetLoader,
    String? thumbnailCacheDir,
    String? historyPreviewDir,
    String? scheduleLockPath,
    DateTime Function() scheduleClock = DateTime.now,
    ScheduleTimerFactory scheduleTimerFactory = Timer.new,
    List<PublishedHashRecord>? publishedHashes,
    WorkspaceRepository? repository,
    SecretVault? secretVault,
    Future<SecretVault> Function()? secretVaultFactory,
    ServiceConnectionTester? connectionTester,
    bool loadDemoData = true,
  }) : _settings = initialSettings ?? const AppSettings(),
       _mediaCore = mediaCore,
       _video = _VideoState(videoMediaClient),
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
      legacyAccount: legacyAccountFor,
      instagramGeneration: _instagramGeneration,
      onInstagramRevoked: markInstagramTokenRevoked,
      onRunChanged: _rememberRun,
      loadDemoData:
          loadDemoData && publishEngine == null && analyticsProviders == null,
    );
    scheduleController = ScheduleController(
      repository: repository,
      history: historyController,
      bindingFor: _scheduleBinding,
      photosOf: orderedPhotosOf,
      videoExport: () => settings.videoExport,
      pendingVideoEdits: _pendingVideoEdits,
      dispatchGroup: _dispatchGroup,
      boardsFor: boardsForAccount,
      mediaCore: mediaCore,
      historyPreviewDir: historyPreviewDir,
      dispatch: _dispatchScheduled,
      skipOversizedFor: skipOversizedTelegramOriginalsFor,
      now: scheduleClock,
      timerFactory: scheduleTimerFactory,
      lockPath: scheduleLockPath,
    );
    if (loadDemoData) {
      _isDemoDataOnly = true;
      _seedDemoData();
    } else {
      _selectedGroupId = '';
      _selectedPhotoId = null;
    }
  }

  static const defaultTelegramBotId = 'tg_default';
  static const defaultTelegramChannelId = 'tg_ch_default';
  static const defaultInstagramAccountId = 'ig_default';
  static const defaultPinterestAccountId = 'pin_default';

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
  _CullCache? _cullCache;
  WorkspaceRepository? _repository;
  SecretVault? _secretVault;
  final Future<SecretVault> Function()? _secretVaultFactory;
  final ServiceConnectionTester? _connectionTester;
  final _savedSecretKeys = <String>{};
  final _fingerprints = _SecretFingerprints();
  final _aiOrigins = <String, String?>{};
  static const _vaultReadTimeout = Duration(seconds: 8);
  int _aiProbeRevision = 0;
  bool _aiUrlInvalid = false;
  bool _aiModelInvalid = false;
  bool get aiUrlInvalid => _aiUrlInvalid;
  bool get aiModelInvalid => _aiModelInvalid;
  final _secretGenerations = <ConnectionServiceKind, int>{};
  final _testingServices = <ConnectionServiceKind>{};
  final _connectionResults = <ConnectionServiceKind, ConnectionCheckResult>{};
  final _invalidatedTests = <ConnectionServiceKind>{};
  List<String> _discoveredAiModels = const [];
  final _accounts = <String, PlatformAccount>{};
  final _channels = <String, TelegramChannel>{};
  final _presets = <String, AccountPreset>{};
  bool _demoAccounts = false;
  Map<String, String> _promotedIds = const {};
  final _accountGenerations = <String, int>{};
  final _testingAccounts = <String>{};
  final _accountResults = <String, ConnectionCheckResult>{};
  final _boardsByAccount = <String, List<PinterestBoard>>{};
  final _syncedPinterestAccounts = <String>{};
  final _syncingBoardAccounts = <String, CancelToken>{};
  final _boardSyncErrors = <String, String>{};
  bool _hydrated = false;
  Future<void>? _hydration;
  late Future<void> _persistTail = Future<void>.value();

  final MediaCoreClient? _mediaCore;
  final _VideoState _video;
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
  VlmErrorCode? _aiErrorCode;
  Duration? _aiRetryAfter;
  ({
    String groupId,
    String? cover,
    List<MediaItem> media,
    AiUsageMetrics? usage,
    String? brief,
  })?
  _lastGeneration;
  int _aiHybridStep = 0;
  int _aiHybridTotalSteps = 0;
  CancelToken? _aiCancelToken;
  bool _disposed = false;
  bool _isDemoDataOnly = false;

  bool _importInFlight = false;
  bool _applyingUpdate = false;
  bool _persistenceFailed = false;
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
  // A new platform can have a different frozen snapshot from its siblings.
  final _targetRuns = <String, Map<PlatformKind, PublishRun>>{};
  late final HistoryController historyController;
  late final ScheduleController scheduleController;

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
  String? get _activePinId =>
      resolvedAccountOf(activeGroup, PlatformKind.pinterest)?.id;
  bool get isSyncingBoards => isSyncingBoardsFor(_activePinId);
  String? get boardSyncError => _boardSyncErrors[_activePinId ?? ''];
  bool get hasRealCachedBoards => hasRealCachedBoardsFor(_activePinId);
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
      PlatformRules.findOversizedTelegramOriginals(keptPhotosOf(group));
  int telegramOriginalCount(
    PostGroup group, {
    PublishedPostSnapshot? snapshot,
  }) {
    final media =
        snapshot?.media.map((m) => mediaById(m.mediaId)).nonNulls ??
        keptPhotosOf(group);
    final skip =
        snapshot?.skipOversizedTelegramOriginals ??
        skipOversizedTelegramOriginalsFor(group.id);
    final skipped = skip
        ? PlatformRules.findOversizedTelegramOriginals(media).length
        : 0;
    return (snapshot?.media.length ?? media.length) - skipped;
  }

  bool get aiLoading => _aiStage != AiGenerationStage.idle;
  AiGenerationStage get aiStage => _aiStage;
  VlmGenerationTarget get aiActiveTarget => _aiActiveTarget;
  PlatformKind? get aiActivePlatform => _aiActivePlatform;
  String get aiActiveModel =>
      _aiActiveModel.isNotEmpty ? _aiActiveModel : activeAiRoute.activeModel;
  String get aiActiveGroupId => _aiActiveGroupId;
  String get aiActiveGroupTitle => _aiActiveGroupTitle;
  int get aiPrepDone => _aiPrepDone;
  int get aiPrepTotal => _aiPrepTotal;
  String? get aiErrorMessage => _aiErrorMessage;
  VlmErrorCode? get aiErrorCode => _aiErrorCode;
  Duration? get aiRetryAfter => _aiRetryAfter;
  bool get _hasCurrentResult {
    final last = _lastGeneration;
    if (last == null || !hasGroups || last.groupId != activeGroup.id) {
      return false;
    }
    final group = _dispatchGroup(activeGroup);
    return group.coverMediaId == last.cover &&
        listEquals(orderedPhotosOf(group), last.media);
  }

  AiUsageMetrics? get lastAiUsage =>
      _hasCurrentResult ? _lastGeneration?.usage : null;
  String? get lastHybridSceneBrief =>
      _hasCurrentResult ? _lastGeneration?.brief : null;
  int get aiHybridStep => _aiHybridStep;
  int get aiHybridTotalSteps => _aiHybridTotalSteps;
  bool get isDemoAi => _vlmClient == null;
  bool? get discoveredVision => connectionResult(
    ConnectionServiceKind.ai,
  )?.visionFor(_settings.openRouterModel);
  AiRoute get activeAiRoute =>
      resolveAiRoute(_settings, discoveredVision: discoveredVision);

  AppLocalizations get _aiStrings =>
      lookupAppLocalizations(Locale(_settings.localeCode));
  String get activeAiRouteLabel => aiRouteLabel(_aiStrings);

  String get activeAiModelLabel {
    final id = activeAiRoute.activeModel;
    if (_settings.aiProviderPreset != AiProviderPreset.openRouter) return id;
    return curatedOpenRouterModels
            .where((m) => m.id == id.trim())
            .firstOrNull
            ?.displayName ??
        id;
  }

  String aiRouteLabel(AppLocalizations l) {
    final route = activeAiRoute;
    final preset = _settings.aiProviderPreset;
    final model = activeAiModelLabel;
    if (route.canUseHybrid && orderedPhotosOf(activeGroup).isNotEmpty) {
      return l.aiHybridRoute(_settings.aiLocalVisionModel, model);
    }
    final provider = switch (preset) {
      AiProviderPreset.local => l.aiLocal,
      AiProviderPreset.openRouter => l.aiOpenRouter,
      AiProviderPreset.custom => l.aiCustom,
      AiProviderPreset.finePostCloud => l.aiCloudStage,
    };
    return model.isEmpty ? provider : l.aiRoute(provider, model);
  }

  bool groupNeedsExternalImagePrivacyNotice(PostGroup group) =>
      !_settings.aiCloudImagePrivacyAccepted &&
      activeAiRoute.sendsImagesExternally(
        hasVisualMedia: orderedPhotosOf(group).isNotEmpty,
      );

  void reportAiHybridStep(int step, int total) {
    if (_disposed || _aiCancelToken?.isCancelled != false) return;
    _aiHybridStep = step;
    _aiHybridTotalSteps = total;
    notifyListeners();
  }

  StudioNotice? get latestNotice => _latestNotice;
  bool get hasGroups => _groups.isNotEmpty;
  bool get hasMedia => _mediaOrder.isNotEmpty;
  bool get isDemoWorkspace => _isDemoDataOnly;
  bool get isDemoAccounts => _demoAccounts;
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
  bool get hasManualLockedPhotoGroups => _groups.any(
    (g) => g.isManualLocked && g.mediaIds.isNotEmpty && videoOf(g) == null,
  );

  bool get isPersistentStorageActive => _repository != null;
  String? get secretVaultBackendName => _secretVault?.backendName;
  bool get isHydrated => _hydrated;
  bool hasSecret(String key) =>
      _savedSecretKeys.contains(key) &&
      (SecretKeys.aiOriginKey(key) == null ||
          (!_aiUrlInvalid && _aiOrigins[key] == _keyOrigin(_settings, key)));
  bool requiresAiRebinding(String key) =>
      _savedSecretKeys.contains(key) && !hasSecret(key);
  bool isTestingConnection(ConnectionServiceKind service) =>
      _testingServices.contains(service) ||
      switch (service) {
        ConnectionServiceKind.telegram =>
          isTestingAccount('ch:${defaultTelegramChannel?.id}') ||
              isTestingAccount(
                defaultAccountFor(PlatformKind.telegram)?.id ?? '',
              ),
        ConnectionServiceKind.instagram => isTestingAccount(
          defaultAccountFor(PlatformKind.instagram)?.id ?? '',
        ),
        ConnectionServiceKind.pinterest => isTestingAccount(
          defaultAccountFor(PlatformKind.pinterest)?.id ?? '',
        ),
        _ => false,
      };
  ConnectionCheckResult? connectionResult(ConnectionServiceKind service) =>
      _connectionResults[service];
  List<String> get discoveredAiModels => List.unmodifiable(_discoveredAiModels);
  List<String> get selectableAiModels => List.unmodifiable(<String>{
    if (_settings.aiProviderPreset == AiProviderPreset.local)
      ...availableAiModels,
    if (_settings.aiProviderPreset == AiProviderPreset.openRouter)
      for (final m in curatedOpenRouterModels) m.id,
    ..._discoveredAiModels,
    if (activeAiRoute.activeModel.isNotEmpty) activeAiRoute.activeModel,
  });
  List<PinterestBoard> get boards => boardsForGroup(activeGroup);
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
    final cover = _mediaById[group.coverMediaId];
    if (cover != null && !cover.isCulled && group.mediaIds.contains(cover.id)) {
      return cover;
    }
    return keptPhotosOf(group).firstOrNull;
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

  List<TargetDestinationRef> activeTargetRefsOf(PostGroup group) =>
      PublishStateMachine.eligibleTargets(group).map((platform) {
        final id = resolvedAccountOf(group, platform)?.id;
        return TargetDestinationRef(
          platform: platform,
          accountId: id,
          destinationId: platform == PlatformKind.telegram
              ? resolvedTelegramChannelOf(group)?.id
              : id,
        );
      }).toList();

  DuplicateMatch? duplicateMatchOf(PostGroup group, MediaItem item) =>
      DuplicateDetector.checkItem(
        item,
        published: _publishedHashes,
        workspaceItems: _mediaOrder,
        activeTargets: activeTargetRefsOf(group),
      );

  static bool _hasHashes(MediaItem item) =>
      (item.sha256?.trim().isNotEmpty ?? false) ||
      (item.pHash?.trim().isNotEmpty ?? false);

  bool groupHasDuplicates(PostGroup group) => keptPhotosOf(group).any((item) {
    if (!_hasHashes(item)) return item.isDuplicate;
    final scope = duplicateMatchOf(group, item)?.scope;
    return scope == DuplicateScope.sameDestination ||
        scope == DuplicateScope.workspace;
  });

  void _refreshDuplicates(Iterable<PostGroup> groups) {
    final changed = <String, MediaItem>{};
    for (final group in groups) {
      for (final item in orderedPhotosOf(group)) {
        if (!_hasHashes(item)) continue;
        final match = duplicateMatchOf(group, item);
        final warn =
            match != null && match.scope != DuplicateScope.otherDestination;
        final note = !warn
            ? null
            : match.reason == DuplicateReason.exactSha256
            ? 'Exact match (SHA-256): ${match.matchedLabel}'
            : 'Near match (pHash d=${match.hammingDistance}): ${match.matchedLabel}';
        if (item.isDuplicate == warn && item.duplicateNote == note) continue;
        final next = item.copyWith(isDuplicate: warn, duplicateNote: note);
        _mediaById[item.id] = changed[item.id] = next;
      }
    }
    if (changed.isEmpty) return;
    for (var i = 0; i < _mediaOrder.length; i++) {
      _mediaOrder[i] = changed[_mediaOrder[i].id] ?? _mediaOrder[i];
    }
  }

  PublishRun? publishRunFor(String groupId) => _publishRuns[groupId];

  PublishRun? targetRunFor(String groupId, PlatformKind platform) =>
      _targetRuns[groupId]?[platform];

  PublishRun? retryRunFor(PostGroup group) {
    for (final p in PublishStateMachine.eligibleTargets(group)) {
      final run = targetRunFor(group.id, p);
      if (run?.targets[p]?.status.canRetry == true) return run;
    }
    return null;
  }

  GroupStatusKind statusOf(PostGroup group) {
    if (isPublishingGroup(group.id)) return GroupStatusKind.sending;
    final eligible = PublishStateMachine.eligibleTargets(group);
    if (eligible.isEmpty) return GroupStatusKind.noTargets;
    final run = _publishRuns[group.id];
    if (run != null) {
      final activeStates = <PublishTargetState>[
        for (final p in eligible) ?targetRunFor(group.id, p)?.targets[p],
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

  List<PlatformAccount> get accounts => List.unmodifiable(_accounts.values);
  List<PlatformAccount> accountsFor(PlatformKind platform) =>
      _accounts.values.where((a) => a.platform == platform).toList()..sort(
        (a, b) => a.sortOrder == b.sortOrder
            ? a.id.compareTo(b.id)
            : a.sortOrder.compareTo(b.sortOrder),
      );
  PlatformAccount? accountById(String? id) => _accounts[id];

  // Only the Settings selection may follow a promoted ID, never a publish retry.
  PlatformAccount? settingsAccount(PlatformKind platform, String? selectedId) =>
      _account(platform, _promotedIds[selectedId] ?? selectedId) ??
      defaultAccountFor(platform);

  PlatformAccount? _account(PlatformKind platform, String? id) =>
      _accounts[id]?.platform == platform ? _accounts[id] : null;
  PlatformAccount? defaultAccountFor(PlatformKind platform) {
    final items = accountsFor(platform);
    return items.where((a) => a.isDefault).firstOrNull ?? items.firstOrNull;
  }

  List<TelegramChannel> get telegramChannels => _channels.values.toList()
    ..sort(
      (a, b) => a.sortOrder == b.sortOrder
          ? a.id.compareTo(b.id)
          : a.sortOrder.compareTo(b.sortOrder),
    );
  List<TelegramChannel> telegramChannelsForBot(String botAccountId) =>
      telegramChannels.where((c) => c.accountId == botAccountId).toList();
  TelegramChannel? telegramChannelById(String? id) => _channels[id];
  TelegramChannel? get defaultTelegramChannel =>
      _channels.values.where((c) => c.isDefault).firstOrNull ??
      telegramChannels.firstOrNull;

  List<AccountPreset> get accountPresets => List.unmodifiable(_presets.values);
  AccountPreset? presetById(String? id) => _presets[id];
  String? _demoPresetId = 'demo_preset_street';
  AccountPreset? get activePreset => presetById(
    _settings.activePresetId ??
        (_demoAccounts && _isDemoDataOnly ? _demoPresetId : null),
  );

  AccountPreset? matchingPresetForGroup(PostGroup group) {
    final channel = resolvedTelegramChannelOf(group)?.id;
    final ig = resolvedAccountOf(group, PlatformKind.instagram)?.id;
    final pin = resolvedAccountOf(group, PlatformKind.pinterest)?.id;
    return _presets.values
        .where(
          (p) =>
              (p.telegramChannelId != null ||
                  p.instagramAccountId != null ||
                  p.pinterestAccountId != null) &&
              (p.telegramChannelId == null || p.telegramChannelId == channel) &&
              (p.instagramAccountId == null || p.instagramAccountId == ig) &&
              (p.pinterestAccountId == null || p.pinterestAccountId == pin),
        )
        .firstOrNull;
  }

  TelegramChannel? resolvedTelegramChannelOf(PostGroup group) =>
      telegramChannelById(
        group.drafts[PlatformKind.telegram]?.telegramChannelId,
      ) ??
      telegramChannelById(activePreset?.telegramChannelId) ??
      defaultTelegramChannel;

  PlatformAccount? resolvedAccountOf(PostGroup group, PlatformKind platform) {
    if (platform == PlatformKind.telegram) {
      final channel = resolvedTelegramChannelOf(group);
      if (channel != null) return _account(platform, channel.accountId);
    }
    final presetId = switch (platform) {
      PlatformKind.instagram => activePreset?.instagramAccountId,
      PlatformKind.pinterest => activePreset?.pinterestAccountId,
      PlatformKind.telegram => null,
    };
    return _account(platform, group.drafts[platform]?.accountId) ??
        _account(platform, presetId) ??
        defaultAccountFor(platform);
  }

  String resolvedDestinationLabelOf(PostGroup group, PlatformKind platform) {
    if (platform == PlatformKind.telegram) {
      return resolvedTelegramChannelOf(group)?.displayName ??
          connectedTelegramChannelTitle ??
          _settings.telegramChannelId.trim();
    }
    final account = resolvedAccountOf(group, platform);
    if (account != null) {
      final handle = account.handle.trim();
      return handle.isEmpty ? account.displayName : handle;
    }
    return platform == PlatformKind.instagram
        ? connectedInstagramUsername ?? _settings.instagramUserId.trim()
        : '';
  }

  bool resolvedTelegramHasDiscussionOf(PostGroup group) =>
      resolvedTelegramChannelOf(group)?.hasDiscussionGroup ??
      _settings.telegramDiscussionGroupId.trim().isNotEmpty;

  String _boardScope(String? id) {
    if (id == null) return '';
    if (!_syncedPinterestAccounts.contains(id) &&
        _syncedPinterestAccounts.contains('') &&
        defaultAccountFor(PlatformKind.pinterest)?.id == id) {
      return '';
    }
    return id;
  }

  bool hasRealCachedBoardsFor(String? accountId) =>
      _syncedPinterestAccounts.contains(_boardScope(accountId));
  bool isSyncingBoardsFor(String? accountId) =>
      _syncingBoardAccounts.containsKey(accountId ?? '');

  List<PinterestBoard> boardsForAccount(String? accountId) {
    final cached = _boardsByAccount[_boardScope(accountId)];
    if (cached != null) return List.unmodifiable(cached);
    if (!_isDemoDataOnly || !_demoAccounts) return const [];
    if (accountId == 'demo_pin_client') {
      return const [
        PinterestBoard(
          id: 'board_client_drafts',
          name: 'Client Drafts',
          accountId: 'demo_pin_client',
        ),
        PinterestBoard(
          id: 'board_client_lookbook',
          name: 'Editorial Lookbook',
          accountId: 'demo_pin_client',
        ),
      ];
    }
    if (accountId == null) return defaultBoards;
    if (accountId != 'demo_pin_main') return const [];
    return List.unmodifiable(
      defaultBoards.map((b) => b.copyWith(accountId: accountId)),
    );
  }

  List<PinterestBoard> boardsForGroup(PostGroup group) =>
      boardsForAccount(resolvedAccountOf(group, PlatformKind.pinterest)?.id);

  PinterestBoard boardById(String? id, {String? accountId}) {
    final items = accountId == null ? boards : boardsForAccount(accountId);
    return items.where((b) => b.id == id).firstOrNull ??
        items.firstOrNull ??
        const PinterestBoard(id: '', name: '—');
  }

  bool hasValidBoard(String? id, {String? accountId}) =>
      id != null &&
      id.isNotEmpty &&
      (accountId == null ? boards : boardsForAccount(accountId)).any(
        (b) => b.id == id,
      );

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
    await _loadWorkspace();
    if (_disposed) return;
    try {
      _secretVault ??= await _secretVaultFactory?.call();
      final vault = _secretVault;
      if (vault != null) {
        for (final key in [
          ...SecretKeys.all,
          if (!_demoAccounts)
            for (final a in accounts)
              ...SecretKeys.keysForAccount(a.platform, a.id),
        ]) {
          if (_disposed) return;
          try {
            final value = await vault.read(key).timeout(_vaultReadTimeout);
            if (value == null || value.isEmpty) continue;
            _fingerprints.remember(value);
            if (SecretKeys.aiOriginKey(key) case final marker?) {
              final binding = await vault
                  .read(marker)
                  .timeout(_vaultReadTimeout);
              _aiOrigins[key] = _boundOrigin(key, value, binding ?? '');
            }
            _savedSecretKeys.add(key);
          } catch (_) {
            _emitNotice(StudioNoticeKind.persistenceError);
          }
        }
      }
    } catch (_) {
      _emitNotice(StudioNoticeKind.persistenceError);
    }
    if (_disposed) return;
    _removeAiCredentialConflicts();
    try {
      await _migrateLegacy();
      await flushPersistence();
    } catch (_) {
      _emitNotice(StudioNoticeKind.persistenceError);
    }
    if (_disposed) return;
    _refreshDuplicates(_groups);
    try {
      if (_repository != null) await scheduleController.hydrate();
    } catch (_) {
      _persistenceError();
    }
    if (_disposed) return;
    _hydrated = true;
    notifyListeners();
  }

  static const _legacyIds = {
    PlatformKind.telegram: defaultTelegramBotId,
    PlatformKind.instagram: defaultInstagramAccountId,
    PlatformKind.pinterest: defaultPinterestAccountId,
  };

  static String _legacyKey(String key) {
    final parts = key.split('.');
    return '${parts.first}.${parts.last}';
  }

  static String _scopedKey(String key, String id) => switch (key) {
    SecretKeys.instagramAccessToken => SecretKeys.instagramTokenForAccount(
      id,
      InstagramAuthMode.instagramLogin,
    ),
    SecretKeys.instagramSystemUserAccessToken =>
      SecretKeys.instagramTokenForAccount(
        id,
        InstagramAuthMode.facebookBusinessSystemUser,
      ),
    _ => key.replaceFirst('.', '.account.$id.'),
  };

  bool _hasLegacyConfig(PlatformKind platform) {
    if (_savedSecretKeys.any(
      (k) => SecretKeys.all.contains(k) && k.startsWith('${platform.name}.'),
    )) {
      return true;
    }
    return switch (platform) {
      PlatformKind.telegram =>
        _settings.telegramChannelId.trim().isNotEmpty ||
            _settings.telegramDiscussionGroupId.trim().isNotEmpty,
      PlatformKind.instagram =>
        _settings.instagramUserId.trim().isNotEmpty ||
            _settings.instagramAppId.trim().isNotEmpty,
      PlatformKind.pinterest =>
        _settings.pinterestAppId.trim().isNotEmpty ||
            _settings.pinterestStandardAccess,
    };
  }

  PlatformAccount _ensureLegacyAccount(PlatformKind platform) {
    _dropDemoAccounts();
    final current = defaultAccountFor(platform);
    if (current != null) return current;
    final account = _legacyAccount(platform);
    _storeAccount(account);
    if (platform == PlatformKind.telegram) _syncLegacyChannel(account);
    return account;
  }

  PlatformAccount _legacyAccount(PlatformKind platform) => switch (platform) {
    PlatformKind.telegram => const PlatformAccount(
      id: defaultTelegramBotId,
      platform: PlatformKind.telegram,
      label: 'Telegram Bot',
      isDefault: true,
    ),
    PlatformKind.instagram => PlatformAccount(
      id: defaultInstagramAccountId,
      platform: platform,
      label: 'Instagram',
      isDefault: true,
      externalId: _settings.instagramUserId.trim(),
      appId: _settings.instagramAppId.trim(),
      instagramAuthMode: _settings.instagramAuthMode,
      sessionExpiresAt:
          _settings.instagramAuthMode == InstagramAuthMode.instagramLogin
          ? _settings.instagramSessionExpiresAt
          : '',
    ),
    PlatformKind.pinterest => PlatformAccount(
      id: defaultPinterestAccountId,
      platform: platform,
      label: 'Pinterest',
      isDefault: true,
      appId: _settings.pinterestAppId.trim(),
      standardAccess: _settings.pinterestStandardAccess,
      sessionExpiresAt: _settings.pinterestSessionExpiresAt,
    ),
  };

  void _syncLegacyChannel(PlatformAccount bot) {
    final channelId = _settings.telegramChannelId.trim();
    final current = defaultTelegramChannel;
    if (current == null && channelId.isEmpty) return;
    final channel =
        current ??
        TelegramChannel(
          id:
              _publishRuns.values.any(
                (run) =>
                    run.targets[PlatformKind.telegram]?.destinationId ==
                    defaultTelegramChannelId,
              )
              ? 'ch_${++_nextId}'
              : defaultTelegramChannelId,
          accountId: bot.id,
          channelId: channelId,
          isDefault: true,
        );
    _storeChannel(
      channel.copyWith(
        channelId: channelId,
        label: channel.label.isEmpty || channel.label == channel.channelId
            ? channelId
            : channel.label,
        discussionGroupId: _settings.telegramDiscussionGroupId.trim(),
      ),
    );
  }

  Future<void> _migrateLegacy() async {
    for (final platform in PlatformKind.values) {
      if ((_demoAccounts || accountsFor(platform).isEmpty) &&
          _hasLegacyConfig(platform)) {
        _dropDemoAccounts();
        final account = _legacyAccount(platform);
        // Migration must observe the SQLite result before touching the only
        // credential. The normal background save queue reports errors later.
        try {
          await _repository?.saveAccount(account);
        } catch (_) {
          _persistenceError();
          continue;
        }
        _accounts[account.id] = account;
        if (platform == PlatformKind.telegram) _syncLegacyChannel(account);
      }
      if (!_demoAccounts && _repository != null) {
        await _migrateLegacyKeys(platform);
      }
    }
    if (_demoAccounts) return;

    final legacy = _boardsByAccount[''];
    if (legacy == null || !_accounts.containsKey(defaultPinterestAccountId)) {
      return;
    }
    final scoped =
        _boardsByAccount[defaultPinterestAccountId] ??
        legacy
            .map((b) => b.copyWith(accountId: defaultPinterestAccountId))
            .toList();
    _boardsByAccount[defaultPinterestAccountId] = scoped;
    _syncedPinterestAccounts.add(defaultPinterestAccountId);
    _boardsByAccount.remove('');
    _syncedPinterestAccounts.remove('');
    _enqueuePersist(() async {
      await _repository!.saveCachedBoards(
        scoped,
        accountId: defaultPinterestAccountId,
      );
      await _repository!.saveCachedBoards(const []);
    });
  }

  Future<void> _loadWorkspace() async {
    final repo = _repository;
    if (repo == null) return;
    try {
      final ownsQueue = await scheduleController.acquireQueue();
      if (_disposed) return;
      final (
        settings,
        boards,
        hashes,
        runs,
        media,
        groups,
        accounts,
        channels,
        presets,
      ) = await (
        repo.loadSettings(),
        repo.loadCachedBoards(),
        repo.loadPublishedHashes(),
        historyController.hydrate(),
        repo.loadMediaItems(),
        repo.loadGroups(),
        repo.loadAccounts(),
        repo.loadTelegramChannels(),
        repo.loadAccountPresets(),
      ).wait;
      if (_disposed) return;
      _invalidateConnection(ConnectionServiceKind.ai);
      _settings = settings;
      if (accounts.isNotEmpty ||
          channels.isNotEmpty ||
          presets.isNotEmpty ||
          groups.isNotEmpty ||
          media.isNotEmpty) {
        _dropDemoAccounts();
        for (final a in accounts) {
          _accounts[a.id] = a;
        }
        for (final c in channels) {
          _channels[c.id] = c;
        }
        for (final p in presets) {
          _presets[p.id] = p;
        }
      }
      final seenBoards = <(String, String)>{};
      for (final board in boards) {
        final scope = board.accountId ?? '';
        if (!seenBoards.add((scope, board.id))) continue;
        (_boardsByAccount[scope] ??= []).add(board);
        _syncedPinterestAccounts.add(scope);
      }
      _publishedHashes
        ..clear()
        ..addAll(hashes);

      if (runs.isNotEmpty) {
        // SQLite returns newest first, including ties on creation time.
        final recoveryTime = DateTime.now().toUtc();
        for (final rawRun in runs) {
          if (rawRun.scheduleId != null && !ownsQueue) continue;
          final run = _recoverInterruptedRun(rawRun, now: recoveryTime);
          if (!identical(run, rawRun)) {
            historyController.upsertRun(run);
            _enqueuePersist(() => _repository!.savePublishRun(run));
          }
          _rememberRun(run);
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

  bool get applyingUpdate => _applyingUpdate;
  bool get activeWorkBusy =>
      _disposed ||
      _applyingUpdate ||
      _importInFlight ||
      _video.pending.isNotEmpty ||
      isImporting ||
      aiLoading ||
      _publishing.isNotEmpty ||
      scheduleController.hasActiveWork ||
      isSiglipDownloading ||
      isReembedding ||
      _syncingBoardAccounts.isNotEmpty ||
      historyController.refreshingRunIds.isNotEmpty ||
      _testingAccounts.isNotEmpty ||
      _testingServices.isNotEmpty;

  Future<void> prepareForUpdate() async {
    if (activeWorkBusy) {
      throw const AppUpdateFailure(AppUpdateCode.activeWorkBusy);
    }
    scheduleController.pauseForUpdate();
    _applyingUpdate = true;
    notifyListeners();
    // A vault completion can enqueue another workspace write while draining.
    do {
      final vault = _vaultTail;
      final writes = _persistTail;
      await flushPersistence();
      if (vault == _vaultTail && writes == _persistTail) break;
    } while (_applyingUpdate && !_disposed);
    if (_disposed ||
        !_applyingUpdate ||
        _persistenceFailed ||
        _repository == null) {
      throw const AppUpdateFailure(AppUpdateCode.storage);
    }
    await scheduleController.releaseForUpdate();
  }

  Future<void> resumeAfterUpdateFailure() async {
    if (!_applyingUpdate || _disposed) return;
    await scheduleController.resumeAfterUpdateFailure();
    _applyingUpdate = false;
    notifyListeners();
  }

  Future<void> flushPersistence() async {
    // During normal use callers can flush a confirmed ID mid-publish.
    if (_disposed) {
      await Future.wait(_publishing);
      await scheduleController.closed;
    }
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
    _persistenceFailed = true;
    if (_disposed) return;
    _emitNotice(StudioNoticeKind.persistenceError);
    notifyListeners();
  }

  void _persistSettings() {
    final settings = _settings.copyWith(
      activePresetId: _demoAccounts ? null : _settings.activePresetId,
      defaultWatermark: _storedWatermark(_settings.defaultWatermark),
    );
    _enqueuePersist(() => _repository!.saveSettings(settings));
  }

  // Demo destinations only exist in memory, even when demo photos are edited.
  PostGroup _forStorage(PostGroup group) {
    final mark = group.watermarkOverride;
    if (mark != null && mark.validate() != null) {
      group = group.copyWith(watermarkOverride: _storedWatermark(mark));
    }
    if (!_demoAccounts) return group;
    return group.copyWith(
      drafts: group.drafts.map(
        (p, d) =>
            MapEntry(p, d.copyWith(accountId: null, telegramChannelId: null)),
      ),
    );
  }

  void _persistGroup(PostGroup group) {
    if (_isDemoDataOnly) {
      _persistWorkspaceSnapshot();
    } else {
      final snapshot = _forStorage(group);
      _enqueuePersist(() => _repository!.saveGroup(snapshot));
    }
  }

  void _persistWorkspaceSnapshot() {
    final repo = _repository;
    if (repo == null) return;
    _isDemoDataOnly = false;
    final media = List.of(_mediaOrder);
    final groups = _groups.map(_forStorage).toList();
    _enqueuePersist(
      () => repo.replaceWorkspace(mediaItems: media, groups: groups),
    );
  }

  // --- Accounts and destinations ---

  int _nextId = DateTime.now().microsecondsSinceEpoch;

  Map<String, String> _ensureRealAccounts() {
    if (!_demoAccounts) return const {};
    final demoAccounts = accounts;
    final channels = telegramChannels;
    final presets = accountPresets;
    final activeId = activePreset?.id;
    final ids = {
      for (final a in demoAccounts) a.id: '${a.platform.name}_${++_nextId}',
      for (final c in channels) c.id: 'ch_${++_nextId}',
      for (final p in presets) p.id: 'preset_${++_nextId}',
    };
    _promotedIds = ids;
    _dropDemoAccounts(remap: ids);
    for (final a in demoAccounts) {
      _storeAccount(a.copyWith(id: ids[a.id]));
    }
    for (final c in channels) {
      _storeChannel(c.copyWith(id: ids[c.id], accountId: ids[c.accountId]));
    }
    for (final p in presets) {
      _storePreset(
        p.copyWith(
          id: ids[p.id],
          telegramChannelId: ids[p.telegramChannelId],
          instagramAccountId: ids[p.instagramAccountId],
          pinterestAccountId: ids[p.pinterestAccountId],
        ),
      );
    }
    _settings = _settings.copyWith(activePresetId: ids[activeId]);
    _persistSettings();
    if (!_isDemoDataOnly) {
      for (final group in _groups) {
        _persistGroup(group);
      }
    }
    return ids;
  }

  void _dropDemoAccounts({Map<String, String> remap = const {}}) {
    if (!_demoAccounts) return;
    if (_presets.containsKey(_settings.activePresetId)) {
      _settings = _settings.copyWith(activePresetId: null);
    }
    for (final id in _accounts.keys) {
      _syncingBoardAccounts.remove(id)?.cancel();
      _boardsByAccount.remove(id);
      _syncedPinterestAccounts.remove(id);
    }
    _accounts.clear();
    _channels.clear();
    _presets.clear();
    _demoAccounts = false;
    _cleanBindings(persist: false, remap: remap);
  }

  static bool isSafeMetadata(String value) => historyText(value) == value;

  static void _checkMetadata(Iterable<String> values) {
    for (final v in values) {
      if (!isSafeMetadata(v)) {
        throw const FormatException('Invalid account metadata');
      }
    }
  }

  PlatformAccount addAccount({
    required PlatformKind platform,
    required String label,
    String handle = '',
    String externalId = '',
    String appId = '',
    InstagramAuthMode instagramAuthMode = InstagramAuthMode.instagramLogin,
    bool standardAccess = false,
    bool makeDefault = false,
  }) {
    _checkMetadata([label, handle, externalId, appId]);
    if (platform == PlatformKind.instagram &&
        instagramAuthMode == InstagramAuthMode.facebookBusinessSystemUser &&
        !isInstagramAccountId(externalId)) {
      throw const FormatException('Invalid Instagram account ID');
    }
    _dropDemoAccounts();
    final items = accountsFor(platform);
    final account = PlatformAccount(
      id: '${platform.name}_${++_nextId}',
      platform: platform,
      label: label.trim(),
      handle: handle.trim(),
      externalId: externalId.trim(),
      instagramAuthMode: instagramAuthMode,
      appId: appId.trim(),
      standardAccess: standardAccess,
      isDefault: makeDefault || items.isEmpty,
      sortOrder: (items.lastOrNull?.sortOrder ?? -1) + 1,
    );
    _storeAccount(account);
    if (account.isDefault) _mirrorAccount(platform);
    _refreshDuplicates(_groups);
    _emitNotice(StudioNoticeKind.accountAdded);
    notifyListeners();
    return account;
  }

  void _storeAccount(PlatformAccount account) {
    final platform = account.platform;
    final previous = defaultAccountFor(platform);
    if (account.isDefault && previous != null && previous.id != account.id) {
      // Unbound legacy requests use the default. A switch must invalidate
      // those requests without invalidating either account's bound requests.
      _bumpGeneration(_serviceFor(platform), null);
      _accounts[previous.id] = previous.copyWith(isDefault: false);
    }
    _accounts[account.id] = account;
    _accountResults.remove(account.id);
    if (!_demoAccounts) {
      _enqueuePersist(() => _repository!.saveAccount(account));
    }
  }

  void _mirrorAccount(PlatformKind platform) {
    final a = defaultAccountFor(platform);
    final service = _serviceFor(platform);
    _invalidateConnection(service);
    switch (platform) {
      case PlatformKind.telegram:
        return;
      case PlatformKind.instagram:
        _updateSettings(
          _settings.copyWith(
            instagramAuthMode:
                a?.instagramAuthMode ?? InstagramAuthMode.instagramLogin,
            instagramAppId: a?.appId ?? '',
            instagramUserId: a?.externalId ?? '',
            instagramSessionExpiresAt: a?.sessionExpiresAt ?? '',
          ),
        );
      case PlatformKind.pinterest:
        _updateSettings(
          _settings.copyWith(
            pinterestAppId: a?.appId ?? '',
            pinterestStandardAccess: a?.standardAccess ?? false,
            pinterestSessionExpiresAt: a?.sessionExpiresAt ?? '',
          ),
        );
    }
  }

  static final _instagramId = RegExp(r'^\d+$');
  static bool isInstagramAccountId(String value) =>
      _instagramId.hasMatch(value);

  void updateAccount(PlatformAccount updated) {
    final old = _account(updated.platform, updated.id);
    if (old == null || old == updated) return;
    if (updated.platform == PlatformKind.instagram &&
        updated.instagramAuthMode ==
            InstagramAuthMode.facebookBusinessSystemUser) {
      if (!isInstagramAccountId(updated.externalId)) return;
      updated = updated.copyWith(sessionExpiresAt: '');
    }
    _checkMetadata([
      updated.label,
      updated.handle,
      updated.externalId,
      updated.appId,
      updated.sessionExpiresAt,
    ]);
    final ids = _ensureRealAccounts();
    updated = updated.copyWith(id: ids[updated.id]);
    if (updated.platform == PlatformKind.instagram &&
        (old.instagramAuthMode != updated.instagramAuthMode ||
            old.externalId != updated.externalId)) {
      _bumpGeneration(ConnectionServiceKind.instagram, updated.id);
    }
    if (updated.platform == PlatformKind.pinterest &&
        old.standardAccess != updated.standardAccess) {
      _resetPinterestBoards(updated.id);
    }
    final next = old.isDefault ? updated.copyWith(isDefault: true) : updated;
    _storeAccount(next);
    if (defaultAccountFor(next.platform)?.id == next.id) {
      _mirrorAccount(next.platform);
    }
    _refreshDuplicates(_groups);
    notifyListeners();
  }

  void setDefaultAccount(String accountId) {
    final account = accountById(accountId);
    if (account != null) updateAccount(account.copyWith(isDefault: true));
  }

  Future<void> deleteAccount(String accountId) async {
    final account = accountById(accountId);
    if (account == null) return;
    final platform = account.platform;
    final wasDefault = defaultAccountFor(platform)?.id == accountId;
    _bumpGeneration(_serviceFor(platform), accountId);
    _accounts.remove(accountId);
    _accountResults.remove(accountId);
    if (platform == PlatformKind.pinterest) _resetPinterestBoards(accountId);
    final channels = telegramChannelsForBot(accountId);
    final removedDefault = channels.any(
      (c) => c.id == defaultTelegramChannel?.id,
    );
    for (final c in channels) {
      _channels.remove(c.id);
      _accountResults.remove('ch:${c.id}');
    }
    if (!_demoAccounts) {
      _enqueuePersist(() => _repository!.deleteAccount(accountId));
    }
    if (wasDefault) {
      final next = defaultAccountFor(platform);
      if (next != null) _storeAccount(next.copyWith(isDefault: true));
      _mirrorAccount(platform);
    }
    if (removedDefault) _promoteChannel();
    _cleanBindings();
    _refreshDuplicates(_groups);
    _emitNotice(StudioNoticeKind.accountDeleted);
    notifyListeners();
    await _queueVault(() async {
      for (final key in SecretKeys.keysForAccount(platform, accountId)) {
        try {
          await _secretVault?.delete(key);
          _savedSecretKeys.remove(key);
        } catch (_) {
          _persistenceError();
        }
      }
    });
    await flushPersistence();
    notifyListeners();
  }

  TelegramChannel addTelegramChannel({
    required String accountId,
    required String channelId,
    String label = '',
    String discussionGroupId = '',
    bool makeDefault = false,
  }) {
    if (_account(PlatformKind.telegram, accountId) == null ||
        channelId.trim().isEmpty) {
      throw ArgumentError('Invalid Telegram channel');
    }
    _checkMetadata([channelId, label, discussionGroupId]);
    accountId = _ensureRealAccounts()[accountId] ?? accountId;
    final channel = TelegramChannel(
      id: 'ch_${++_nextId}',
      accountId: accountId,
      channelId: channelId.trim(),
      label: label.trim(),
      discussionGroupId: discussionGroupId.trim(),
      isDefault: makeDefault || _channels.isEmpty,
      sortOrder: (telegramChannels.lastOrNull?.sortOrder ?? -1) + 1,
    );
    _storeChannel(channel);
    if (channel.isDefault) _mirrorChannel();
    _refreshDuplicates(_groups);
    _emitNotice(StudioNoticeKind.telegramChannelAdded);
    notifyListeners();
    return channel;
  }

  void _storeChannel(TelegramChannel channel) {
    final previous = defaultTelegramChannel;
    if (channel.isDefault && previous != null && previous.id != channel.id) {
      _channels[previous.id] = previous.copyWith(isDefault: false);
    }
    _channels[channel.id] = channel;
    _accountResults.remove('ch:${channel.id}');
    if (!_demoAccounts) {
      _enqueuePersist(() => _repository!.saveTelegramChannel(channel));
    }
  }

  void _mirrorChannel() {
    final channel = defaultTelegramChannel;
    _invalidateConnection(ConnectionServiceKind.telegram);
    _updateSettings(
      _settings.copyWith(
        telegramChannelId: channel?.channelId ?? '',
        telegramDiscussionGroupId: channel?.discussionGroupId ?? '',
      ),
    );
  }

  void updateTelegramChannel(TelegramChannel updated) {
    final old = telegramChannelById(updated.id);
    if (old == null || old == updated || updated.accountId != old.accountId) {
      return;
    }
    _checkMetadata([
      updated.channelId,
      updated.label,
      updated.discussionGroupId,
    ]);
    final ids = _ensureRealAccounts();
    final clearDiscussion =
        updated.channelId.trim() != old.channelId.trim() &&
        updated.discussionGroupId == old.discussionGroupId;
    updated = updated.copyWith(
      id: ids[updated.id],
      accountId: ids[updated.accountId],
      discussionGroupId: clearDiscussion ? '' : null,
      isDefault: old.isDefault || updated.isDefault,
    );
    _storeChannel(updated);
    if (defaultTelegramChannel?.id == updated.id) _mirrorChannel();
    _refreshDuplicates(_groups);
    notifyListeners();
  }

  void setDefaultTelegramChannel(String channelId) {
    final channel = telegramChannelById(channelId);
    if (channel != null) {
      updateTelegramChannel(channel.copyWith(isDefault: true));
    }
  }

  void _promoteChannel() {
    final next = defaultTelegramChannel;
    if (next != null) _storeChannel(next.copyWith(isDefault: true));
    _mirrorChannel();
  }

  void deleteTelegramChannel(String channelId) {
    final wasDefault = defaultTelegramChannel?.id == channelId;
    if (_channels.remove(channelId) == null) return;
    _accountResults.remove('ch:$channelId');
    if (!_demoAccounts) {
      _enqueuePersist(() => _repository!.deleteTelegramChannel(channelId));
    }
    if (wasDefault) _promoteChannel();
    _cleanBindings();
    _refreshDuplicates(_groups);
    _emitNotice(StudioNoticeKind.telegramChannelDeleted);
    notifyListeners();
  }

  void _cleanBindings({
    bool persist = true,
    Map<String, String> remap = const {},
  }) {
    for (final preset in accountPresets) {
      final next = preset.copyWith(
        telegramChannelId: _channels[preset.telegramChannelId]?.id,
        instagramAccountId: _accounts[preset.instagramAccountId]?.id,
        pinterestAccountId: _accounts[preset.pinterestAccountId]?.id,
      );
      if (next != preset) _storePreset(next);
    }
    PostGroup clean(PostGroup group) {
      final drafts = {...group.drafts};
      for (final d in group.drafts.values) {
        if ((d.accountId != null && !_accounts.containsKey(d.accountId)) ||
            (d.telegramChannelId != null &&
                !_channels.containsKey(d.telegramChannelId))) {
          drafts[d.platform] = d.copyWith(
            accountId: remap[d.accountId],
            telegramChannelId: remap[d.telegramChannelId],
            boardId: persist && d.platform == PlatformKind.pinterest
                ? null
                : d.boardId,
          );
        }
      }
      return mapEquals(drafts, group.drafts)
          ? group
          : group.copyWith(drafts: drafts);
    }

    _templatesByLeadMedia.updateAll((_, g) => clean(g));
    _groups = _groups.map((group) {
      final next = clean(group);
      if (persist && !_isDemoDataOnly && next != group) _persistGroup(next);
      return next;
    }).toList();
  }

  AccountPreset saveAccountPreset({
    String? id,
    required String name,
    String? telegramChannelId,
    String? instagramAccountId,
    String? pinterestAccountId,
  }) {
    _checkMetadata([name, ?id]);
    final ids = _ensureRealAccounts();
    id = ids[id] ?? id;
    telegramChannelId = ids[telegramChannelId] ?? telegramChannelId;
    instagramAccountId = ids[instagramAccountId] ?? instagramAccountId;
    pinterestAccountId = ids[pinterestAccountId] ?? pinterestAccountId;
    final preset = AccountPreset(
      id: id ?? 'preset_${++_nextId}',
      name: name.trim(),
      telegramChannelId: _channels[telegramChannelId]?.id,
      instagramAccountId: _account(
        PlatformKind.instagram,
        instagramAccountId,
      )?.id,
      pinterestAccountId: _account(
        PlatformKind.pinterest,
        pinterestAccountId,
      )?.id,
      sortOrder:
          _presets[id]?.sortOrder ??
          (_presets.values.lastOrNull?.sortOrder ?? -1) + 1,
    );
    _storePreset(preset);
    _refreshDuplicates(_groups);
    _emitNotice(StudioNoticeKind.presetSaved);
    notifyListeners();
    return preset;
  }

  void _storePreset(AccountPreset preset) {
    _presets[preset.id] = preset;
    if (!_demoAccounts) {
      _enqueuePersist(() => _repository!.saveAccountPreset(preset));
    }
  }

  void deleteAccountPreset(String presetId) {
    if (_presets.remove(presetId) == null) return;
    if (!_demoAccounts) {
      _enqueuePersist(() => _repository!.deleteAccountPreset(presetId));
    }
    if (_settings.activePresetId == presetId) setActivePreset(null);
    _emitNotice(StudioNoticeKind.presetDeleted);
    notifyListeners();
  }

  void setActivePreset(String? presetId) {
    if (presetId != null && !_presets.containsKey(presetId)) return;
    if (presetId == activePreset?.id && presetId == _settings.activePresetId) {
      return;
    }
    _demoPresetId = null;
    _settings = _settings.copyWith(activePresetId: presetId);
    if (!_demoAccounts) _persistSettings();
    _refreshDuplicates(_groups);
    if (presetId != null) {
      final preset = presetById(presetId);
      if (preset != null) {
        _emitNotice(StudioNoticeKind.presetDefaultChanged, arg1: preset.name);
      }
    }
    notifyListeners();
  }

  PlatformDraft _bindDraft(
    PlatformDraft draft,
    String? accountId, {
    String? channelId,
  }) {
    if (draft.platform == PlatformKind.pinterest) {
      final available = boardsForAccount(accountId);
      return draft.copyWith(
        accountId: accountId,
        boardId: available.any((b) => b.id == draft.boardId)
            ? draft.boardId
            : available.firstOrNull?.id,
      );
    }
    return draft.copyWith(accountId: accountId, telegramChannelId: channelId);
  }

  Map<PlatformKind, PlatformDraft> _inheritTargets(
    Map<PlatformKind, PlatformDraft> drafts,
  ) => {
    for (final d in drafts.values)
      d.platform: _bindDraft(
        d,
        resolvedAccountOf(_emptyGroup, d.platform)?.id,
        channelId: d.platform == PlatformKind.telegram
            ? resolvedTelegramChannelOf(_emptyGroup)?.id
            : null,
      ),
  };

  void _selectTargets({
    TelegramChannel? channel,
    String? botId,
    String? instagramId,
    String? pinterestId,
  }) {
    final group = activeGroup;
    if (group.id.isEmpty || isPublishingGroup(group.id)) return;
    final drafts = {...group.drafts};
    void assign(PlatformKind platform, String? id) {
      if (id == null) return;
      drafts[platform] = _bindDraft(
        drafts[platform] ?? PlatformDraft(platform: platform),
        id,
        channelId: platform == PlatformKind.telegram ? channel?.id : null,
      );
    }

    assign(PlatformKind.telegram, channel?.accountId ?? botId);
    assign(PlatformKind.instagram, instagramId);
    assign(PlatformKind.pinterest, pinterestId);
    if (mapEquals(drafts, group.drafts)) return;
    _replaceGroup(group.copyWith(drafts: drafts));
    _refreshDuplicates([activeGroup]);
    notifyListeners();
  }

  void setGroupTelegramChannel(String channelId) =>
      _selectTargets(channel: telegramChannelById(channelId));

  void setGroupPlatformAccount(PlatformKind platform, String accountId) {
    if (_account(platform, accountId) == null) return;
    switch (platform) {
      case PlatformKind.telegram:
        final current = resolvedTelegramChannelOf(activeGroup);
        _selectTargets(
          botId: accountId,
          channel: current?.accountId == accountId
              ? current
              : defaultTelegramChannel?.accountId == accountId
              ? defaultTelegramChannel
              : telegramChannelsForBot(accountId).firstOrNull,
        );
      case PlatformKind.instagram:
        _selectTargets(instagramId: accountId);
      case PlatformKind.pinterest:
        _selectTargets(pinterestId: accountId);
    }
  }

  void applyPresetToActiveGroup(String presetId) {
    final preset = presetById(presetId);
    if (preset == null) return;
    _selectTargets(
      channel: telegramChannelById(preset.telegramChannelId),
      instagramId: preset.instagramAccountId,
      pinterestId: preset.pinterestAccountId,
    );
    _emitNotice(StudioNoticeKind.presetApplied, arg1: preset.name);
    notifyListeners();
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
    if (photo == null || photo.isCulled || group.coverMediaId == photo.id) {
      return;
    }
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
              ? group.drafts[PlatformKind.pinterest]?.boardId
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
      drafts: _inheritTargets(rightDrafts),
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
    _refreshDuplicates([rightGroup]);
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
    if (videoOf(current) != null || videoOf(target) != null) return;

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
    _targetRuns.remove(target.id);
    _rememberTemplate(merged);
    _refreshDuplicates([merged]);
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
        group.mediaIds.isEmpty || videoOf(group) != null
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
    if (videoOf(source) != null || videoOf(target) != null) return;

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
    _refreshDuplicates([updatedSource, updatedTarget]);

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
      _mediaOrder.where((m) => m.isPhoto).toList(),
      sensitivity: _settings.clusteringSensitivity,
      existingGroups: _groups.map(
        (g) => videoOf(g) == null ? g : g.copyWith(isManualLocked: true),
      ),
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
    _refreshDuplicates(_groups);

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
    if (_importInFlight || paths.isEmpty || _disposed || _applyingUpdate) {
      return;
    }
    _importInFlight = true;
    try {
      await _importPaths(paths);
    } finally {
      _importInFlight = false;
    }
  }

  Future<void> _importPaths(List<String> paths) async {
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

    final videos = scan.supported.where(_isVideoPath).toList();
    final photos = scan.supported.where((path) => !_isVideoPath(path)).toList();
    final core = _mediaCore;
    final canImportPhotos =
        photos.isNotEmpty && core != null && core.isNativeAvailable;
    if (!canImportPhotos && videos.isEmpty) {
      _emitNotice(StudioNoticeKind.mediaCoreUnavailable);
      notifyListeners();
      return;
    }
    if (canImportPhotos && _siglipStatus == null) {
      await refreshSiglipStatus();
      if (_disposed) return;
    }

    final token = CancelToken();
    _importCancelToken = token;
    _isImporting = true;
    _importDone = 0;
    _importTotal = scan.supported.length;
    notifyListeners();

    final results = <MediaProbeResult>[];
    var failedVideo = false;
    try {
      if (canImportPhotos) {
        results.addAll(
          await core.importBatch(
            MediaImportRequest(
              sourcePaths: photos,
              thumbnailCacheDir: _cacheDir,
              siglipModelPath: _siglipStatus?.state == SiglipModelState.ready
                  ? _siglipStatus!.modelPath
                  : null,
            ),
            cancelToken: token,
            onProgress: (done, total) {
              if (_disposed) return;
              _importDone = done;
              notifyListeners();
            },
          ),
        );
      }
      _importDone = photos.length;
      for (final path in videos) {
        if (_disposed || token.isCancelled) break;
        final clip = await _probeClip(path, token);
        if (clip == null) {
          failedVideo = true;
        } else {
          results.add(clip);
        }
        _importDone++;
        notifyListeners();
      }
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
      _emitNotice(
        failedVideo
            ? StudioNoticeKind.videoUnavailable
            : StudioNoticeKind.importFailed,
      );
      notifyListeners();
      return;
    }

    if (_isDemoDataOnly) {
      _dropDemoAccounts();
      _mediaOrder.clear();
      _mediaById.clear();
      _groups = <PostGroup>[];
      _templatesByLeadMedia.clear();
      _publishRuns.clear();
      _targetRuns.clear();
      _selectedGroupId = '';
      _selectedPhotoId = null;
      _isDemoDataOnly = false;
    }

    final importedIds = <String>[];

    for (final probe in okResults) {
      final id = 'm_${++_importSeq}';
      final item = MediaItem(
        id: id,
        sourcePath: probe.sourcePath,
        fileName: probe.fileName,
        kind: probe.video == null ? probe.kind : MediaKind.video,
        video: probe.video,
        fileSizeBytes: probe.fileSizeBytes,
        width: probe.width,
        height: probe.height,
        capturedAt: probe.capturedAt,
        exif: probe.exif,
        sha256: probe.sha256,
        pHash: probe.pHash,
        sharpnessScore: probe.sharpnessScore,
        thumbnailPath: probe.thumbnailPath,
        embedding: probe.embedding,
        embeddingModel: probe.embeddingModel,
        dominantColorHex: probe.dominantColorHex,
      );

      _mediaOrder.add(item);
      _mediaById[id] = item;
      if (item.isVideo) _groups.add(_videoGroup(item));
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
    if (failedVideo) {
      _emitNotice(StudioNoticeKind.videoUnavailable);
    } else if (photos.isNotEmpty && !canImportPhotos) {
      _emitNotice(StudioNoticeKind.mediaCoreUnavailable);
    } else if (scan.skippedUnsupported > 0) {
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
      if (supportedImageExtensions.contains(cleanExt) ||
          supportedVideoExtensions.contains(cleanExt)) {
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
    _reembedTotal = _mediaOrder.where((m) => m.isPhoto).length;
    notifyListeners();

    try {
      for (var i = 0; i < _mediaOrder.length; i++) {
        final item = _mediaOrder[i];
        if (item.isVideo) continue;
        final embedding = await core.computeEmbedding(
          item.sourcePath,
          siglipModelPath: modelPath,
        );
        if (_disposed) return;
        if (embedding != null && embedding.isNotEmpty) {
          final updated = _mediaOrder[i].copyWith(
            embedding: embedding,
            embeddingModel: modelPath != null ? modelId : item.embeddingModel,
          );
          _mediaOrder[i] = updated;
          _mediaById[updated.id] = updated;
        }
        _reembedDone++;
        notifyListeners();
      }
      _reclusterWithCurrentSensitivity(emitClusterNotice: false);
      _persistWorkspaceSnapshot();
      _emitNotice(StudioNoticeKind.siglipReembedded, arg1: '$_reembedDone');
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
      drafts: _inheritTargets(<PlatformKind, PlatformDraft>{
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
          pinterestAllPhotos: _settings.pinterestDefaultAllPhotos,
        ),
      }),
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
    _refreshDuplicates([activeGroup]);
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
    if (!value && _aiActiveGroupId == activeGroup.id) _aiCancelToken?.cancel();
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
          platform: _syncVariant(existing.copyWith(caption: value)),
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
          platform: _syncVariant(existing.copyWith(title: value)),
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
          platform: _syncVariant(existing.copyWith(hashtags: parsed)),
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

  // An older request may refresh after another request has read a replacement
  // token for the same account. Keep the generation local to each async run.
  // The Pinterest adapter shares configForAccount between publish and listBoards.
  final _publishingTier = Object();
  bool? get publishingPinterestTier => Zone.current[_publishingTier] as bool?;

  Map<String, int>? get _requestGenerations =>
      Zone.current[this] as Map<String, int>?;

  Future<void> handleInstagramTokenRefreshed(
    String accessToken,
    DateTime? expiresAt, {
    String? accountId,
    int? expectedGeneration,
  }) => _refreshTokens(
    PlatformKind.instagram,
    accountId,
    expectedGeneration,
    expiresAt,
    accessToken,
  );

  Future<void> handlePinterestTokenRefreshed({
    String? accountId,
    required String accessToken,
    String? refreshToken,
    DateTime? expiresAt,
    int? expectedGeneration,
  }) => _refreshTokens(
    PlatformKind.pinterest,
    accountId,
    expectedGeneration,
    expiresAt,
    accessToken,
    refreshToken: refreshToken,
  );

  Future<void> _refreshTokens(
    PlatformKind platform,
    String? accountId,
    int? expected,
    DateTime? expiresAt,
    String accessToken, {
    String? refreshToken,
  }) => _queueVault(() async {
    final service = _serviceFor(platform);
    final gen = accountId == null
        ? secretGeneration(service)
        : accountSecretGeneration(accountId);
    final snapshot = _requestGenerations;
    final expectedGen =
        expected ??
        (snapshot == null || accountId == null
            ? null
            : snapshot[accountId] ?? 0);
    if (_disposed ||
        (expectedGen != null && expectedGen != gen) ||
        accessToken.trim().isEmpty) {
      return;
    }
    final account = accountId == null
        ? (_demoAccounts ? null : defaultAccountFor(platform))
        : _account(platform, accountId);
    if (accountId != null &&
        (account == null || account.id.startsWith('demo_'))) {
      return;
    }
    if (platform == PlatformKind.instagram &&
        (account?.instagramAuthMode ?? _settings.instagramAuthMode) !=
            InstagramAuthMode.instagramLogin) {
      return;
    }
    bool stale() =>
        _disposed ||
        (accountId == null
            ? secretGeneration(service) != gen
            : accountSecretGeneration(accountId) != gen);
    if (platform == PlatformKind.pinterest) {
      // The vault queue serializes the whole rotation with manual changes.
      // Keep the access token usable until its replacement refresh token is safe.
      final vault = _secretVault;
      if (vault == null) throw StateError('Vault unavailable');
      const refresh = SecretKeys.pinterestRefreshToken;
      final refreshKey = account == null
          ? refresh
          : _scopedKey(refresh, account.id);
      final nextRefresh = refreshToken?.trim() ?? '';
      final rotating = nextRefresh.isNotEmpty;
      try {
        final previous = rotating ? await vault.read(refreshKey) : null;
        if (stale()) return;
        if (rotating) {
          await _writeCredential(refresh, account, nextRefresh);
          if (await vault.read(refreshKey) != nextRefresh) {
            throw StateError('Refresh token write did not persist');
          }
        }
        try {
          await _writeCredential(
            SecretKeys.pinterestAccessToken,
            account,
            accessToken.trim(),
          );
        } catch (_) {
          if (rotating) await _writeCredential(refresh, account, previous);
          rethrow;
        }
      } catch (_) {
        throw StateError('Could not persist Pinterest credentials');
      }
    } else {
      try {
        if (_secretVault == null) return;
        await _writeCredential(
          SecretKeys.instagramAccessToken,
          account,
          accessToken.trim(),
        );
      } catch (_) {
        _persistenceError();
        return;
      }
    }
    if (stale()) return;
    if (account != null) {
      _bumpGeneration(service, account.id);
      // A catalog can rotate its own token while fetching boards.
      snapshot?[account.id] = accountSecretGeneration(account.id);
    }
    _setExpiry(
      platform,
      account?.id,
      expiresAt?.toUtc().toIso8601String() ?? '',
    );
    notifyListeners();
  });

  void _setExpiry(PlatformKind platform, String? id, String expiry) {
    final account = _account(platform, id);
    if (account != null && account.sessionExpiresAt != expiry) {
      _storeAccount(account.copyWith(sessionExpiresAt: expiry));
    }
    if (id != null && id != defaultAccountFor(platform)?.id) return;
    _updateSettings(
      platform == PlatformKind.instagram
          ? _settings.copyWith(instagramSessionExpiresAt: expiry)
          : _settings.copyWith(pinterestSessionExpiresAt: expiry),
    );
  }

  Future<bool> syncPinterestBoards({
    String? accountId,
    bool silent = false,
  }) async {
    final catalog = _pinterestBoardCatalog;
    final id = accountId ?? _activePinId;
    final scope = id ?? '';
    if (catalog == null ||
        _disposed ||
        isSyncingBoardsFor(id) ||
        (id != null && _account(PlatformKind.pinterest, id) == null)) {
      return false;
    }
    int generation() => id == null
        ? secretGeneration(ConnectionServiceKind.pinterest)
        : accountSecretGeneration(id);
    bool tier() =>
        accountById(id)?.standardAccess ?? _settings.pinterestStandardAccess;
    final generations = {scope: generation()};
    final startTier = tier();
    final token = CancelToken();
    _syncingBoardAccounts[scope] = token;
    _boardSyncErrors.remove(scope);
    notifyListeners();
    bool stale() =>
        _disposed ||
        token.isCancelled ||
        generations[scope] != generation() ||
        startTier != tier();
    try {
      final result = await runZoned(
        () => catalog.listBoards(accountId: id, cancelToken: token),
        zoneValues: {this: generations, _publishingTier: null},
      );
      if (stale()) return false;
      final seen = <String>{};
      final fetched = [
        for (final b in result)
          if (seen.add(b.id)) b.copyWith(accountId: id),
      ];
      _boardsByAccount[scope] = fetched;
      _syncedPinterestAccounts.add(scope);
      if (!_demoAccounts) {
        _enqueuePersist(
          () => _repository!.saveCachedBoards(fetched, accountId: id),
        );
      }
      if (!silent) {
        _emitNotice(StudioNoticeKind.boardsSynced, arg1: '${fetched.length}');
      }
      return true;
    } catch (_) {
      if (stale()) return false;
      const safe = 'Could not sync Pinterest boards';
      _boardSyncErrors[scope] = safe;
      if (!silent) _emitNotice(StudioNoticeKind.boardsSyncFailed, arg1: safe);
      return false;
    } finally {
      if (identical(_syncingBoardAccounts[scope], token)) {
        _syncingBoardAccounts.remove(scope);
      }
      notifyListeners();
    }
  }

  // --- AI Caption & Hashtag Generation ---

  void _resetAiError() {
    _aiErrorMessage = null;
    _aiErrorCode = null;
    _aiRetryAfter = null;
  }

  void _failAi(VlmErrorCode code, String message, {Duration? retryAfter}) {
    _aiErrorCode = code;
    _aiErrorMessage = message;
    _aiRetryAfter = retryAfter;
    _emitNotice(StudioNoticeKind.aiFailed, arg1: message);
  }

  void clearAiError() {
    if (_aiErrorMessage == null) return;
    _resetAiError();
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
    if (aiLoading || _disposed || _applyingUpdate || _groups.isEmpty) return;
    final targetGroup = _activeDispatchGroup();
    if (targetGroup == null) return;
    final languages = {
      for (final platform in PlatformKind.values)
        platform: effectiveLanguageFor(targetGroup, platform),
    };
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
    _lastGeneration = null;
    _aiActiveTarget = target;
    _aiActivePlatform = targetPlatform;
    final route = activeAiRoute;
    _aiActiveModel = route.activeModel;
    _aiActiveGroupId = targetGroup.id;
    _aiActiveGroupTitle = targetGroup.title;
    _resetAiError();
    _aiPrepDone = 0;
    _aiPrepTotal = 0;

    try {
      final ordered = orderedPhotosOf(targetGroup);
      final preset = _settings.aiProviderPreset;
      if (preset == AiProviderPreset.finePostCloud) {
        _failAi(VlmErrorCode.invalidConfig, _aiStrings.aiCloudStage);
        return;
      }
      // The Local preset is never classified as external by resolveAiRoute.
      // Keep that promise even if someone pastes a hosted URL into Local.
      if (preset == AiProviderPreset.local &&
          !isLoopbackAiUrl(route.activeBaseUrl)) {
        _failAi(VlmErrorCode.invalidConfig, _aiStrings.aiLoopbackRequired);
        return;
      }
      if (_aiUrlInvalid || !validateAiBaseUrl(route.activeBaseUrl)) {
        _failAi(VlmErrorCode.invalidConfig, _aiStrings.aiUrlRequired);
        return;
      }
      if (_aiModelInvalid || !validateAiModel(route.activeModel)) {
        _failAi(VlmErrorCode.invalidConfig, _aiStrings.aiMetadataInvalid);
        return;
      }
      if (ordered.isNotEmpty &&
          !route.supportsVision &&
          _settings.aiHybridEnabled &&
          isCloudBackedLocalModel(_settings.aiLocalVisionModel)) {
        _failAi(VlmErrorCode.invalidConfig, _aiStrings.aiOfflineRequired);
        return;
      }
      if (ordered.isNotEmpty && !route.supportsVision && !route.canUseHybrid) {
        _failAi(VlmErrorCode.visionNotSupported, _aiStrings.aiVisionRequired);
        return;
      }
      if (groupNeedsExternalImagePrivacyNotice(targetGroup)) {
        _failAi(VlmErrorCode.invalidConfig, _aiStrings.aiConsentRequired);
        return;
      }
      final client = _vlmClient;
      if (client == null) {
        await _runDemoAiGeneration(
          targetGroup: targetGroup,
          languages: languages,
          target: target,
          targetPlatform: targetPlatform,
          token: token,
          delay: delay,
          hybrid: ordered.isNotEmpty && route.canUseHybrid,
          media: ordered,
        );
        return;
      }
      final selectedFrames = VlmFrameSelector.select(targetGroup, ordered);
      // The AI adapter validates and attaches each clip's cached JPEGs once.
      final videos = selectedFrames.where((item) => item.isVideo);
      if (videos.any(
        (clip) =>
            (clip.video?.keyframePaths.isEmpty ?? true) &&
            (clip.thumbnailPath?.trim().isEmpty ?? true),
      )) {
        throw const VlmException(
          VlmErrorCode.imagePrepFailed,
          'video_keyframes_missing',
        );
      }
      final photos = selectedFrames.where((item) => item.isPhoto).toList();
      final preparedImages = <List<int>>[];

      if (photos.isNotEmpty) {
        _aiStage = AiGenerationStage.preparingImages;
        _aiPrepDone = 0;
        _aiPrepTotal = photos.length;
        notifyListeners();

        for (final frame in photos) {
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

      final request = VlmGenerationRequest(
        group: targetGroup,
        images: preparedImages,
        localeCode:
            languages[targetPlatform ?? PlatformKind.telegram]!.primaryLanguage,
        platformLanguages: languages,
        exif: <ExifSummary>[for (final frame in selectedFrames) frame.exif],
        boards: boardsForGroup(targetGroup),
        target: target,
        targetPlatform: targetPlatform,
        totalMediaCount: ordered.length,
      );
      final result = await client.generateDrafts(
        videos.isEmpty ? request : request.withMediaItems(selectedFrames),
        token,
      );
      if (_disposed) return;
      if (token.isCancelled) {
        _emitNotice(StudioNoticeKind.aiCancelled);
        return;
      }

      _applyGeneratedDrafts(
        media: ordered,
        usage: result.usage,
        brief: route.canUseHybrid && ordered.isNotEmpty
            ? result.hybridSceneBrief
            : null,
        snapshot: targetGroup,
        languages: languages,
        incomingDrafts: result.drafts,
        target: target,
        targetPlatform: targetPlatform,
      );
    } on VlmException catch (error) {
      if (_disposed) return;
      if (error.isCancelled || token.isCancelled) {
        _emitNotice(StudioNoticeKind.aiCancelled);
      } else {
        final l = _aiStrings;
        final message = switch (error.code) {
          VlmErrorCode.rateLimited =>
            error.retryAfter == null
                ? l.aiRateLimited
                : l.aiRetryAfter(error.retryAfter!.inSeconds),
          VlmErrorCode.insufficientCredits => l.aiCredits,
          VlmErrorCode.visionNotSupported => l.aiVisionRequired,
          VlmErrorCode.unauthorized => l.aiUnauthorized,
          VlmErrorCode.unreachable => l.aiUnreachable,
          VlmErrorCode.timeout => l.aiTimeout,
          VlmErrorCode.invalidResponse ||
          VlmErrorCode.emptyResponse => l.aiBadResponse,
          VlmErrorCode.modelNotFound => l.aiModelMissing,
          VlmErrorCode.httpError =>
            error.statusCode == null
                ? l.aiUnexpected
                : l.aiHttpError(error.statusCode!),
          VlmErrorCode.imagePrepFailed =>
            error.messageSafe == 'video_keyframes_missing'
                ? error.messageSafe
                : l.aiPrepFailed,
          VlmErrorCode.invalidConfig => l.aiConfig,
          VlmErrorCode.cancelled => l.noticeAiCancelled,
        };
        _failAi(error.code, message, retryAfter: error.retryAfter);
      }
    } catch (_) {
      if (_disposed) return;
      if (token.isCancelled) {
        _emitNotice(StudioNoticeKind.aiCancelled);
      } else {
        final safeMessage = _aiStrings.aiUnexpected;
        _aiErrorMessage = safeMessage;
        _emitNotice(StudioNoticeKind.aiFailed, arg1: safeMessage);
      }
    } finally {
      _aiStage = AiGenerationStage.idle;
      _aiActiveTarget = VlmGenerationTarget.allPlatforms;
      _aiActivePlatform = null;
      _aiCancelToken = null;
      _aiActiveModel = '';
      _aiActiveGroupId = '';
      _aiActiveGroupTitle = '';
      _aiPrepDone = 0;
      _aiPrepTotal = 0;
      _aiHybridStep = 0;
      _aiHybridTotalSteps = 0;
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
          // The packaged demo PNGs are 800 px wide. Never use an unresized
          // fallback for an external vision request.
          if (activeAiRoute.externalImageHost == null) return assetBytes;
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
    required Map<PlatformKind, PlatformLanguageConfig> languages,
    required VlmGenerationTarget target,
    required PlatformKind? targetPlatform,
    required CancelToken token,
    required Duration? delay,
    required bool hybrid,
    required List<MediaItem> media,
  }) async {
    _aiStage = AiGenerationStage.generating;
    _emitNotice(
      StudioNoticeKind.aiGenerating,
      arg1: _aiActiveModel,
      stylePreset: targetGroup.stylePreset,
    );
    final effectiveDelay = delay ?? defaultAiDelay;
    final steps = hybrid ? 2 : 1;
    for (var step = 1; step <= steps; step++) {
      if (hybrid) {
        reportAiHybridStep(step, steps);
      } else {
        notifyListeners();
      }
      if (effectiveDelay > Duration.zero) {
        await Future.any<void>([
          Future<void>.delayed(effectiveDelay ~/ steps),
          token.onCancel,
        ]);
      }
      if (token.isCancelled || _disposed) break;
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
    final cleanHint = current.contextHint.trim().replaceAll(RegExp(r'\.$'), '');
    final hintPart = cleanHint.isNotEmpty ? ' — $cleanHint' : '';
    String demoText(
      PlatformKind platform,
      String Function(AppLocalizations) build, {
      bool tags = false,
    }) {
      final language = languages[platform]!;
      return [language.primaryLanguage, ?language.secondaryLanguage]
          .map(
            (code) => build(
              lookupAppLocalizations(Locale(code == 'ru' ? 'ru' : 'en')),
            ),
          )
          .join(tags ? ' ' : language.bilingualSeparator);
    }

    String style(AppLocalizations l) => switch (current.stylePreset) {
      CaptionStylePreset.editorial => l.styleEditorial,
      CaptionStylePreset.minimal => l.styleMinimal,
      CaptionStylePreset.storytelling => l.styleStorytelling,
      CaptionStylePreset.photojournalism => l.stylePhotojournalism,
      CaptionStylePreset.custom => l.styleCustom,
    };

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
          boardId: boardsForGroup(current).firstOrNull?.id,
        );

    final demoDrafts = <PlatformKind, PlatformDraft>{};
    if (target == VlmGenerationTarget.allPlatforms ||
        (target == VlmGenerationTarget.singlePlatform &&
            targetPlatform == PlatformKind.telegram)) {
      demoDrafts[PlatformKind.telegram] = tgDraft.copyWith(
        caption: demoText(PlatformKind.telegram, (l) {
          final originals =
              current.tgAttachOriginals && current.mediaIds.isNotEmpty
              ? ' ${l.aiDemoOriginals}'
              : '';
          return '[${style(l)}] ${l.aiDemoTelegram(current.title)}$hintPart.$exifNote$originals';
        }),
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
              : demoText(
                  PlatformKind.instagram,
                  (l) => '${current.title}$hintPart. ${l.aiDemoInstagram}',
                ),
          hashtags: <String>[
            '#finepost',
            ...parseHashtags(
              demoText(
                PlatformKind.instagram,
                (l) => l.aiDemoIgTags,
                tags: true,
              ),
            ),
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
              : demoText(
                  PlatformKind.pinterest,
                  (l) => '${current.title} — ${l.aiDemoPinTitle}',
                ),
          caption: target == VlmGenerationTarget.hashtagsOnly
              ? pinDraft.caption
              : demoText(
                  PlatformKind.pinterest,
                  (l) =>
                      '${l.aiDemoPin} · ${style(l)} — ${current.title}$hintPart.',
                ),
          hashtags: <String>[
            ...parseHashtags(
              demoText(
                PlatformKind.pinterest,
                (l) => l.aiDemoPinTags,
                tags: true,
              ),
            ),
          ],
        );
      }
    }

    final prompt = current.mediaIds.isEmpty
        ? 184
        : hybrid
        ? 286
        : 645;
    final completion = switch (target) {
      VlmGenerationTarget.allPlatforms => 218,
      VlmGenerationTarget.singlePlatform => 91,
      VlmGenerationTarget.hashtagsOnly => 32,
    };
    final usage = AiUsageMetrics(
      promptTokens: prompt,
      completionTokens: completion,
      totalTokens: prompt + completion,
      localVisionTokens: hybrid ? 472 : 0,
      durationMs: effectiveDelay.inMilliseconds,
      providerPreset: _settings.aiProviderPreset,
      modelUsed: _aiActiveModel,
      usedHybridPipeline: hybrid,
    );
    _applyGeneratedDrafts(
      media: media,
      usage: usage,
      brief: hybrid ? _aiStrings.aiDemoBrief(current.title) : null,
      snapshot: targetGroup,
      languages: languages,
      incomingDrafts: demoDrafts,
      target: target,
      targetPlatform: targetPlatform,
    );
  }

  void _applyGeneratedDrafts({
    required List<MediaItem> media,
    required AiUsageMetrics? usage,
    required String? brief,
    required PostGroup snapshot,
    required Map<PlatformKind, PlatformLanguageConfig> languages,
    required Map<PlatformKind, PlatformDraft> incomingDrafts,
    required VlmGenerationTarget target,
    required PlatformKind? targetPlatform,
  }) {
    final idx = _groups.indexWhere((g) => g.id == snapshot.id);
    if (idx == -1) return;
    final current = _groups[idx];
    // Discard stale results if photos in this group changed while AI ran.
    final dispatch = _dispatchGroup(current);
    if (dispatch.coverMediaId != snapshot.coverMediaId ||
        !listEquals(dispatch.mediaIds, snapshot.mediaIds) ||
        !listEquals(orderedPhotosOf(dispatch), media)) {
      return;
    }

    final merged = <PlatformKind, PlatformDraft>{...current.drafts};
    var changedAny = false;
    for (final entry in incomingDrafts.entries) {
      final platform = entry.key;
      if (languages[platform] != effectiveLanguageFor(current, platform)) {
        continue;
      }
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
                ? boardsForGroup(current).firstOrNull?.id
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
              existing.boardId == original.boardId &&
              existing.accountId == original.accountId &&
              boardsForGroup(current).any((b) => b.id == incoming.boardId)
          ? (incoming.boardId ?? existing.boardId)
          : existing.boardId;

      final nextDraft = existing.copyWith(
        caption: nextCaption,
        title: nextTitle,
        hashtags: nextHashtags,
        boardId: nextBoardId,
      );
      if (nextDraft != existing) {
        merged[platform] = _syncVariant(nextDraft);
        changedAny = true;
      }
    }

    if (!changedAny) return;
    _replaceGroup(current.copyWith(drafts: merged));
    _lastGeneration = (
      groupId: snapshot.id,
      cover: snapshot.coverMediaId,
      media: media,
      usage: usage,
      brief: brief,
    );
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

  Future<void> retryHistoryRun(
    String runId, {
    bool confirmUnknownOutcomes = false,
  }) => _retryHistoryRun(runId, confirmUnknownOutcomes: confirmUnknownOutcomes);

  PlatformAccount? legacyAccountFor(PlatformKind platform) {
    final account = accountsFor(platform).singleOrNull;
    return account?.id == _legacyIds[platform] ? account : null;
  }

  static bool matchesInstagramTarget(
    PublishTargetState target,
    PlatformAccount account,
  ) =>
      (target.destinationAddress == null ||
          target.destinationAddress!.trim() == account.externalId.trim()) &&
      (target.instagramAuthMode == null ||
          target.instagramAuthMode == account.instagramAuthMode);

  PublishTargetBinding _targetBinding(PostGroup group, PlatformKind platform) {
    final account = resolvedAccountOf(group, platform);
    final telegram = platform == PlatformKind.telegram;
    final pinterest = platform == PlatformKind.pinterest;
    final channel = telegram ? resolvedTelegramChannelOf(group) : null;
    final label = resolvedDestinationLabelOf(group, platform).trim();
    final instagram = platform == PlatformKind.instagram;
    final address = switch (platform) {
      PlatformKind.telegram =>
        channel?.channelId ?? _settings.telegramChannelId,
      PlatformKind.instagram =>
        account?.externalId ?? _settings.instagramUserId,
      PlatformKind.pinterest => '',
    };
    return PublishTargetBinding(
      accountId: account?.id,
      destinationId: telegram ? channel?.id : account?.id,
      destinationLabel: label.isEmpty ? null : label,
      destinationAddress: address.trim().isEmpty ? null : address.trim(),
      instagramAuthMode: instagram
          ? account?.instagramAuthMode ?? _settings.instagramAuthMode
          : null,
      boardId: pinterest ? group.drafts[platform]?.boardId : null,
      standardAccess: pinterest
          ? account?.standardAccess ?? _settings.pinterestStandardAccess
          : null,
    );
  }

  Future<void> publishActiveGroup({
    bool retryFailedOnly = false,
    bool confirmUnknownOutcomes = false,
    Duration? delay,
  }) async {
    if (_disposed || _applyingUpdate) return;
    if (isPublishingActiveGroup) return;
    final groupId = activeGroup.id;
    while (true) {
      final pending = _pendingVideoEdits(activeGroup);
      if (pending == null) break;
      if (!await pending ||
          _disposed ||
          _applyingUpdate ||
          activeGroup.id != groupId ||
          isPublishingActiveGroup) {
        return;
      }
    }
    final group = _activeDispatchGroup();
    if (group == null) return;
    if (!retryFailedOnly && hasBlockedVideoTarget(group)) {
      _emitNotice(StudioNoticeKind.videoBlocked);
      notifyListeners();
      return;
    }
    final eligible = PublishStateMachine.eligibleTargets(group);
    if (eligible.isEmpty) {
      _emitNotice(StudioNoticeKind.noTargets);
      notifyListeners();
      return;
    }

    final rawExistingRun = retryRunFor(group) ?? _publishRuns[group.id];
    final hasNewTargets =
        !retryFailedOnly &&
        eligible.any((p) => targetRunFor(group.id, p) == null);
    if (rawExistingRun?.scheduleId != null && !hasNewTargets) {
      return _retryHistoryRun(
        rawExistingRun!.id,
        confirmUnknownOutcomes: confirmUnknownOutcomes,
      );
    }
    // Never treat synthetic Stage 1-4 demo IDs as live confirmed posts.
    final existingRun =
        _publishEngine != null &&
            rawExistingRun != null &&
            _isDemoSyntheticRun(rawExistingRun)
        ? null
        : rawExistingRun;
    if ((existingRun == null || hasNewTargets) &&
        group.watermarkOverride?.validate() != null) {
      _emitNotice(StudioNoticeKind.invalidWatermark);
      notifyListeners();
      return;
    }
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
    String newRunId() {
      final random = Random.secure();
      final suffix = List.generate(
        8,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      return 'run_${now.toUtc().microsecondsSinceEpoch}_$suffix';
    }

    final initial = PublishStateMachine.planInitialRun(
      group,
      runId: newRunId(),
      targetBindings: {for (final p in eligible) p: _targetBinding(group, p)},
      now: now,
    );
    var run = initial;
    if (existingRun != null) {
      final retry = PublishStateMachine.planRetryFailed(
        existingRun,
        group,
        confirmUnknownOutcomes: confirmUnknownOutcomes,
        now: now,
      );
      final targets = {...retry.targets};
      for (final platform in eligible) {
        final previous = existingRun.targets[platform];
        if (previous == null && targetRunFor(group.id, platform) != null) {
          continue;
        }
        if (previous?.status == PublishTargetStatus.published) continue;
        if (previous == null || !previous.status.canRetry) {
          if (!retryFailedOnly) {
            targets[platform] = initial.targets[platform]!.copyWith(
              attemptCount: (previous?.attemptCount ?? 0) + 1,
            );
          }
        }
      }
      final queued = targets.values.any(
        (t) => t.status == PublishTargetStatus.queued,
      );
      run = existingRun.copyWith(
        targets: targets,
        tgAttachOriginals:
            !existingRun.targets.containsKey(PlatformKind.telegram) &&
                targets.containsKey(PlatformKind.telegram)
            ? initial.tgAttachOriginals
            : existingRun.tgAttachOriginals,
        completedAt: queued ? null : now,
      );
      if (!queued) {
        _emitNotice(StudioNoticeKind.noPending);
        notifyListeners();
        return;
      }
    }

    await _executePublish(
      group,
      run,
      existingRun,
      retryFailedOnly,
      delay,
      initial: hasNewTargets ? initial : null,
    );
  }

  Future<void> _executePublish(
    PostGroup group,
    PublishRun run,
    PublishRun? existingRun,
    bool retryFailedOnly,
    Duration? delay, {
    PublishRun? initial,
  }) async {
    final copies = DispatchCopies();
    final token = CancelToken();
    final done = Completer<void>();
    _publishing.add(done.future);
    final generations = Map.of(_accountGenerations);
    final unboundInstagramGeneration = _instagramGeneration(null);
    _publishCancelTokens[group.id] = token;
    notifyListeners();
    Future<void> dispatch(
      PublishRun plan,
      PublishRun? previous,
      PublishedPostSnapshot? snapshot,
    ) async {
      final prepared = await _prepareHistory(
        group,
        plan,
        previous,
        snapshot,
        copies,
      );
      if (prepared == null || _disposed) return;
      final (planned, frozen, photos) = prepared;
      final engine =
          _publishEngine ??
          (planned.scheduleId == null
              ? null
              : PublishEngine(publishers: const {}));
      if (engine != null) {
        // History may only now have resolved a legacy account. Use its
        // generation from the start of this attempt, before any async work.
        final instagramId = planned.targets[PlatformKind.instagram]?.accountId;
        final instagramGeneration = instagramId == null
            ? unboundInstagramGeneration
            : generations[instagramId] ?? 0;
        await runZoned(
          () => _publishWithEngine(
            engine,
            frozen,
            planned,
            photos,
            token,
            instagramGeneration,
          ),
          zoneValues: {
            this: generations,
            _publishingTier:
                planned.targets[PlatformKind.pinterest]?.standardAccess,
          },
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
    }

    try {
      if (existingRun == null) {
        await dispatch(run, null, null);
        return;
      }
      final snapshot = await historyController.loadSnapshot(existingRun.id);
      if (_disposed) return;
      if (!historyController.snapshotLoaded(existingRun.id)) {
        _persistenceError();
        return;
      }
      if (initial != null &&
          (existingRun.scheduleId != null ||
              await _needsFreshRun(group, existingRun, snapshot))) {
        // Keep retries on their original run. Never copy a successful target
        // into a new snapshot or dispatch it a second time.
        final retries = Map.of(run.targets)
          ..removeWhere((p, _) => !existingRun.targets.containsKey(p));
        if (retries.values.any((t) => t.status == PublishTargetStatus.queued)) {
          await dispatch(
            run.copyWith(
              targets: retries,
              tgAttachOriginals: existingRun.tgAttachOriginals,
            ),
            existingRun,
            snapshot,
          );
          if (_disposed || token.isCancelled) return;
        }
        final added = Map.of(initial.targets)
          ..removeWhere((p, _) => targetRunFor(group.id, p) != null);
        if (added.isNotEmpty) {
          await dispatch(initial.copyWith(targets: added), null, null);
        }
      } else {
        await dispatch(run, existingRun, snapshot);
      }
    } on WatermarkFailure catch (failure) {
      _emitNotice(StudioNoticeKind.invalidWatermark, arg1: failure.code);
    } finally {
      try {
        await copies.close();
      } on FileSystemException {
        _persistenceError();
      }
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

    historyController.upsertRun(run);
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

    _saveRun(run);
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

  void _rememberRun(PublishRun run) {
    final byPlatform = _targetRuns.putIfAbsent(run.groupId, () => {});
    for (final p in run.targets.keys) {
      final owner = byPlatform[p];
      if (owner == null ||
          owner.id == run.id ||
          run.createdAt.isAfter(owner.createdAt)) {
        byPlatform[p] = run;
      }
    }
    final current = _publishRuns[run.groupId];
    if (current == null ||
        current.id == run.id ||
        run.createdAt.isAfter(current.createdAt)) {
      _publishRuns[run.groupId] = run;
    }
  }

  void _saveRun(PublishRun run) {
    historyController.upsertRun(run);
    _enqueuePersist(() async {
      await _repository!.savePublishRun(run);
      if (run.scheduleId != null) await scheduleController.syncRetry(run);
    });
  }

  Future<PublishRun> _publishWithEngine(
    PublishEngine engine,
    PostGroup group,
    PublishRun plannedRun,
    List<MediaItem> photos,
    CancelToken token,
    int instagramGeneration, {
    bool scheduledDispatch = false,
  }) async {
    final activePlatforms = <PlatformKind>[
      for (final entry in plannedRun.targets.entries)
        if (entry.value.status == PublishTargetStatus.queued) entry.key,
    ];
    if (activePlatforms.isEmpty) {
      _emitNotice(StudioNoticeKind.noPending);
      notifyListeners();
      return plannedRun;
    }

    var checkpoint = plannedRun;
    notifyListeners();
    final finalRun = await engine.execute(
      run: plannedRun,
      group: group,
      mediaItems: photos,
      cancelToken: token,
      skipOversizedTelegramOriginals:
          historyController
              .snapshotFor(plannedRun.id)
              ?.skipOversizedTelegramOriginals ??
          skipOversizedTelegramOriginalsFor(group.id),
      onUpdate: (updatedRun) {
        const ig = PlatformKind.instagram;
        final wasPublishing = historyController
            .runById(plannedRun.id)
            ?.targets[ig]
            ?.status
            .isInFlight;
        if (wasPublishing == true &&
            updatedRun.targets[ig]?.errorCode == 'ig_token_revoked') {
          markInstagramTokenRevoked(
            accountId: updatedRun.targets[ig]?.accountId,
            expectedGeneration: instagramGeneration,
          );
        }
        historyController.upsertRun(updatedRun);
        // A final request can reach the platform before we receive its ID.
        // Checkpoint that phase even for publishers without a resumable upload.
        if (updatedRun.targets.entries.any((entry) {
          final previous = checkpoint.targets[entry.key]!;
          final target = entry.value;
          return target.intermediateUploadId != previous.intermediateUploadId ||
              !listEquals(
                target.effectiveRemotePostIds,
                previous.effectiveRemotePostIds,
              ) ||
              (target.status != previous.status &&
                  (target.status == PublishTargetStatus.publishing ||
                      target.status == PublishTargetStatus.postActions));
        })) {
          checkpoint = updatedRun;
          _enqueuePersist(() => _repository!.savePublishRun(updatedRun));
        }
        notifyListeners();
      },
    );

    if (!scheduledDispatch) _saveRun(finalRun);
    _recordPublishedHashes(group, finalRun, activePlatforms, photos);
    if (_disposed || scheduledDispatch) return finalRun;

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
    return finalRun;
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
    final providerChanged = next.aiProviderPreset != _settings.aiProviderPreset;
    if (providerChanged) {
      _aiUrlInvalid = _aiModelInvalid = false;
    }
    if (next == _settings) return;
    final uri = Uri.tryParse(next.r2PublicBaseUrl);
    if (uri == null ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      _persistenceError();
      return;
    }
    for (final value in [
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

  // A legacy settings row can predate validation or the matching Vault key.
  void _removeAiCredentialConflicts() {
    String clean(String value) =>
        _fingerprints.containsSecret(value) ||
            (value.contains('%') &&
                validateAiBaseUrl(value) &&
                _fingerprints.containsSecret(Uri.decodeComponent(value)))
        ? ''
        : value;
    final s = _settings;
    final next = s.copyWith(
      aiBaseUrl: clean(s.aiBaseUrl),
      customAiBaseUrl: clean(s.customAiBaseUrl),
      aiModel: clean(s.aiModel),
      openRouterModel: clean(s.openRouterModel),
      customAiModel: clean(s.customAiModel),
      aiLocalVisionModel: clean(s.aiLocalVisionModel),
    );
    if (next != s) {
      _settings = next;
      _invalidateConnection(ConnectionServiceKind.ai);
      _persistSettings();
    }
  }

  bool _acceptAiInput(String value, {bool url = false}) {
    final valid =
        (value.isEmpty ||
            (url ? validateAiBaseUrl(value) : validateAiModel(value))) &&
        !SecretKeys.isSecretKey(value) &&
        !_fingerprints.containsSecret(value) &&
        (!url ||
            !value.contains('%') ||
            !_fingerprints.containsSecret(Uri.decodeComponent(value)));
    final previous = url ? _aiUrlInvalid : _aiModelInvalid;
    if (url) {
      _aiUrlInvalid = !valid;
    } else {
      _aiModelInvalid = !valid;
    }
    if (!valid) {
      _invalidateConnection(ConnectionServiceKind.ai);
      notifyListeners();
    } else if (previous) {
      notifyListeners();
    }
    return valid;
  }

  void setAiBaseUrl(String url) {
    if (_acceptAiInput(url, url: true)) {
      _updateSettings(
        _settings.copyWith(aiBaseUrl: url),
        ConnectionServiceKind.ai,
      );
    }
  }

  // These options change generation, but the model list belongs to the
  // endpoint and credentials and is still valid.
  void _updateAiOptions(AppSettings next) {
    if (next == _settings) return;
    _aiCancelToken?.cancel();
    _lastGeneration = null;
    _resetAiError();
    _updateSettings(next);
  }

  void setAiModel(String model) {
    if (_acceptAiInput(model) && model.isNotEmpty) {
      _updateAiOptions(_settings.copyWith(aiModel: model));
    }
  }

  void setAiProviderPreset(AiProviderPreset preset) => _updateSettings(
    _settings.copyWith(aiProviderPreset: preset),
    ConnectionServiceKind.ai,
  );

  void applyLocalAiServerPreset(String baseUrl) {
    if (_acceptAiInput(baseUrl, url: true)) {
      _updateSettings(
        _settings.copyWith(
          aiProviderPreset: AiProviderPreset.local,
          aiBaseUrl: baseUrl,
        ),
        ConnectionServiceKind.ai,
      );
    }
  }

  void setOpenRouterModel(String model) {
    if (_acceptAiInput(model) && model.isNotEmpty) {
      _updateAiOptions(_settings.copyWith(openRouterModel: model));
    }
  }

  void setOpenRouterCustomSupportsVision(bool value) => _updateAiOptions(
    _settings.copyWith(openRouterCustomSupportsVision: value),
  );

  void setCustomAiBaseUrl(String url) {
    if (_acceptAiInput(url, url: true)) {
      _updateSettings(
        _settings.copyWith(customAiBaseUrl: url),
        ConnectionServiceKind.ai,
      );
    }
  }

  void setCustomAiModel(String model) {
    if (_acceptAiInput(model)) {
      _updateAiOptions(_settings.copyWith(customAiModel: model));
    }
  }

  void setCustomAiSupportsVision(bool value) =>
      _updateAiOptions(_settings.copyWith(customAiSupportsVision: value));

  void setAiHybridEnabled(bool value) =>
      _updateAiOptions(_settings.copyWith(aiHybridEnabled: value));

  void setAiLocalVisionModel(String model) {
    if (_acceptAiInput(model)) {
      _updateAiOptions(_settings.copyWith(aiLocalVisionModel: model));
    }
  }

  void setAiCloudImagePrivacyAccepted(bool value) =>
      _updateAiOptions(_settings.copyWith(aiCloudImagePrivacyAccepted: value));

  void setTelegramConfig({String? channelId, String? discussionGroupId}) {
    _checkMetadata([?channelId, ?discussionGroupId]);
    final next = _settings.copyWith(
      telegramChannelId: channelId,
      telegramDiscussionGroupId:
          discussionGroupId ??
          (channelId != null &&
                  channelId.trim() != _settings.telegramChannelId.trim()
              ? ''
              : null),
    );
    if (next == _settings) return;
    _updateSettings(next, ConnectionServiceKind.telegram);
    if (_settings != next) return;
    final bot = _ensureLegacyAccount(PlatformKind.telegram);
    _syncLegacyChannel(bot);
    notifyListeners();
  }

  void setInstagramConfig({
    String? userId,
    String? appId,
    InstagramAuthMode? authMode,
  }) {
    final mode = authMode ?? _settings.instagramAuthMode;
    final id = userId ?? _settings.instagramUserId;
    if (mode == InstagramAuthMode.facebookBusinessSystemUser &&
        !isInstagramAccountId(id)) {
      return;
    }
    _checkMetadata([id, ?appId]);
    final account = _ensureLegacyAccount(PlatformKind.instagram);
    updateAccount(
      account.copyWith(
        externalId: id.trim(),
        appId: appId,
        instagramAuthMode: mode,
      ),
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
    _checkMetadata([?appId]);
    final next = _settings.copyWith(
      pinterestAppId: appId,
      pinterestStandardAccess: standardAccess,
    );
    if (next == _settings) return;
    final tierChanged =
        next.pinterestStandardAccess != _settings.pinterestStandardAccess;
    _updateSettings(next, ConnectionServiceKind.pinterest);
    if (_settings != next) return;
    if (tierChanged) _resetPinterestBoards(null);
    final account = _ensureLegacyAccount(PlatformKind.pinterest);
    updateAccount(
      account.copyWith(
        appId: next.pinterestAppId,
        standardAccess: next.pinterestStandardAccess,
      ),
    );
    notifyListeners();
  }

  void _resetPinterestBoards(String? accountId) {
    final scope = accountId ?? '';
    _syncingBoardAccounts.remove(scope)?.cancel();
    _boardSyncErrors.remove(scope);
    _syncedPinterestAccounts.remove(scope);
    _boardsByAccount.remove(scope);
    if (!_demoAccounts) {
      _enqueuePersist(
        () => _repository!.saveCachedBoards(const [], accountId: accountId),
      );
    }
  }

  void _invalidateConnection(ConnectionServiceKind service) {
    _connectionResults.remove(service);
    if (service == ConnectionServiceKind.ai) {
      _aiProbeRevision++;
      _lastGeneration = null;
      _testingServices.remove(service);
      _aiCancelToken?.cancel();
      _discoveredAiModels = const [];
      _resetAiError();
    } else if (_testingServices.contains(service)) {
      _invalidatedTests.add(service);
    }
  }

  Future<bool> saveSecret(String key, String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return false;
    return _changeSecret(key, trimmed);
  }

  Future<bool> clearSecret(String key) => _changeSecret(key, null);

  static ConnectionServiceKind _serviceFor(PlatformKind platform) =>
      ConnectionServiceKind.values.byName(platform.name);

  int accountSecretGeneration(String accountId) =>
      _accountGenerations[accountId] ?? 0;

  void _bumpGeneration(ConnectionServiceKind service, String? accountId) {
    _secretGenerations[service] = secretGeneration(service) + 1;
    if (accountId == null) return;
    _accountGenerations[accountId] = accountSecretGeneration(accountId) + 1;
    _accountResults.remove(accountId);
    for (final c in telegramChannelsForBot(accountId)) {
      _accountResults.remove('ch:${c.id}');
    }
  }

  bool hasAccountSecret(
    PlatformKind platform,
    String accountId, {
    String? key,
  }) {
    final account = _account(platform, accountId);
    if (account == null) return false;
    final legacy =
        key ??
        switch (platform) {
          PlatformKind.telegram => SecretKeys.telegramBotToken,
          PlatformKind.instagram => SecretKeys.instagramTokenFor(
            account.instagramAuthMode,
          ),
          PlatformKind.pinterest => SecretKeys.pinterestAccessToken,
        };
    final scoped = SecretKeys.all.contains(legacy)
        ? _scopedKey(legacy, accountId)
        : legacy;
    return SecretKeys.keysForAccount(platform, accountId).contains(scoped) &&
        (hasSecret(scoped) ||
            (_legacyIds[platform] == accountId &&
                hasSecret(_legacyKey(scoped))));
  }

  // Publishers and connection checks share the same fallback policy.
  Future<String> readAccountSecret(
    PlatformAccount? account,
    String legacyKey,
  ) async {
    if (!SecretKeys.all.contains(legacyKey)) return '';
    if (account == null || account.id.startsWith('demo_')) return '';
    final id = account.id;
    if (account.platform == PlatformKind.instagram &&
        legacyKey != SecretKeys.instagramAppSecret &&
        (legacyKey != SecretKeys.instagramTokenFor(account.instagramAuthMode) ||
            accountById(id)?.instagramAuthMode != account.instagramAuthMode)) {
      return '';
    }
    if (_account(account.platform, id) == null ||
        !legacyKey.startsWith('${account.platform.name}.')) {
      return '';
    }
    final snapshot = _requestGenerations;
    final generation = snapshot == null
        ? accountSecretGeneration(id)
        : snapshot[id] ?? 0;
    // A concurrent config read must not see the middle of a rotation.
    if (account.platform == PlatformKind.pinterest) await _vaultTail;
    var value = await _secret(_scopedKey(legacyKey, id));
    if (value.isEmpty &&
        _legacyIds[account.platform] == id &&
        hasSecret(legacyKey)) {
      value = await _secret(legacyKey);
    }
    if (_disposed ||
        !_accounts.containsKey(id) ||
        generation != accountSecretGeneration(id)) {
      throw StateError('Account changed while reading credentials');
    }
    return value;
  }

  Future<T> _queueVault<T>(Future<T> Function() task) {
    final run = _vaultTail.then((_) => task());
    _vaultTail = run.then<void>(
      (_) {},
      onError: (Object _) => _persistenceError(),
    );
    return run;
  }

  Future<void> _migrateLegacyKeys(PlatformKind platform) async {
    final vault = _secretVault;
    if (vault == null) return;
    final id = _legacyIds[platform]!;
    if (_account(platform, id) == null) return;
    for (final scoped in SecretKeys.keysForAccount(platform, id)) {
      final legacy = _legacyKey(scoped);
      if (!hasSecret(legacy)) continue;
      try {
        final value = await vault.read(legacy);
        if (value == null || value.isEmpty) continue;
        final existing = await vault.read(scoped);
        if (existing == null || existing.isEmpty) {
          await vault.write(scoped, value);
        }
        // A different scoped value may have been rotated independently.
        // Never overwrite it or discard an unverified legacy credential.
        if (await vault.read(scoped) != value) {
          _persistenceError();
          continue;
        }
        _savedSecretKeys.add(scoped);
        await vault.delete(legacy);
        _savedSecretKeys.remove(legacy);
      } catch (_) {
        _persistenceError();
      }
    }
  }

  Future<void> _writeCredential(
    String legacyKey,
    PlatformAccount? account,
    String? value,
  ) async {
    final vault = _secretVault!;
    Future<void> write(String key) async {
      if (value == null) {
        await vault.delete(key);
        _savedSecretKeys.remove(key);
      } else {
        _fingerprints.remember(value);
        await vault.write(key, value);
        _savedSecretKeys.add(key);
      }
    }

    if (account == null) {
      await write(legacyKey);
      return;
    }
    if (account.id.startsWith('demo_')) throw StateError('Demo account');
    await write(_scopedKey(legacyKey, account.id));
  }

  Future<bool> _changeSecret(String key, String? value) {
    if (!SecretKeys.isSecretKey(key) || _disposed) return Future.value(false);
    if (_secretVault == null) {
      _persistenceError();
      return Future.value(false);
    }
    final legacy = SecretKeys.all.contains(key);
    final parts = key.split('.');
    final platform = PlatformKind.values
        .where((p) => p.name == parts.first)
        .firstOrNull;
    final demo =
        platform != null &&
        !legacy &&
        _demoAccounts &&
        _account(platform, parts[2]) != null;
    final account = platform == null
        ? null
        : legacy || demo
        ? _ensureLegacyAccount(platform)
        : _account(platform, parts[2]);
    if (account != null && account.id.startsWith('demo_')) {
      return Future.value(false);
    }
    if (platform != null && account == null) return Future.value(false);
    final service = platform != null
        ? _serviceFor(platform)
        : key == SecretKeys.aiApiKey ||
              key == SecretKeys.openRouterApiKey ||
              key == SecretKeys.customAiApiKey
        ? ConnectionServiceKind.ai
        : ConnectionServiceKind.staging;
    // Only account-scoped keys need conversion. AI provider keys are already
    // canonical and must never collapse to the Local key.
    final legacyKey = legacy ? key : _legacyKey(key);
    final marker = SecretKeys.aiOriginKey(key);
    final origin = marker == null ? null : _keyOrigin(_settings, key);
    if (value != null && marker != null && (origin!.isEmpty || _aiUrlInvalid)) {
      return Future.value(false);
    }
    if (value != null) {
      _fingerprints.remember(value);
      _removeAiCredentialConflicts();
    }
    if (service == ConnectionServiceKind.ai) {
      _invalidateConnection(service);
      notifyListeners();
    }
    return _queueVault(() async {
      if (_disposed ||
          (account != null && !_accounts.containsKey(account.id))) {
        return false;
      }
      try {
        if (marker != null && value != null) {
          final binding = _binding(origin!, value);
          await _secretVault!.write(marker, binding);
          _aiOrigins.remove(key);
          if (await _secretVault!.read(marker).timeout(_vaultReadTimeout) !=
              binding) {
            _persistenceError();
            return false;
          }
        }
        await _writeCredential(legacyKey, account, value);
        if (marker != null) {
          if (value == null) {
            _aiOrigins.remove(key);
            await _secretVault!.delete(marker);
          } else {
            _aiOrigins[key] = origin;
          }
          if (origin != _keyOrigin(_settings, key)) {
            if (!_disposed) notifyListeners();
            return false;
          }
        }
        // Only an explicit clear may remove an unmigrated credential.
        if (value == null &&
            account != null &&
            _legacyIds[account.platform] == account.id &&
            hasSecret(legacyKey)) {
          await _secretVault!.delete(legacyKey);
          _savedSecretKeys.remove(legacyKey);
        }
      } catch (_) {
        _persistenceError();
        return false;
      }
      if (_disposed ||
          (account != null && !_accounts.containsKey(account.id))) {
        return false;
      }
      _bumpGeneration(service, account?.id);
      if (platform == PlatformKind.instagram &&
          legacyKey ==
              SecretKeys.instagramTokenFor(
                accountById(account!.id)!.instagramAuthMode,
              )) {
        _setExpiry(
          PlatformKind.instagram,
          account.id,
          value == null ||
                  legacyKey == SecretKeys.instagramSystemUserAccessToken
              ? ''
              : DateTime.now()
                    .toUtc()
                    .add(const Duration(days: 55))
                    .toIso8601String(),
        );
      } else if (legacyKey == SecretKeys.pinterestAccessToken ||
          legacyKey == SecretKeys.pinterestRefreshToken) {
        _setExpiry(PlatformKind.pinterest, account!.id, '');
        _resetPinterestBoards(account.id);
        if (account.id == defaultAccountFor(PlatformKind.pinterest)?.id) {
          _resetPinterestBoards(null);
        }
      }
      if (account == null ||
          defaultAccountFor(account.platform)?.id == account.id) {
        _invalidateConnection(service);
      }
      _emitNotice(
        value == null
            ? StudioNoticeKind.secretCleared
            : StudioNoticeKind.secretSaved,
      );
      notifyListeners();
      return true;
    });
  }

  Future<String> _secret(String key) async =>
      await _secretVault?.read(key) ?? '';

  Future<ConnectionCheckResult> testAiConnection() {
    final revision = _aiProbeRevision;
    return _testConnection(ConnectionServiceKind.ai, (tester, settings) async {
      final preset = settings.aiProviderPreset;
      final baseUrl = activeAiRoute.activeBaseUrl;
      final key = SecretKeys.aiApiKeyFor(preset);
      if (key == null || _aiUrlInvalid || !validateAiBaseUrl(baseUrl)) {
        return ConnectionCheckResult(
          ok: false,
          messageSafe: '',
          metadata: {
            'errorCode': key == null
                ? 'cloudUnavailable'
                : preset == AiProviderPreset.local && !_aiUrlInvalid
                ? 'localRequired'
                : 'invalidUrl',
          },
        );
      }
      final String credential;
      try {
        credential = await readAiCredential(
          settings,
          key,
          _secret,
        ).timeout(_vaultReadTimeout);
      } on TimeoutException {
        return ConnectionCheckResult(
          ok: false,
          messageSafe: '',
          metadata: const {'errorCode': 'timeout'},
        );
      }
      if (_disposed || revision != _aiProbeRevision) {
        return ConnectionCheckResult(ok: false, messageSafe: '');
      }
      final apiKey = credential.isEmpty ? null : credential;
      return tester is AiProviderConnectionTester
          ? tester.testAi(baseUrl: baseUrl, apiKey: apiKey, preset: preset)
          : tester.testAi(baseUrl: baseUrl, apiKey: apiKey);
    });
  }

  bool isTestingAccount(String targetKey) =>
      _testingAccounts.contains(targetKey);
  ConnectionCheckResult? accountConnectionResult(String targetKey) =>
      _accountResults[targetKey];

  int _instagramGeneration(String? id) => id == null
      ? secretGeneration(ConnectionServiceKind.instagram)
      : accountSecretGeneration(id);

  void markInstagramTokenRevoked({
    String? accountId,
    required int expectedGeneration,
  }) {
    const service = ConnectionServiceKind.instagram;
    if (_disposed || _instagramGeneration(accountId) != expectedGeneration) {
      return;
    }
    final primary = defaultAccountFor(PlatformKind.instagram)?.id;
    final id = accountId ?? primary;
    if (id != null && _account(PlatformKind.instagram, id) == null) return;
    _bumpGeneration(service, id);
    final result = ConnectionCheckResult(
      ok: false,
      messageSafe: 'Instagram token expired or revoked',
      metadata: const {'code': 'ig_token_revoked'},
    );
    if (id != null) _accountResults[id] = result;
    if (id == primary) {
      _invalidateConnection(service);
      _connectionResults[service] = result;
    }
    notifyListeners();
  }

  Future<ConnectionCheckResult> testTelegramConnection() {
    final channel = defaultTelegramChannel;
    return channel == null
        ? _testDefaultAccount(PlatformKind.telegram)
        : testTelegramChannelConnection(channel.id);
  }

  Future<ConnectionCheckResult> testInstagramConnection() =>
      _testDefaultAccount(PlatformKind.instagram);
  Future<ConnectionCheckResult> testPinterestConnection() =>
      _testDefaultAccount(PlatformKind.pinterest);

  Future<ConnectionCheckResult> _testDefaultAccount(PlatformKind platform) =>
      testAccountConnection(
        (defaultAccountFor(platform) ?? _ensureLegacyAccount(platform)).id,
      );

  Future<ConnectionCheckResult> testAccountConnection(String accountId) =>
      _probeAccount(accountById(accountId));

  Future<ConnectionCheckResult> testTelegramChannelConnection(
    String channelId,
  ) {
    final channel = telegramChannelById(channelId);
    return _probeAccount(accountById(channel?.accountId), channel);
  }

  Future<ConnectionCheckResult> _probeAccount(
    PlatformAccount? account, [
    TelegramChannel? channel,
  ]) async {
    final failure = ConnectionCheckResult(ok: false, messageSafe: '');
    if (account == null || _disposed) return failure;
    final id = account.id;
    final key = channel == null ? id : 'ch:${channel.id}';
    if (!_testingAccounts.add(key)) return failure;
    final service = _serviceFor(account.platform);
    bool isDefault() => channel == null
        ? defaultAccountFor(account.platform)?.id == id
        : defaultTelegramChannel?.id == channel.id;
    final generation = accountSecretGeneration(id);
    _accountResults.remove(key);
    if (isDefault()) _connectionResults.remove(service);
    notifyListeners();
    ConnectionCheckResult result;
    Future<String> read(String legacy) => readAccountSecret(account, legacy);
    try {
      final tester = _connectionTester;
      result = tester == null
          ? failure
          : await switch (account.platform) {
              PlatformKind.telegram => tester.testTelegram(
                botToken: await read(SecretKeys.telegramBotToken),
                channelId: channel?.channelId ?? '',
              ),
              PlatformKind.instagram => tester.testInstagram(
                authMode: account.instagramAuthMode,
                accessToken: await read(
                  SecretKeys.instagramTokenFor(account.instagramAuthMode),
                ),
                userId: account.externalId,
              ),
              PlatformKind.pinterest => tester.testPinterest(
                accessToken: await read(SecretKeys.pinterestAccessToken),
                appSecret: await read(SecretKeys.pinterestAppSecret),
                appId: account.appId,
                standardAccess: account.standardAccess,
              ),
            };
    } catch (_) {
      result = failure;
    }
    _testingAccounts.remove(key);
    final current = accountById(id);
    if (_disposed ||
        generation != accountSecretGeneration(id) ||
        current == null ||
        current.appId != account.appId ||
        current.instagramAuthMode != account.instagramAuthMode ||
        current.externalId != account.externalId ||
        current.standardAccess != account.standardAccess ||
        (channel != null && telegramChannelById(channel.id) != channel)) {
      notifyListeners();
      return failure;
    }
    final data = result.metadata;
    final externalId =
        data['instagramUserId'] ?? data['externalId'] ?? data['id'];
    if (result.ok &&
        current.platform == PlatformKind.instagram &&
        current.externalId.isNotEmpty &&
        externalId != null &&
        externalId != current.externalId) {
      result = ConnectionCheckResult(
        ok: false,
        messageSafe: 'Instagram Account ID mismatch',
        metadata: const {'code': 'ig_account_mismatch'},
      );
    }
    if (result.ok) {
      final user = (data['botUsername'] ?? data['username'] ?? '').trim();
      final updated = current.copyWith(
        handle: user.isEmpty
            ? null
            : user.startsWith('@')
            ? user
            : '@$user',
        externalId: externalId,
      );
      if (updated != current) {
        if (account.platform == PlatformKind.instagram &&
            updated.externalId != current.externalId) {
          _bumpGeneration(service, id);
        }
        _storeAccount(updated);
        if (account.platform == PlatformKind.instagram && isDefault()) {
          _mirrorAccount(account.platform);
        }
      }
      if (channel != null) {
        final next = channel.copyWith(
          label:
              channel.label.trim().isEmpty || channel.label == channel.channelId
              ? data['channelTitle']
              : null,
          discussionGroupId: data['discussionGroupId'] ?? '',
        );
        if (next != channel) {
          _storeChannel(next);
          if (isDefault()) _mirrorChannel();
        }
      }
      if (account.platform == PlatformKind.pinterest &&
          data['mode'] != 'app_only') {
        unawaited(syncPinterestBoards(accountId: id, silent: true));
      }
    }
    _accountResults[key] = result;
    if (isDefault()) _connectionResults[service] = result;
    _emitNotice(
      result.ok
          ? StudioNoticeKind.connectionOk
          : StudioNoticeKind.connectionFailed,
    );
    notifyListeners();
    return result;
  }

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

  Future<ConnectionCheckResult> _testConnection(
    ConnectionServiceKind service,
    Future<ConnectionCheckResult> Function(ServiceConnectionTester, AppSettings)
    probe,
  ) async {
    final failure = ConnectionCheckResult(ok: false, messageSafe: '');
    if (_disposed || !_testingServices.add(service)) return failure;
    final revision = _aiProbeRevision;
    if (service != ConnectionServiceKind.ai) _connectionResults.remove(service);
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
    if (service == ConnectionServiceKind.ai && revision != _aiProbeRevision) {
      return failure;
    }
    _testingServices.remove(service);
    if (_disposed) return result;
    if (_invalidatedTests.remove(service) ||
        secretGeneration(service) != startGen) {
      notifyListeners();
      return failure;
    }
    final previousVision = service == ConnectionServiceKind.ai
        ? activeAiRoute.supportsVision
        : null;
    _connectionResults[service] = result;
    if (service == ConnectionServiceKind.ai) {
      if (_settings.aiProviderPreset == AiProviderPreset.openRouter &&
          activeAiRoute.supportsVision != previousVision) {
        _aiCancelToken?.cancel();
        _lastGeneration = null;
      }
      _discoveredAiModels = result.ok
          ? result.discoveredModels
                .where(
                  (id) =>
                      validateAiModel(id) && !_fingerprints.containsSecret(id),
                )
                .toList()
          : const [];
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
      targetDestinations: {
        for (final t in run.targets.values)
          if (t.destinationLabel?.trim().isNotEmpty ?? false)
            t.platform: t.destinationLabel!.trim(),
      },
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
            accountId: target.accountId,
            destinationId: target.destinationId,
            destinationLabel: target.destinationLabel,
            publishedAt: target.updatedAt,
            remoteUrl: target.remoteUrl,
          ),
        );
      }
    }
    if (records.isEmpty) return;
    _publishedHashes.addAll(records);
    _refreshDuplicates(_groups);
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
      final confirmed = target.effectiveRemotePostIds.isNotEmpty;
      final uncertain =
          !confirmed &&
          (target.intermediateUploadId != null ||
              target.status == PublishTargetStatus.publishing ||
              target.status == PublishTargetStatus.postActions ||
              target.errorCode == 'outcome_unknown');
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
          errorCode: uncertain ? 'outcome_unknown' : 'interrupted',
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
  }) => _inheritTargets(<PlatformKind, PlatformDraft>{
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
      pinterestAllPhotos: pinterestAllPhotos,
    ),
  });

  void _seedDemoData() {
    _demoAccounts = true;
    for (final account in const [
      PlatformAccount(
        id: 'demo_tg_bot_main',
        platform: PlatformKind.telegram,
        label: 'Main Bot',
        handle: '@finepost_bot',
        isDefault: true,
      ),
      PlatformAccount(
        id: 'demo_tg_bot_work',
        platform: PlatformKind.telegram,
        label: 'Studio Bot',
        handle: '@studio_deliver_bot',
        sortOrder: 1,
      ),
      PlatformAccount(
        id: 'demo_ig_street',
        platform: PlatformKind.instagram,
        label: 'Street',
        handle: '@alex.street',
        isDefault: true,
      ),
      PlatformAccount(
        id: 'demo_ig_portraits',
        platform: PlatformKind.instagram,
        label: 'Portraits',
        handle: '@alex.portraits',
        sortOrder: 1,
      ),
      PlatformAccount(
        id: 'demo_pin_main',
        platform: PlatformKind.pinterest,
        label: 'Alex Pins',
        handle: '@alex_pins',
        standardAccess: true,
        isDefault: true,
      ),
      PlatformAccount(
        id: 'demo_pin_client',
        platform: PlatformKind.pinterest,
        label: 'Client Boards',
        handle: '@client_boards',
        sortOrder: 1,
      ),
    ]) {
      _accounts[account.id] = account;
    }
    for (final channel in const [
      TelegramChannel(
        id: 'demo_tg_ch_street',
        accountId: 'demo_tg_bot_main',
        channelId: '@street_daily',
        label: 'Street Daily',
        discussionGroupId: '-100192837455',
        isDefault: true,
      ),
      TelegramChannel(
        id: 'demo_tg_ch_bw',
        accountId: 'demo_tg_bot_main',
        channelId: '@bw_film',
        label: 'B&W Film Log',
        sortOrder: 1,
      ),
      TelegramChannel(
        id: 'demo_tg_ch_archive',
        accountId: 'demo_tg_bot_work',
        channelId: '-100204819200',
        label: 'Private Archive',
        sortOrder: 2,
      ),
    ]) {
      _channels[channel.id] = channel;
    }
    for (final preset in const [
      AccountPreset(
        id: 'demo_preset_street',
        name: 'Street Brand',
        telegramChannelId: 'demo_tg_ch_street',
        instagramAccountId: 'demo_ig_street',
        pinterestAccountId: 'demo_pin_main',
      ),
      AccountPreset(
        id: 'demo_preset_personal',
        name: 'Personal Diary',
        sortOrder: 1,
        telegramChannelId: 'demo_tg_ch_bw',
        instagramAccountId: 'demo_ig_portraits',
        pinterestAccountId: 'demo_pin_client',
      ),
    ]) {
      _presets[preset.id] = preset;
    }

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

    _groups = [
      for (final group in [g1, g2, g3])
        group.copyWith(drafts: _inheritTargets(group.drafts)),
    ];
    for (final group in _groups) {
      _rememberTemplate(group);
    }
    _rememberTemplate(gSplitTemplate);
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
    scheduleController.dispose();
    historyController.dispose();
    _aiCancelToken?.cancel();
    _importCancelToken?.cancel();
    for (final edit in _video.pending.values) {
      edit.token.cancel();
    }
    _siglipDownloadCancelToken?.cancel();
    for (final token in _syncingBoardAccounts.values) {
      token.cancel();
    }
    for (final token in _publishCancelTokens.values) {
      token.cancel();
    }
    _publishCancelTokens.clear();
    super.dispose();
  }
}
