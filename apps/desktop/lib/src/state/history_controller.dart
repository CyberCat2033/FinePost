import 'dart:async';
import 'dart:io';

import 'package:finepost_domain/finepost_domain.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

part 'history_demo.dart';

enum HistoryStatusFilter { all, published, issues }

enum HistoryChartMetric { views, likes, saves, interactions }

bool hasPublishedPost(PublishTargetState target) =>
    target.status == PublishTargetStatus.published ||
    target.status == PublishTargetStatus.partialFailed;

PublishedMediaSnapshot? historyCover(
  PublishRun? run,
  List<PublishedMediaSnapshot> frames,
) =>
    frames
        .where(
          (m) =>
              (m.previewPath != null &&
                  m.previewPath == run?.coverPreviewPath) ||
              (m.artAssetPath != null &&
                  m.artAssetPath == run?.coverArtAssetPath),
        )
        .firstOrNull ??
    frames.firstOrNull;

const _analyticsCodes = {
  'tg_embed_and_subscribers',
  'tg_private_views_unavailable',
  'tg_embed_views_unavailable',
  'tg_legacy_channel_unknown',
  'ig_insights_permission_missing',
  'ig_permission_denied',
  'ig_token_revoked',
  'ig_insights_unavailable',
  'pin_sandbox_no_analytics',
  'pin_partial_metrics',
  'pin_permission_denied',
  'pin_token_persistence_failed',
  'analytics_provider_unavailable',
  'analytics_config_missing',
  'analytics_refresh_failed',
  'analytics_cancelled',
};

String? _safeCode(String? code) =>
    code == null || _analyticsCodes.contains(code)
    ? code
    : 'analytics_refresh_failed';

PlatformMetricsSnapshot _visibleMetric(
  PlatformMetricsSnapshot metric,
  PublishTargetState? target, {
  String? batchId,
  bool privateDemo = false,
}) {
  final availability = target?.isSandboxTier == true
      ? MetricAvailability.sandbox
      : privateDemo && metric.platform == PlatformKind.telegram
      ? MetricAvailability.unsupported
      : metric.availability;
  final available = availability == MetricAvailability.available;
  return PlatformMetricsSnapshot(
    platform: metric.platform,
    capturedAt: metric.capturedAt,
    batchId: batchId ?? metric.batchId,
    availability: availability,
    views: available ? metric.views : null,
    reach: available ? metric.reach : null,
    likes: available ? metric.likes : null,
    comments: available ? metric.comments : null,
    saves: available ? metric.saves : null,
    shares: available ? metric.shares : null,
    clicks: available ? metric.clicks : null,
    outboundClicks: available ? metric.outboundClicks : null,
    subscribers:
        available ||
            (metric.platform == PlatformKind.telegram &&
                availability == MetricAvailability.unsupported)
        ? metric.subscribers
        : null,
    noteSafe: _safeCode(metric.noteSafe),
    errorCode: _safeCode(metric.errorCode),
  );
}

int? historyTotal(
  Iterable<PlatformMetricsSnapshot> metrics,
  HistoryChartMetric metric,
) {
  int? total;
  for (final m in metrics) {
    if (m.availability != MetricAvailability.available) continue;
    if (metric == HistoryChartMetric.interactions &&
        (m.comments == null) != (m.shares == null)) {
      return null;
    }
    final value = switch (metric) {
      HistoryChartMetric.views => m.views,
      HistoryChartMetric.likes => m.likes,
      HistoryChartMetric.saves => m.saves,
      HistoryChartMetric.interactions =>
        m.comments == null ? null : m.comments! + m.shares!,
    };
    if (value != null) total = (total ?? 0) + value;
  }
  return total;
}

class HistoryController extends ChangeNotifier {
  HistoryController({
    this.repository,
    this.analyticsProviders = const {},
    this.instagramGeneration,
    this.legacyAccount,
    this.onInstagramRevoked,
    bool loadDemoData = true,
  }) : isDemo = repository == null && loadDemoData {
    if (isDemo) _seedDemo(this);
  }

  final WorkspaceRepository? repository;
  final Map<PlatformKind, PlatformAnalyticsProvider> analyticsProviders;
  final PlatformAccount? Function(PlatformKind)? legacyAccount;
  final int Function(String? accountId)? instagramGeneration;
  final void Function({String? accountId, required int expectedGeneration})?
  onInstagramRevoked;
  final bool isDemo;
  final _runs = <String, PublishRun>{};
  List<PublishRun> get runs => _runs.values.toList(growable: false);
  PublishRun? runById(String id) => _runs[id];
  PublishRun? get selectedRun => _runs[selectedRunId];
  final _latest = <String, List<PlatformMetricsSnapshot>>{};
  Map<String, List<PlatformMetricsSnapshot>> get latestMetricsByRun => _latest;
  final _searchIndex = <String, String>{};
  final _snapshotsByRun = <String, PublishedPostSnapshot?>{};
  final _metricHistoryByRun = <String, List<PlatformMetricsSnapshot>>{};
  final _loading = <String, Future<void>>{};
  final _tokens = <String, CancelToken>{};
  final _errors = <String, String>{};
  bool _disposed = false;
  String searchQuery = '';
  HistoryStatusFilter statusFilter = HistoryStatusFilter.all;
  PlatformKind? platformFilter;
  String? selectedRunId;
  bool isDrawerOpen = false;
  PlatformKind activePlatformTab = PlatformKind.telegram;
  HistoryChartMetric activeChartMetric = HistoryChartMetric.views;
  Set<String> get refreshingRunIds => _tokens.keys.toSet();
  String? get inspectorErrorSafe => _errors[selectedRunId];
  bool demoPrivateTelegram = false;

  Future<List<PublishRun>> hydrate() async {
    final repo = repository;
    if (repo == null) return runs;
    final (history, latest, index) = await (
      repo.loadPublishHistory(),
      repo.loadLatestMetricsByRun(),
      repo.loadPublishSearchIndex(),
    ).wait;
    if (_disposed) return const [];
    _runs
      ..clear()
      ..addEntries(history.map((r) => MapEntry(r.id, r)));
    _searchIndex
      ..clear()
      ..addAll(index);
    _latest.clear();
    for (final entry in latest.entries) {
      _latest[entry.key] = _displayMetrics(entry.key, entry.value);
    }
    selectedRunId = history.firstOrNull?.id;
    notifyListeners();
    return history;
  }

  void _cacheSnapshot(PublishedPostSnapshot snapshot) {
    _snapshotsByRun[snapshot.runId] = snapshot;
    _searchIndex[snapshot.runId] = [
      snapshot.groupTitle,
      for (final t in snapshot.targets.values) ...[
        t.title,
        t.caption,
        ...t.hashtags,
        ?t.boardId,
        ?t.boardName,
      ],
    ].join(' ').toLowerCase();
  }

  void upsertRun(PublishRun run, {PublishedPostSnapshot? snapshot}) {
    if (_disposed) return;
    final insert = !_runs.containsKey(run.id);
    _runs[run.id] = run;
    if (insert) {
      final sorted = runs..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _runs
        ..clear()
        ..addEntries(sorted.map((r) => MapEntry(r.id, r)));
    }
    if (snapshot != null) _cacheSnapshot(snapshot);
    if (_latest[run.id] case final latest?) {
      _latest[run.id] = _displayMetrics(run.id, latest);
    }
    if (!isDrawerOpen &&
        (insert || selectedRunId == null || selectedRunId == run.id)) {
      final visible = filteredRuns;
      if (insert || !visible.any((r) => r.id == selectedRunId)) {
        selectedRunId = visible.firstOrNull?.id;
      }
    }
    notifyListeners();
  }

  List<PublishRun> get filteredRuns {
    final query = searchQuery.trim().toLowerCase();
    return _runs.values.where((run) {
      if (platformFilter != null && !run.targets.containsKey(platformFilter)) {
        return false;
      }
      if (statusFilter == HistoryStatusFilter.published &&
          run.overallStatus != PublishRunStatus.published) {
        return false;
      }
      if (statusFilter == HistoryStatusFilter.issues &&
          !run.targets.values.any((t) => t.status.canRetry)) {
        return false;
      }
      if (query.isEmpty) return true;
      return [
        run.groupTitle,
        for (final t in run.targets.values) t.errorCode,
        _searchIndex[run.id],
      ].any(
        (s) =>
            s?.toLowerCase().contains(query) == true ||
            (query.startsWith('#') &&
                query.length > 1 &&
                s?.toLowerCase().contains(query.substring(1)) == true),
      );
    }).toList();
  }

  void setSearchQuery(String query) {
    searchQuery = query;
    _filter();
  }

  void setStatusFilter(HistoryStatusFilter filter) {
    statusFilter = filter;
    _filter();
  }

  void setPlatformFilter(PlatformKind? platform) {
    platformFilter = platform;
    _filter();
  }

  void clearFilters() {
    searchQuery = '';
    statusFilter = HistoryStatusFilter.all;
    platformFilter = null;
    _filter();
  }

  void _filter() {
    isDrawerOpen = false;
    final visible = filteredRuns;
    if (!visible.any((r) => r.id == selectedRunId)) {
      selectedRunId = visible.firstOrNull?.id;
    }
    notifyListeners();
  }

  void selectRun(String runId, {bool openDrawer = false}) {
    final run = _runs[runId];
    if (run == null ||
        (!openDrawer && (isDrawerOpen || runId == selectedRunId))) {
      return;
    }
    selectedRunId = runId;
    if (openDrawer) {
      isDrawerOpen = true;
      activePlatformTab =
          PlatformKind.values.where(run.targets.containsKey).firstOrNull ??
          PlatformKind.telegram;
      activeChartMetric = HistoryChartMetric.views;
      unawaited(_ensureDetails(runId));
    }
    notifyListeners();
  }

  void openDrawer(String runId) => selectRun(runId, openDrawer: true);
  void closeDrawer() {
    isDrawerOpen = false;
    notifyListeners();
  }

  void moveSelection(int delta) {
    final visible = filteredRuns;
    if (visible.isEmpty) return;
    final index = visible.indexWhere((r) => r.id == selectedRunId);
    final id = visible[(index + delta).clamp(0, visible.length - 1)].id;
    if (id != selectedRunId) selectRun(id, openDrawer: isDrawerOpen);
  }

  void selectPlatformTab(PlatformKind platform) {
    if (selectedRun?.targets.containsKey(platform) != true) return;
    activePlatformTab = platform;
    notifyListeners();
  }

  void selectChartMetric(HistoryChartMetric metric) {
    activeChartMetric = metric;
    notifyListeners();
  }

  void setDemoPrivateTelegram(bool value) {
    if (!isDemo) return;
    demoPrivateTelegram = value;
    for (final id in _metricHistoryByRun.keys) {
      _latest[id] = _latestFor(metricHistoryFor(id));
    }
    notifyListeners();
  }

  List<PlatformMetricsSnapshot> _displayMetrics(
    String id,
    List<PlatformMetricsSnapshot> metrics,
  ) => [
    for (final m in metrics)
      _visibleMetric(
        m,
        _runs[id]?.targets[m.platform],
        privateDemo: demoPrivateTelegram,
      ),
  ];

  PublishedPostSnapshot? snapshotFor(String id) => _snapshotsByRun[id];
  bool isLoading(String id) => _loading.containsKey(id);
  List<PlatformMetricsSnapshot> metricHistoryFor(String id) =>
      _displayMetrics(id, _metricHistoryByRun[id] ?? const []);

  // One sample per refresh. Live providers can finish at different instants.
  Iterable<(DateTime, int?)> trendFor(
    String id,
    HistoryChartMetric metric,
  ) sync* {
    final batches = <Object, List<PlatformMetricsSnapshot>>{};
    final history = metricHistoryFor(id)
      ..sort((a, b) => a.capturedAt.compareTo(b.capturedAt));
    for (final m in history) {
      final key = m.batchId ?? m.capturedAt.millisecondsSinceEpoch ~/ 1000;
      (batches[key] ??= []).add(m);
    }
    for (final batch in batches.values) {
      yield (batch.last.capturedAt, historyTotal(batch, metric));
    }
  }

  bool snapshotLoaded(String id) => _snapshotsByRun.containsKey(id);

  Future<PublishedPostSnapshot?> loadSnapshot(String id) async {
    if (!_snapshotsByRun.containsKey(id)) await _ensureDetails(id);
    return snapshotFor(id);
  }

  Future<void> _ensureDetails(String id) {
    if (_snapshotsByRun.containsKey(id) &&
        _metricHistoryByRun.containsKey(id)) {
      return Future.value();
    }
    return _loading.putIfAbsent(
      id,
      () => _loadDetails(id).whenComplete(() {
        _loading.remove(id);
        if (!_disposed) notifyListeners();
      }),
    );
  }

  Future<void> _loadDetails(String id) async {
    try {
      if (!_snapshotsByRun.containsKey(id)) {
        final snapshot = await repository?.loadPublishSnapshot(id);
        if (!snapshotLoaded(id)) {
          if (snapshot == null) {
            _snapshotsByRun[id] = null;
          } else {
            _cacheSnapshot(snapshot);
          }
        }
      }
      _metricHistoryByRun[id] ??=
          await repository?.loadMetricSnapshots(id) ?? [];
    } catch (_) {
      _errors[id] = 'analytics_refresh_failed';
    }
  }

  Future<void> refreshStats(String runId) async {
    final run = _runs[runId];
    if (_disposed || run == null || _tokens.containsKey(runId)) return;
    final token = _tokens[runId] = CancelToken();
    _errors.remove(runId);
    notifyListeners();
    try {
      await _ensureDetails(runId);
      if (token.isCancelled || _errors.containsKey(runId)) return;
      final fetched = <PlatformMetricsSnapshot>[];
      final now = DateTime.now().toUtc();
      for (final target in run.targets.values.where(hasPublishedPost)) {
        if (token.isCancelled) return;
        final platform = target.platform;
        final provider = analyticsProviders[platform];
        if (isDemo) {
          fetched.add(
            _nextDemoMetric(platform, _metricHistoryByRun[runId]!, now),
          );
        } else if (provider == null) {
          fetched.add(
            PlatformMetricsSnapshot(
              platform: platform,
              capturedAt: now,
              availability: MetricAvailability.unsupported,
              noteSafe: 'analytics_provider_unavailable',
            ),
          );
        } else {
          try {
            final snapshot = snapshotFor(runId);
            final frozen = snapshot?.targets[platform];
            final accountId =
                target.accountId ??
                frozen?.accountId ??
                legacyAccount?.call(platform)?.id;
            if (accountId == null) {
              fetched.add(
                PlatformMetricsSnapshot(
                  platform: platform,
                  capturedAt: now,
                  availability: MetricAvailability.failed,
                  errorCode: 'analytics_config_missing',
                ),
              );
              continue;
            }
            final generation = platform == PlatformKind.instagram
                ? instagramGeneration?.call(accountId)
                : null;
            final metric = await provider.fetchMetrics(
              AnalyticsFetchRequest(
                run: run,
                accountId: accountId,
                target: target.copyWith(
                  accountId: accountId,
                  instagramAuthMode:
                      target.instagramAuthMode ?? frozen?.instagramAuthMode,
                  destinationId: target.destinationId ?? frozen?.destinationId,
                  destinationLabel:
                      target.destinationLabel ?? frozen?.destinationLabel,
                  destinationAddress:
                      target.destinationAddress ?? frozen?.destinationAddress,
                ),
                snapshot: snapshot,
              ),
              token,
            );
            if (token.isCancelled) return;
            if (generation != null &&
                platform == PlatformKind.instagram &&
                metric.errorCode == 'ig_token_revoked') {
              onInstagramRevoked?.call(
                accountId: accountId,
                expectedGeneration: generation,
              );
            }
            fetched.add(metric);
          } catch (_) {
            if (token.isCancelled) return;
            _errors[runId] = 'analytics_refresh_failed';
            fetched.add(
              PlatformMetricsSnapshot(
                platform: platform,
                capturedAt: now,
                availability: MetricAvailability.failed,
                errorCode: 'analytics_refresh_failed',
              ),
            );
          }
        }
      }
      if (token.isCancelled || fetched.isEmpty) return;
      final batchId = 'batch_${now.microsecondsSinceEpoch}';
      final results = [
        for (final m in fetched)
          _visibleMetric(m, run.targets[m.platform], batchId: batchId),
      ];
      await repository?.saveMetricSnapshots(runId, results);
      if (token.isCancelled) return;
      final history = [..._metricHistoryByRun[runId]!, ...results];
      _metricHistoryByRun[runId] = history;
      _latest[runId] = _latestFor(metricHistoryFor(runId));
    } catch (_) {
      if (!token.isCancelled) {
        _errors[runId] = 'analytics_refresh_failed';
      }
    } finally {
      if (token.isCancelled) _errors[runId] = 'analytics_cancelled';
      _tokens.remove(runId);
      if (!_disposed) notifyListeners();
    }
  }

  List<PlatformMetricsSnapshot> _latestFor(
    Iterable<PlatformMetricsSnapshot> history,
  ) {
    final latest = <PlatformKind, PlatformMetricsSnapshot>{};
    for (final m in history) {
      if (latest[m.platform]?.capturedAt.isAfter(m.capturedAt) != true) {
        latest[m.platform] = m;
      }
    }
    return latest.values.toList();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final token in _tokens.values) {
      token.cancel();
    }
    _tokens.clear();
    super.dispose();
  }
}

Future<String?> prepareHistoryPreviewPath(
  MediaItem media, {
  required String? historyPreviewDir,
  required MediaCoreClient? mediaCore,
}) async {
  if (media.artAssetPath != null ||
      historyPreviewDir == null ||
      mediaCore == null) {
    return null;
  }
  Directory? pending;
  try {
    final root = await Directory(historyPreviewDir).create(recursive: true);
    await _restrict(root.path, '700');
    pending = await root.createTemp('frame_');
    final path = p.join(pending.path, 'preview.jpg');
    final result = await mediaCore.exportForPlatform(
      MediaExportRequest(
        sourcePath: media.sourcePath,
        outputPath: path,
        stripGps: true,
        maxEdge: 480,
        jpegQuality: 85,
      ),
    );
    if (!result.gpsStripped ||
        result.outputPath != path ||
        !await File(path).exists()) {
      return null;
    }
    await _restrict(path, '600');
    pending = null;
    return path;
  } catch (_) {
    return null;
  } finally {
    try {
      await pending?.delete(recursive: true);
    } on FileSystemException {
      // Never expose an unverified export, even if cleanup failed.
    }
  }
}

Future<void> _restrict(String path, String mode) async {
  if (Platform.isWindows) return;
  final result = await Process.run('/bin/chmod', [
    mode,
    path,
  ]).timeout(const Duration(seconds: 5));
  if (result.exitCode != 0) throw const FileSystemException();
}
