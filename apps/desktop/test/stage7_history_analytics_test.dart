import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_desktop/l10n/app_localizations.dart';
import 'package:finepost_desktop/src/app.dart';
import 'package:finepost_desktop/src/state/history_controller.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_desktop/src/ui/l10n_helpers.dart';
import 'package:finepost_desktop/src/ui/pages/history_inspector_drawer.dart';
import 'package:finepost_desktop/src/ui/pages/history_lightbox_dialog.dart';
import 'package:finepost_desktop/src/ui/studio/media_thumbnail_image.dart';
import 'package:finepost_domain/finepost_domain.dart';
import 'package:finepost_storage/finepost_storage.dart'
    show SqliteWorkspaceRepository;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'studio_shell_test.dart' show mount, keyed, press, tap;

const tg = PlatformKind.telegram;
const ig = PlatformKind.instagram;
const pin = PlatformKind.pinterest;
final stamp = DateTime.utc(2026, 11, 18, 11);
final archive = PublishRun(
  id: 'run_9',
  groupId: 'gone',
  groupTitle: 'After rain',
  createdAt: stamp,
  targets: {
    for (final p in PlatformKind.values)
      p: PublishTargetState(
        platform: p,
        status: p == tg
            ? PublishTargetStatus.partialFailed
            : PublishTargetStatus.published,
        remotePostId: 'post_${p.name}',
        updatedAt: stamp,
      ),
  },
);

class _ConnectedInstagram extends Fake implements ServiceConnectionTester {
  final started = Completer<void>();
  Completer<void>? hold;

  @override
  Future<ConnectionCheckResult> testInstagram({
    required String accessToken,
    String userId = '',
    InstagramAuthMode authMode = InstagramAuthMode.instagramLogin,
  }) async {
    if (!started.isCompleted) started.complete();
    await hold?.future;
    return ConnectionCheckResult(ok: true, messageSafe: 'Connected');
  }
}

class _Analytics implements PlatformAnalyticsProvider {
  _Analytics(this.kind);
  @override
  final PlatformKind kind;
  final requests = <AnalyticsFetchRequest>[];
  CancelToken? token;
  Completer<void>? hold;
  bool fail = false;
  String? errorCode;
  @override
  Future<PlatformMetricsSnapshot> fetchMetrics(
    AnalyticsFetchRequest request,
    CancelToken cancelToken,
  ) async {
    requests.add(request);
    token = cancelToken;
    await hold?.future;
    if (fail) throw StateError('Bearer placeholder');
    return PlatformMetricsSnapshot(
      platform: kind,
      capturedAt: stamp.add(
        Duration(hours: requests.length, seconds: kind.index),
      ),
      availability: switch (kind) {
        tg => MetricAvailability.unsupported,
        ig => MetricAvailability.permissionDenied,
        pin => MetricAvailability.sandbox,
      },
      errorCode: errorCode,
      subscribers: kind == tg ? 873 : null,
      likes: kind == ig ? 41 + requests.length : null,
      views: kind == pin ? 800 : null,
    );
  }
}

class _Export extends Fake implements MediaCoreClient {
  _Export({this.stripped = true});
  final bool stripped;
  final requests = <MediaExportRequest>[];
  @override
  Future<MediaExportResult> exportForPlatform(
    MediaExportRequest request,
  ) async {
    requests.add(request);
    await File(request.outputPath).writeAsBytes([4, 5]);
    return MediaExportResult(
      outputPath: request.outputPath,
      width: 1,
      height: 1,
      fileSizeBytes: 2,
      gpsStripped: stripped,
    );
  }
}

class _Publisher extends Fake implements PlatformPublisher {
  _Publisher(this.kind);
  @override
  final PlatformKind kind;
  final jobs = <PublishJob>[];
  String? errorCode;
  final started = Completer<void>();
  Completer<void>? hold;
  CancelToken? token;
  @override
  Future<PlatformPublishResult> publish(
    PublishJob job,
    CancelToken cancelToken, {
    PublishProgressCallback? onProgress,
  }) async {
    token = cancelToken;
    jobs.add(job);
    if (!started.isCompleted) started.complete();
    await hold?.future;
    if (errorCode != null) {
      return PlatformPublishResult(
        platform: kind,
        status: PublishTargetStatus.failed,
        errorCode: errorCode,
      );
    }
    if (kind == pin) {
      return PlatformPublishResult(
        platform: pin,
        status: PublishTargetStatus.partialFailed,
        remotePostIds: ['pin1'],
      );
    }
    onProgress?.call(
      PublishTargetStatus.postActions,
      remotePostId: 'published',
    );
    return PlatformPublishResult(
      platform: kind,
      status: PublishTargetStatus.published,
      remotePostId: 'published',
    );
  }
}

class _BrokenStore extends Fake implements WorkspaceRepository {
  int attempts = 0;
  @override
  Future<void> createPublishRun(
    PublishRun run, {
    PublishedPostSnapshot? snapshot,
  }) async {
    attempts++;
    throw StateError('disk full');
  }
}

class _Vault extends Fake implements SecretVault {
  final written = <String>[];
  final started = Completer<void>();
  final resume = Completer<void>();
  @override
  Future<void> write(String key, String value) async {
    if (!started.isCompleted) started.complete();
    await resume.future;
    written.add(value);
  }
}

Future<Directory> _tempDir() async {
  final dir = await Directory.systemTemp.createTemp('finepost_history_');
  addTearDown(() => dir.delete(recursive: true));
  return dir;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final fonts = File(
      Platform.resolvedExecutable,
    ).uri.resolve('../../material_fonts/');
    final loader = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      loader.addFont(
        File.fromUri(
          fonts.resolve('Roboto-$weight.ttf'),
        ).readAsBytes().then((b) => ByteData.sublistView(b)),
      );
    }
    await loader.load();
  });

  for (final analytics in [true, false]) {
    test(
      'Revocation invalidates earlier connection probes (analytics: $analytics)',
      () async {
        final repo = SqliteWorkspaceRepository.inMemory();
        addTearDown(repo.close);
        final tester = _ConnectedInstagram()..hold = Completer<void>();
        final vm = StudioViewModel(
          repository: repo,
          connectionTester: tester,
          analyticsProviders: {
            ig: _Analytics(ig)..errorCode = 'ig_token_revoked',
          },
          publishEngine: PublishEngine(
            publishers: {ig: _Publisher(ig)..errorCode = 'ig_token_revoked'},
          ),
        );
        addTearDown(vm.dispose);
        vm.setInstagramConfig(userId: '123');
        final id = vm.defaultAccountFor(ig)!.id;
        final probe = vm.testInstagramConnection();
        await tester.started.future;
        if (analytics) {
          vm.historyController.upsertRun(archive);
          await vm.historyController.refreshStats(archive.id);
        } else {
          await vm.publishActiveGroup();
        }
        tester.hold!.complete();
        expect((await probe).ok, isFalse);
        expect(
          vm.accountConnectionResult(id)?.metadata['code'],
          'ig_token_revoked',
        );
        expect(
          vm.connectionResult(ConnectionServiceKind.instagram)?.ok,
          isFalse,
        );
        await vm.flushPersistence();
      },
    );
  }

  test(
    'Legacy analytics requires a single canonical account per platform',
    () async {
      final providers = {for (final p in PlatformKind.values) p: _Analytics(p)};
      final vm = StudioViewModel(
        loadDemoData: false,
        analyticsProviders: providers,
      );
      addTearDown(vm.dispose);
      vm.setInstagramConfig(userId: '123');
      vm.setTelegramConfig(channelId: '@film');
      vm.setPinterestConfig(appId: 'studio');
      final h = vm.historyController..upsertRun(archive);
      await h.refreshStats(archive.id);
      final canonical = vm.accounts;
      for (final a in canonical) {
        expect(providers[a.platform]!.requests.single.accountId, a.id);
        vm.addAccount(platform: a.platform, label: 'New', makeDefault: true);
      }
      await h.refreshStats(archive.id);
      for (final a in canonical) {
        expect(providers[a.platform]!.requests, hasLength(1));
        await vm.deleteAccount(a.id);
      }
      await h.refreshStats(archive.id);
      for (final provider in providers.values) {
        expect(provider.requests, hasLength(1));
      }
      expect(
        h.latestMetricsByRun[archive.id]!.map((m) => m.errorCode),
        everyElement('analytics_config_missing'),
      );
    },
  );

  test('Default mixed retry sends only ordinary failures', () async {
    final repo = SqliteWorkspaceRepository.inMemory();
    addTearDown(repo.close);
    final unknown = _Publisher(ig)..errorCode = 'outcome_unknown';
    final ordinary = _Publisher(tg)..errorCode = 'tg_failed';
    final vm = StudioViewModel(
      repository: repo,
      publishEngine: PublishEngine(
        publishers: {tg: ordinary, ig: unknown, pin: _Publisher(pin)},
      ),
    );
    addTearDown(vm.dispose);
    await vm.publishActiveGroup();
    final run = vm.publishRunFor(vm.activeGroup.id)!;
    ordinary.errorCode = null;
    await vm.retryHistoryRun(run.id);
    expect(ordinary.jobs, hasLength(2));
    expect(unknown.jobs, hasLength(1));
    expect(
      vm.publishRunFor(run.groupId)!.targets[ig]!.isOutcomeUnknown,
      isTrue,
    );
    await vm.publishActiveGroup(retryFailedOnly: true);
    expect(unknown.jobs, hasLength(1));
    await vm.flushPersistence();
  });

  for (final history in [true, false]) {
    testWidgets(
      'Retry confirms uncertain outcomes and shows the frozen route (history: $history)',
      (tester) async {
        final repo = SqliteWorkspaceRepository.inMemory();
        addTearDown(repo.close);
        final publisher = _Publisher(ig)..errorCode = 'outcome_unknown';
        final vm = StudioViewModel(
          repository: repo,
          publishEngine: PublishEngine(
            publishers: {ig: publisher, tg: _Publisher(tg)},
          ),
        );
        addTearDown(vm.dispose);
        final original = vm.addAccount(
          platform: ig,
          label: 'Original',
          externalId: '123',
        );
        final other = vm.addAccount(
          platform: ig,
          label: 'Edited',
          externalId: '456',
        );
        vm.setGroupPlatformAccount(ig, original.id);
        if (vm.activeGroup.drafts[pin]?.enabled == true) vm.togglePlatform(pin);
        await vm.publishActiveGroup();
        vm.setGroupPlatformAccount(ig, other.id);
        final run = vm.publishRunFor(vm.activeGroup.id)!;
        await mount(tester, viewModel: vm);
        final l = tester.element(keyed('btn_publish')).l10n;
        expect(
          find.textContaining('Retry destination · Instagram · Original · 123'),
          findsOneWidget,
        );
        await press(tester, LogicalKeyboardKey.keyP);
        expect(find.text(l.unknownOutcomeWarning), findsOneWidget);
        await press(tester, LogicalKeyboardKey.escape);
        expect(find.byType(AlertDialog), findsNothing);
        expect(publisher.jobs, hasLength(1));
        if (history) {
          await tap(tester, keyed('nav_history'));
          await tap(tester, keyed('history_card_${run.id}'));
          await tap(tester, find.text(l.historyRetry));
        } else {
          await tap(tester, keyed('btn_publish'));
        }
        expect(find.text(l.unknownOutcomeWarning), findsOneWidget);
        publisher.errorCode = null;
        if (history) {
          await tap(tester, find.text(l.retryAnyway));
        } else {
          await press(tester, LogicalKeyboardKey.tab);
          await press(tester, LogicalKeyboardKey.enter);
        }
        expect(publisher.jobs, hasLength(2));
        expect(publisher.jobs.last.targets[ig]!.accountId, original.id);
        await vm.flushPersistence();
      },
    );
  }

  testWidgets(
    'Archive searches snapshots and combines status and platform filters',
    (tester) async {
      final vm = await mount(tester);
      await tap(tester, keyed('nav_history'));
      final h = vm.historyController;
      expect(keyed('history_grid'), findsOneWidget);
      expect(h.filteredRuns, hasLength(6));
      await press(tester, LogicalKeyboardKey.slash);
      expect(
        tester.widget<TextField>(keyed('history_search')).focusNode!.hasFocus,
        isTrue,
      );
      await tester.enterText(keyed('history_search'), '#morningmist');
      await tester.pumpAndSettle();
      expect(find.text('Autumn Misty Morning'), findsOneWidget);
      expect(h.filteredRuns, hasLength(1));
      await press(tester, LogicalKeyboardKey.escape);
      expect(h.searchQuery, isEmpty);
      await tap(tester, keyed('history_status_published'));
      expect(h.filteredRuns, hasLength(5));
      await tap(tester, keyed('history_platform_instagram'));
      expect(h.filteredRuns, hasLength(4));
      await tap(tester, keyed('history_status_issues'));
      expect(h.filteredRuns.single.groupTitle, 'Monochrome Street Study');
      await tap(tester, keyed('history_card_hist_3'));
      await press(tester, LogicalKeyboardKey.digit2);
      expect(find.text('ig_container_timeout'), findsOneWidget);
      await tap(tester, keyed('history_close'));
      expect(h.isDrawerOpen, isFalse);
    },
  );

  testWidgets('Keyboard selection, tabs, lightbox, scrim and demo refresh', (
    tester,
  ) async {
    final vm = await mount(tester);
    await tap(tester, keyed('nav_history'));
    final h = vm.historyController;
    await press(tester, LogicalKeyboardKey.enter);
    expect(h.isDrawerOpen, isTrue);
    await press(tester, LogicalKeyboardKey.escape);
    await press(tester, LogicalKeyboardKey.keyJ);
    expect(h.selectedRunId, 'hist_2');
    await press(tester, LogicalKeyboardKey.arrowLeft);
    await press(tester, LogicalKeyboardKey.enter);
    expect(find.byType(HistoryInspectorDrawer), findsOneWidget);
    expect(
      tester.widget<FpTrendChart>(find.byType(FpTrendChart)).points,
      hasLength(5),
    );
    await press(tester, LogicalKeyboardKey.digit2);
    expect(h.activePlatformTab, ig);
    await press(tester, LogicalKeyboardKey.digit3);
    expect(h.activePlatformTab, pin);
    await press(tester, LogicalKeyboardKey.digit1);
    expect(h.activePlatformTab, tg);
    await tap(tester, keyed('history_frame_0'));
    expect(find.byType(HistoryLightboxDialog), findsOneWidget);
    expect(find.text('1 / 4'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('2 / 4'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.byType(HistoryLightboxDialog), findsNothing);
    expect(h.isDrawerOpen, isTrue);
    await press(tester, LogicalKeyboardKey.keyR);
    expect(
      tester.widget<FpTrendChart>(find.byType(FpTrendChart)).points,
      hasLength(6),
    );
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.byType(HistoryInspectorDrawer), findsNothing);
    await press(tester, LogicalKeyboardKey.enter);
    expect(h.isDrawerOpen, isTrue);
    await tester.tapAt(const Offset(160, 280));
    await tester.pumpAndSettle();
    expect(h.isDrawerOpen, isFalse);
    await tap(tester, keyed('history_demo_private'));
    await tap(tester, keyed('history_card_hist_1'));
    expect(find.text('Views unavailable via Bot API'), findsOneWidget);
  });

  testWidgets(
    'SQLite on-demand analytics, unavailable counters, sandbox and duplicate after deletion',
    (tester) async {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      await repo.savePublishRun(archive);
      final snapshot = PublishedPostSnapshot(
        runId: archive.id,
        groupTitle: archive.groupTitle,
        capturedAt: stamp,
        targets: {
          for (final p in PlatformKind.values)
            p: PublishedTargetSnapshot(
              platform: p,
              accountId: 'original_${p.name}',
              destinationId: 'dest_${p.name}',
              destinationLabel: p == tg ? 'Rain photos' : null,
              destinationAddress: p == tg ? '@rain' : null,
              caption: 'Saved ${p.name}',
              hashtags: ['rain'],
              boardId: p == pin ? 'b1' : null,
              title: p == pin ? 'Rain' : '',
              tgAttachOriginals: p == tg,
              pinterestAllPhotos: p == pin,
            ),
        },
      );
      await repo.savePublishSnapshot(snapshot);
      await repo.saveGroup(PostGroup(id: archive.groupId));
      await repo.deleteGroup(archive.groupId);
      final providers = {for (final p in PlatformKind.values) p: _Analytics(p)};
      final vm = StudioViewModel(
        repository: repo,
        analyticsProviders: providers,
        loadDemoData: false,
      );
      addTearDown(vm.dispose);
      await vm.hydrate();
      vm.setNavigationPage(AppSection.history);
      await mount(tester, viewModel: vm);
      expect(keyed('history_demo_private'), findsNothing);
      expect(vm.historyController.snapshotFor(archive.id), isNull);
      await tap(tester, keyed('history_card_run_9'));
      expect(
        find.text('Refresh stats to record trend snapshots'),
        findsOneWidget,
      );
      expect(providers[tg]!.requests, isEmpty);
      await tap(tester, keyed('history_refresh'));
      expect(find.text('Views unavailable via Bot API'), findsOneWidget);
      expect(find.text('873'), findsOneWidget);
      expect(find.text('0'), findsNothing);
      expect(
        tester.widget<FpMetricTile>(keyed('history_metric_views')).value,
        '—',
      );
      await tap(tester, keyed('history_metric_likes'));
      await press(tester, LogicalKeyboardKey.keyR);
      for (final provider in providers.values) {
        expect(provider.requests, hasLength(2));
        expect(provider.requests.last.snapshot, snapshot);
        expect(
          provider.requests.last.accountId,
          'original_${provider.kind.name}',
        );
        expect(
          provider.requests.last.target.destinationId,
          'dest_${provider.kind.name}',
        );
      }
      expect(providers[tg]!.requests.last.target.destinationAddress, '@rain');
      expect(
        find.descendant(
          of: find.byType(HistoryInspectorDrawer),
          matching: find.textContaining('Rain photos · @rain'),
        ),
        findsOneWidget,
      );
      final rows = await repo.loadMetricSnapshots(archive.id);
      expect(rows, hasLength(6));
      expect(rows.map((m) => m.batchId).toSet(), hasLength(2));
      expect(rows.every((m) => m.batchId != null), isTrue);
      final reloaded = HistoryController(repository: repo);
      addTearDown(reloaded.dispose);
      await reloaded.hydrate();
      expect(
        historyTotal(
          reloaded.latestMetricsByRun[archive.id]!,
          HistoryChartMetric.likes,
        ),
        isNull,
      );
      expect(reloaded.metricHistoryFor(archive.id), isEmpty);
      await reloaded.loadSnapshot(archive.id);
      expect(
        reloaded
            .trendFor(archive.id, HistoryChartMetric.likes)
            .map((point) => point.$2),
        [null, null],
      );
      expect(
        tester.widget<FpMetricTile>(keyed('history_metric_likes')).value,
        '—',
      );
      expect(
        tester
            .widget<FpTrendChart>(find.byType(FpTrendChart))
            .points
            .map((p) => p.value),
        [null, null],
      );
      await press(tester, LogicalKeyboardKey.digit2);
      expect(
        find.text('Some insights require additional permissions.'),
        findsOneWidget,
      );
      await press(tester, LogicalKeyboardKey.digit3);
      expect(find.text('Trial / Sandbox'), findsOneWidget);
      await tap(tester, keyed('history_duplicate'));
      expect(vm.section, AppSection.studio);
      expect(vm.activeGroup.id, isNot(archive.groupId));
      expect(vm.activeGroup.title, archive.groupTitle);
      expect(vm.activeGroup.drafts[tg]!.caption, 'Saved telegram');
      expect(vm.activeGroup.drafts[pin]!.boardId, 'b1');
      expect(vm.activeGroup.drafts[pin]!.pinterestAllPhotos, isTrue);
      expect((await repo.loadGroups()).single, vm.activeGroup);
    },
  );

  testWidgets(
    'Legacy history keeps remote IDs and retry reports removed group',
    (tester) async {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      await repo.savePublishRun(archive);
      final vm = StudioViewModel(repository: repo, loadDemoData: false);
      addTearDown(vm.dispose);
      await vm.hydrate();
      vm.setNavigationPage(AppSection.history);
      await mount(tester, viewModel: vm);
      await tap(tester, keyed('history_card_run_9'));
      expect(
        find.text('Summary only (published before snapshot history)'),
        findsOneWidget,
      );
      expect(find.textContaining('post_telegram'), findsOneWidget);
      await tap(tester, find.text('Retry failed'));
      expect(vm.latestNotice!.kind, StudioNoticeKind.historyUnavailable);
      expect(vm.section, AppSection.history);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'Freeze the initial run and keep a durable thumbnail after cleanup',
    () async {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      final dir = await Directory.systemTemp.createTemp('finepost_stage7_');
      addTearDown(() => dir.delete(recursive: true));
      final cache = await Directory('${dir.path}/thumbs').create();
      final thumb = await File(
        '${cache.path}/frame.jpg',
      ).writeAsBytes([1, 2, 3]);
      final source = await thumb.copy('${dir.path}/frame.jpg');
      final media = MediaItem(
        id: 'photo',
        sourcePath: source.path,
        fileName: 'frame.jpg',
        thumbnailPath: thumb.path,
      );
      final group = PostGroup(
        id: 'g',
        title: 'Frozen',
        mediaIds: ['first', media.id],
        coverMediaId: media.id,
        paletteSeed: 'autumn',
        drafts: {
          for (final p in [tg, ig])
            p: PlatformDraft(platform: p, enabled: true, caption: 'Before'),
        },
      );
      await repo.replaceWorkspace(
        mediaItems: [
          media.copyWith(id: 'first', fileName: 'first.jpg'),
          media,
        ],
        groups: [group],
      );
      final core = _Export();
      final vm = StudioViewModel(
        repository: repo,
        mediaCore: core,
        historyPreviewDir: '${dir.path}/data/history_previews',
        thumbnailCacheDir: cache.path,
        loadDemoData: false,
      );
      await vm.hydrate();
      await vm.publishActiveGroup(delay: Duration.zero);
      await vm.flushPersistence();
      final run = vm.historyController.runs.single;
      final snapshot = await repo.loadPublishSnapshot(run.id);
      expect(snapshot!.media.last.previewPath, run.coverPreviewPath);
      expect(snapshot.media.first.previewPath, isNot(run.coverPreviewPath));
      expect(run.coverPreviewPath, contains('history_previews'));
      await cache.delete(recursive: true);
      final preview = File(run.coverPreviewPath!);
      expect(await preview.readAsBytes(), [4, 5]);
      expect(core.requests, hasLength(2));
      for (final request in core.requests) {
        expect(request.sourcePath, source.path);
        expect(request.stripGps, isTrue);
        expect(request.maxEdge, 480);
        expect(request.jpegQuality, 85);
      }
      if (!Platform.isWindows) {
        expect((await preview.stat()).mode & 0x1ff, 0x180);
        expect((await preview.parent.parent.stat()).mode & 0x1ff, 0x1c0);
      }
      vm.updateDraftCaption(ig, 'After');
      await vm.retryHistoryRun(run.id);
      await vm.flushPersistence();
      expect(
        vm.historyController.runs.single.overallStatus,
        PublishRunStatus.published,
      );
      expect(await repo.loadPublishSnapshot(run.id), snapshot);
      expect(await vm.duplicateHistoryRunToStudio(run.id), isTrue);
      expect(vm.activeGroup.coverMediaId, vm.activeGroup.mediaIds.last);
      expect(
        vm.activeGroup.mediaIds.toSet().intersection(group.mediaIds.toSet()),
        isEmpty,
      );
      expect(vm.activeGroup.drafts[ig]!.caption, 'Before');
      vm.dispose();
      await repo.replaceWorkspace(mediaItems: [], groups: []);
      final restored = StudioViewModel(repository: repo, loadDemoData: false);
      addTearDown(restored.dispose);
      await restored.hydrate();
      expect(await restored.duplicateHistoryRunToStudio(run.id), isTrue);
      expect(
        restored.orderedPhotosOf(restored.activeGroup).last.sourcePath,
        source.path,
      );
    },
  );

  testWidgets(
    'Archive and inspector refresh the frozen destination after switching defaults',
    (tester) async {
      final provider = _Analytics(ig)..errorCode = 'ig_token_revoked';
      final vm = StudioViewModel(
        loadDemoData: false,
        analyticsProviders: {ig: provider},
        connectionTester: _ConnectedInstagram(),
      );
      addTearDown(vm.dispose);
      final original = vm.addAccount(
        platform: ig,
        label: 'Original',
        externalId: '123',
        instagramAuthMode: InstagramAuthMode.facebookBusinessSystemUser,
      );
      final target = archive.targets[ig]!.copyWith(
        accountId: original.id,
        destinationId: original.id,
        destinationLabel: '@film',
      );
      final history = vm.historyController
        ..upsertRun(archive.copyWith(targets: {ig: target}));
      final other = vm.addAccount(
        platform: ig,
        label: 'New',
        makeDefault: true,
      );
      await vm.testAccountConnection(original.id);
      await vm.testAccountConnection(other.id);
      vm.setNavigationPage(AppSection.history);
      await mount(tester, viewModel: vm);
      const label = 'Instagram · @film';
      expect(
        find.descendant(
          of: keyed('history_card_run_9'),
          matching: find.text(label),
        ),
        findsOneWidget,
      );
      await tap(tester, keyed('history_card_run_9'));
      expect(
        find.descendant(
          of: find.byType(HistoryInspectorDrawer),
          matching: find.text(label),
        ),
        findsOneWidget,
      );
      await tap(tester, keyed('history_refresh'));
      expect(provider.requests.single.accountId, original.id);
      expect(vm.accountConnectionResult(original.id)?.ok, isFalse);
      expect(vm.accountConnectionResult(other.id)?.ok, isTrue);
      expect(vm.connectionResult(ConnectionServiceKind.instagram)?.ok, isTrue);

      provider.hold = Completer<void>();
      final running = history.refreshStats(archive.id);
      await tester.pump();
      expect(provider.requests, hasLength(2));
      vm.updateAccount(
        original.copyWith(
          instagramAuthMode: InstagramAuthMode.instagramLogin,
          isDefault: false,
        ),
      );
      await vm.testAccountConnection(original.id);
      provider.hold!.complete();
      await running;
      await tester.pumpAndSettle();
      expect(vm.accountConnectionResult(original.id)?.ok, isTrue);
    },
  );

  test(
    'Refresh stats reports revocation only for the current Instagram credentials',
    () async {
      const service = ConnectionServiceKind.instagram;
      final provider = _Analytics(ig)..errorCode = 'ig_token_revoked';
      final vm = StudioViewModel(
        connectionTester: _ConnectedInstagram(),
        analyticsProviders: {ig: provider},
      );
      addTearDown(vm.dispose);
      vm.setInstagramConfig(userId: '123');
      final history = vm.historyController..upsertRun(archive);
      await vm.testInstagramConnection();
      expect(vm.connectionResult(service)?.ok, isTrue);
      await history.refreshStats(archive.id);
      expect(vm.connectionResult(service)?.ok, isFalse);
      expect(
        vm.connectionResult(service)?.metadata['code'],
        'ig_token_revoked',
      );

      provider.hold = Completer<void>();
      final running = history.refreshStats(archive.id);
      await Future<void>.delayed(Duration.zero);
      expect(provider.requests, hasLength(2));
      vm.setInstagramConfig(userId: '789');
      await vm.testInstagramConnection();
      provider.hold!.complete();
      await running;
      expect(vm.connectionResult(service)?.ok, isTrue);
    },
  );

  for (final changeAccount in [false, true]) {
    test(
      'Publish revocation respects Instagram generation (changed: $changeAccount)',
      () async {
        const service = ConnectionServiceKind.instagram;
        final repo = SqliteWorkspaceRepository.inMemory();
        addTearDown(repo.close);
        final publisher = _Publisher(ig)
          ..errorCode = 'ig_token_revoked'
          ..hold = Completer<void>();
        final vm = StudioViewModel(
          repository: repo,
          publishEngine: PublishEngine(publishers: {ig: publisher}),
          connectionTester: _ConnectedInstagram(),
        );
        addTearDown(vm.dispose);
        await vm.testInstagramConnection();
        expect(vm.connectionResult(service)?.ok, isTrue);
        final publishing = vm.publishActiveGroup();
        await publisher.started.future;
        if (changeAccount) {
          vm.setInstagramConfig(userId: '789');
          await vm.testInstagramConnection();
        }
        publisher.hold!.complete();
        await publishing;
        await vm.flushPersistence();
        expect(vm.connectionResult(service)?.ok, changeAccount);
        final state = vm.publishRunFor(vm.activeGroup.id)!.targets[ig];
        expect(state?.errorCode, 'ig_token_revoked');
        for (final language in ['en', 'ru']) {
          final l = lookupAppLocalizations(Locale(language));
          expect(
            deliveryDetailText(l, vm, vm.activeGroup, ig, state),
            l.historyIgTokenRevoked,
          );
        }
      },
    );
  }

  test(
    'Cancel a single in-flight fetch and sanitize provider failures',
    () async {
      final provider = _Analytics(tg)..fail = true;
      final h = HistoryController(
        loadDemoData: false,
        analyticsProviders: {tg: provider},
        legacyAccount: (p) =>
            const PlatformAccount(id: 'tg_default', platform: tg),
      );
      h.upsertRun(archive);
      await h.refreshStats(archive.id);
      expect(h.inspectorErrorSafe, 'analytics_refresh_failed');
      expect(h.inspectorErrorSafe, isNot(contains('placeholder')));
      expect(
        h.latestMetricsByRun[archive.id]!.last.availability,
        MetricAvailability.unsupported,
      );
      provider.hold = Completer<void>();
      final running = h.refreshStats(archive.id);
      await Future<void>.delayed(Duration.zero);
      await h.refreshStats(archive.id);
      expect(provider.requests, hasLength(2));
      h.dispose();
      expect(provider.token!.isCancelled, isTrue);
      provider.hold!.complete();
      await running;
    },
  );

  test(
    'Duplicating keeps original auto group intact through reclustering',
    () async {
      final vm = StudioViewModel();
      addTearDown(vm.dispose);
      final original = vm.activeGroup;
      await vm.publishActiveGroup(delay: Duration.zero);
      final run = vm.publishRunFor(original.id)!;
      expect(await vm.duplicateHistoryRunToStudio(run.id), isTrue);
      final copy = vm.activeGroup;
      expect(copy.isManualLocked, isTrue);
      expect(copy.mediaIds, hasLength(original.mediaIds.length));
      expect(
        copy.mediaIds.toSet().intersection(original.mediaIds.toSet()),
        isEmpty,
      );
      expect(
        copy.coverMediaId,
        copy.mediaIds[original.mediaIds.indexOf(original.coverMediaId!)],
      );
      vm.setSensitivity(0.8);
      final after = vm.groups.singleWhere((g) => g.id == original.id);
      expect(after.mediaIds, original.mediaIds);
      expect(after.coverMediaId, original.coverMediaId);
      expect(after.drafts, original.drafts);
      expect(after.isManualLocked, isFalse);
    },
  );

  test(
    'Both retries freeze pin order and content, then reject changed originals',
    () async {
      final dir = await _tempDir();
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      final photos = <MediaItem>[];
      for (final n in [1, 2, 3]) {
        final file = await File('${dir.path}/$n.jpg').writeAsBytes([n]);
        photos.add(
          MediaItem(
            id: 'm_$n',
            fileName: '$n.jpg',
            sourcePath: file.path,
            sha256: sha256.convert([n]).toString(),
          ),
        );
      }
      final group = PostGroup(
        id: 'pins',
        mediaIds: photos.map((m) => m.id).toList(),
        drafts: {
          pin: PlatformDraft(
            platform: pin,
            enabled: true,
            caption: 'before',
            title: 'original',
            boardId: 'board',
            hashtags: ['mist'],
            pinterestAllPhotos: true,
          ),
          tg: PlatformDraft(platform: tg, enabled: false),
        },
      );
      await repo.replaceWorkspace(mediaItems: photos, groups: [group]);
      await repo.saveAccount(
        const PlatformAccount(id: 'pin_default', platform: pin),
      );
      final pins = _Publisher(pin);
      final telegram = _Publisher(tg);
      final vm = StudioViewModel(
        repository: repo,
        loadDemoData: false,
        publishEngine: PublishEngine(publishers: {pin: pins, tg: telegram}),
      );
      addTearDown(vm.dispose);
      await vm.hydrate();
      await vm.publishActiveGroup();
      final run = vm.publishRunFor(group.id)!;
      expect(run.id, matches(r'^run_\d+_[0-9a-f]{16}$'));
      vm.reorderPhoto(group.id, 'm_3', 0);
      vm.updateDraftCaption(pin, 'edited');
      vm.updateDraftTitle(pin, 'edited');
      vm.updateDraftBoard('different');
      vm.updateDraftHashtags(pin, 'new');
      vm.setPinterestAllPhotos(false);
      expect(vm.activeGroup.mediaIds.first, 'm_3');
      await vm.retryHistoryRun(run.id);
      await vm.publishActiveGroup(retryFailedOnly: true);
      expect(pins.jobs, hasLength(3));
      for (final job in pins.jobs.skip(1)) {
        expect(job.mediaItems.map((m) => m.id), group.mediaIds);
        expect(
          job.group.drafts[pin],
          group.drafts[pin]!.copyWith(accountId: 'pin_default'),
        );
        expect(job.targets[pin]!.effectiveRemotePostIds, ['pin1']);
      }
      expect(vm.activeGroup.drafts[pin]!.caption, 'edited');
      // Restore the original frame order so adding Telegram reuses this run
      // (divergent media order/culling/watermark starts a separate run).
      vm.reorderPhoto(group.id, 'm_3', 2);
      vm.togglePlatform(tg);
      vm.updateDraftCaption(tg, 'new caption');
      await vm.publishActiveGroup();
      await vm.flushPersistence();
      expect(telegram.jobs.single.group.drafts[tg]!.caption, 'new caption');
      final saved = await repo.loadPublishSnapshot(run.id);
      expect(saved!.targets[pin]!.caption, 'before');
      expect(saved.targets[tg]!.caption, 'new caption');
      expect(vm.historyController.snapshotFor(run.id)!.targets, saved.targets);
      vm.historyController.setSearchQuery('new caption');
      expect(vm.historyController.filteredRuns.single.id, run.id);
      await File(photos[1].sourcePath).writeAsBytes([9]);
      await vm.publishActiveGroup(retryFailedOnly: true);
      expect(vm.latestNotice!.kind, StudioNoticeKind.historyRetryUnsafe);
      await vm.retryHistoryRun(run.id);
      expect(vm.latestNotice!.kind, StudioNoticeKind.historyRetryUnsafe);
      expect(pins.jobs, hasLength(4));
      await File(photos[0].sourcePath).delete();
      expect(await vm.duplicateHistoryRunToStudio(run.id), isTrue);
      expect(vm.latestNotice!.kind, StudioNoticeKind.historyMissingMedia);
      expect(
        vm.orderedPhotosOf(vm.activeGroup).single.sourcePath,
        photos.last.sourcePath,
      );
      await repo.replaceWorkspace(mediaItems: [], groups: []);
      final reopened = StudioViewModel(repository: repo, loadDemoData: false);
      addTearDown(reopened.dispose);
      await reopened.hydrate();
      expect(await reopened.duplicateHistoryRunToStudio(run.id), isTrue);
      expect(reopened.latestNotice!.kind, StudioNoticeKind.historyMissingMedia);
      expect(
        reopened.orderedPhotosOf(reopened.activeGroup).single.sourcePath,
        photos.last.sourcePath,
      );
    },
  );

  test(
    'Initial insert failure never dispatches or leaves a queued run',
    () async {
      final store = _BrokenStore();
      final publisher = _Publisher(tg);
      final vm = StudioViewModel(
        repository: store,
        publishEngine: PublishEngine(publishers: {tg: publisher}),
      );
      addTearDown(vm.dispose);
      await vm.publishActiveGroup();
      expect(store.attempts, 1);
      expect(publisher.jobs, isEmpty);
      expect(vm.latestNotice!.kind, StudioNoticeKind.persistenceError);
      expect(vm.publishRunFor(vm.activeGroup.id), isNull);
      expect(vm.historyController.runs, isEmpty);
      expect(vm.isPublishingActiveGroup, isFalse);
    },
  );

  test('Shutdown drains confirmations received after cancellation', () async {
    final repo = SqliteWorkspaceRepository.inMemory();
    addTearDown(repo.close);
    final publisher = _Publisher(tg)..hold = Completer<void>();
    final vm = StudioViewModel(
      repository: repo,
      loadDemoData: false,
      publishEngine: PublishEngine(publishers: {tg: publisher}),
    )..createTextPost();
    final publishing = vm.publishActiveGroup();
    await publisher.started.future;
    final run = (await repo.loadPublishHistory()).single;
    expect(await repo.loadPublishSnapshot(run.id), isNotNull);
    vm.dispose();
    final drain = vm.flushPersistence();
    expect(publisher.token!.isCancelled, isTrue);
    await Future<void>.delayed(Duration.zero);
    publisher.hold!.complete();
    await drain;
    final saved = (await repo.loadPublishHistory()).single;
    expect(saved.targets[tg]!.remotePostId, 'published');
    await publishing;
  });

  for (final platform in [ig, pin]) {
    test(
      'Queued ${platform.name} refresh rechecks generation after manual save',
      () async {
        final vault = _Vault();
        final vm = StudioViewModel(secretVault: vault);
        addTearDown(vm.dispose);
        final key = platform == ig
            ? SecretKeys.instagramAccessToken
            : SecretKeys.pinterestAccessToken;
        final manual = vm.saveSecret(key, 'manual');
        await vault.started.future;
        final stale = platform == ig
            ? vm.handleInstagramTokenRefreshed(
                'stale',
                stamp,
                expectedGeneration: 0,
              )
            : vm.handlePinterestTokenRefreshed(
                accessToken: 'stale',
                refreshToken: 'old',
                expiresAt: stamp,
                expectedGeneration: 0,
              );
        vault.resume.complete();
        expect(await manual, isTrue);
        await stale;
        expect(vault.written, ['manual']);
        expect(
          platform == ig
              ? vm.settings.instagramSessionExpiresAt
              : vm.settings.pinterestSessionExpiresAt,
          isNot(stamp.toIso8601String()),
        );
      },
    );
  }

  test(
    'Unverified GPS export is removed and raw thumbnail is never returned',
    () async {
      final dir = await _tempDir();
      final source = await File('${dir.path}/source.jpg').writeAsBytes([1]);
      final photo = MediaItem(
        id: 'photo',
        fileName: 'source.jpg',
        sourcePath: source.path,
        thumbnailPath: source.path,
      );
      final core = _Export(stripped: false);
      for (final exporter in [null, core]) {
        expect(
          await prepareHistoryPreviewPath(
            photo,
            historyPreviewDir: '${dir.path}/history_previews',
            mediaCore: exporter,
          ),
          isNull,
        );
      }
      expect(await File(core.requests.single.outputPath).exists(), isFalse);
      expect(await source.readAsBytes(), [1]);
    },
  );

  test(
    'SQLite reopen finds hashtags, caption and board before loading details',
    () async {
      final dir = await _tempDir();
      final path = '${dir.path}/finepost.sqlite';
      final repo = SqliteWorkspaceRepository.open(databasePath: path);
      await repo.createPublishRun(
        archive,
        snapshot: PublishedPostSnapshot(
          runId: archive.id,
          capturedAt: stamp,
          targets: {
            pin: PublishedTargetSnapshot(
              platform: pin,
              hashtags: ['waterfall'],
              caption: 'After sunset',
              boardName: 'Northern Light',
            ),
          },
        ),
      );
      await repo.close();
      final reopened = SqliteWorkspaceRepository.open(databasePath: path);
      addTearDown(reopened.close);
      final history = HistoryController(repository: reopened);
      addTearDown(history.dispose);
      await history.hydrate();
      for (final q in ['#Waterfall', 'sunset', 'Northern Light']) {
        history.setSearchQuery(q);
        expect(history.filteredRuns.single.id, archive.id);
        expect(history.snapshotFor(archive.id), isNull);
      }
    },
  );

  testWidgets('Drawer shortcuts, post navigation, search Enter and arrows', (
    tester,
  ) async {
    final vm = await mount(tester);
    await tap(tester, keyed('nav_history'));
    final h = vm.historyController;
    for (final (key, tab) in [
      (LogicalKeyboardKey.digit1, tg),
      (LogicalKeyboardKey.digit2, ig),
      (LogicalKeyboardKey.digit3, pin),
    ]) {
      await press(tester, key);
      expect(h.isDrawerOpen, isTrue);
      expect(h.activePlatformTab, tab);
      await press(tester, LogicalKeyboardKey.escape);
    }
    await press(tester, LogicalKeyboardKey.keyR);
    expect(h.isDrawerOpen, isTrue);
    expect(
      h.trendFor(h.selectedRunId!, HistoryChartMetric.views),
      hasLength(6),
    );
    await press(tester, LogicalKeyboardKey.keyJ);
    expect(h.selectedRunId, 'hist_2');
    expect(h.isDrawerOpen, isTrue);
    await press(tester, LogicalKeyboardKey.keyK);
    expect(h.selectedRunId, 'hist_1');
    expect(h.isDrawerOpen, isTrue);
    await press(tester, LogicalKeyboardKey.slash);
    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(h.selectedRunId, 'hist_6');
    await press(tester, LogicalKeyboardKey.slash);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(h.selectedRunId, 'hist_1');
    expect(
      tester.widget<TextField>(keyed('history_search')).focusNode!.hasFocus,
      isFalse,
    );
    await tester.enterText(keyed('history_search'), '#oldtown');
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.enter);
    expect(h.selectedRunId, 'hist_2');
    expect(h.isDrawerOpen, isTrue);
  });

  testWidgets(
    'Horizontal trackpad pan belongs to the History filmstrip',
    (tester) async {
      final vm = await mount(tester);
      await tap(tester, keyed('nav_history'));
      await tap(tester, keyed('history_card_hist_3'));
      final frame = keyed('history_frame_0');
      await tester.ensureVisible(frame);
      await tester.pumpAndSettle();
      final start = tester.getCenter(frame);
      final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
      await pad.panZoomStart(start);
      await pad.panZoomUpdate(start, pan: const Offset(-150, 0));
      await pad.panZoomEnd();
      await tester.pumpAndSettle();
      expect(vm.historyController.isDrawerOpen, isTrue);
      expect(vm.section, AppSection.history);
      await tester.sendEventToBinding(
        PointerScrollEvent(position: start, scrollDelta: const Offset(160, 0)),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(vm.historyController.isDrawerOpen, isTrue);
      expect(vm.section, AppSection.history);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  testWidgets('Lightbox selects only the immutable preview', (tester) async {
    const frame = PublishedMediaSnapshot(
      mediaId: 'f',
      fileName: 'frame.jpg',
      sourcePath: 'changed.jpg',
      previewPath: 'preview.jpg',
    );
    final vm = await mount(tester);
    await tap(tester, keyed('nav_history'));
    vm.historyController.upsertRun(
      archive,
      snapshot: PublishedPostSnapshot(
        runId: archive.id,
        capturedAt: stamp,
        media: [frame],
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, keyed('history_card_run_9'));
    await tap(tester, keyed('history_frame_0'));
    final image = tester.widget<MediaThumbnailImage>(
      find.descendant(
        of: find.byType(HistoryLightboxDialog),
        matching: find.byType(MediaThumbnailImage),
      ),
    );
    expect(image.media.thumbnailPath, frame.previewPath);
    expect(image.media.sourcePath, isEmpty);
    expect(image.preferFullRes, isFalse);
  });

  testWidgets(
    'Persisted sandbox badge and hidden metrics survive Standard Access',
    (tester) async {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      await repo.createPublishRun(
        archive.copyWith(
          targets: {pin: archive.targets[pin]!.copyWith(isSandbox: true)},
        ),
      );
      await repo.saveMetricSnapshots(archive.id, [
        PlatformMetricsSnapshot(
          platform: pin,
          availability: MetricAvailability.available,
          capturedAt: stamp,
          views: 732,
          saves: 98,
        ),
      ]);
      final vm = StudioViewModel(repository: repo, loadDemoData: false);
      addTearDown(vm.dispose);
      await vm.hydrate();
      vm.setPinterestConfig(standardAccess: true);
      vm.setNavigationPage(AppSection.history);
      await mount(tester, viewModel: vm);
      expect(find.text('Trial / Sandbox'), findsOneWidget);
      await tap(tester, keyed('history_card_run_9'));
      expect(
        find.descendant(
          of: find.byType(HistoryInspectorDrawer),
          matching: find.text('Trial / Sandbox'),
        ),
        findsOneWidget,
      );
      expect(find.text('732'), findsNothing);
      expect(find.text('98'), findsNothing);
      expect(
        tester.widget<FpMetricTile>(keyed('history_metric_views')).value,
        '—',
      );
      expect(
        vm.historyController
            .trendFor(archive.id, HistoryChartMetric.views)
            .single
            .$2,
        isNull,
      );
    },
  );

  test(
    'Instagram diagnostics survive History filtering and localize in EN/RU',
    () async {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      await repo.createPublishRun(archive);
      await repo.saveMetricSnapshots(archive.id, [
        PlatformMetricsSnapshot(
          platform: ig,
          availability: MetricAvailability.failed,
          capturedAt: stamp,
          errorCode: 'ig_token_revoked',
          noteSafe: 'ig_insights_unavailable',
        ),
      ]);
      final history = HistoryController(repository: repo);
      addTearDown(history.dispose);
      await history.hydrate();
      final metric = history.latestMetricsByRun[archive.id]!.single;
      expect(metric.errorCode, 'ig_token_revoked');
      expect(metric.noteSafe, 'ig_insights_unavailable');
      for (final language in ['en', 'ru']) {
        final l = lookupAppLocalizations(Locale(language));
        final revoked = historyAnalyticsMessage(l, metric.errorCode!);
        final unavailable = historyAnalyticsMessage(l, metric.noteSafe!);
        expect(revoked, l.historyIgTokenRevoked);
        expect(unavailable, l.historyIgInsightsUnavailable);
        expect(revoked, contains(language == 'en' ? 'revoked' : 'отозван'));
        expect(
          unavailable,
          contains(language == 'en' ? 'unavailable' : 'недоступна'),
        );
      }
    },
  );

  testWidgets(
    'Russian provider messages never display raw codes or English notes',
    (tester) async {
      final repo = SqliteWorkspaceRepository.inMemory();
      addTearDown(repo.close);
      await repo.createPublishRun(archive);
      await repo.saveMetricSnapshots(archive.id, [
        PlatformMetricsSnapshot(
          platform: tg,
          availability: MetricAvailability.available,
          capturedAt: stamp,
          noteSafe: 'tg_embed_and_subscribers',
        ),
        PlatformMetricsSnapshot(
          platform: ig,
          availability: MetricAvailability.permissionDenied,
          capturedAt: stamp,
          errorCode: 'ig_permission_denied',
        ),
        PlatformMetricsSnapshot(
          platform: pin,
          availability: MetricAvailability.failed,
          capturedAt: stamp,
          noteSafe: 'untrusted exception',
        ),
      ]);
      final vm = StudioViewModel(repository: repo, loadDemoData: false);
      addTearDown(vm.dispose);
      await vm.hydrate();
      vm.setNavigationPage(AppSection.history);
      await mount(tester, viewModel: vm, locale: const Locale('ru'));
      final l = tester.element(keyed('history_search')).l10n;
      for (final code in const [
        'tg_embed_and_subscribers',
        'tg_private_views_unavailable',
        'tg_embed_views_unavailable',
        'tg_legacy_channel_unknown',
        'ig_insights_permission_missing',
        'ig_permission_denied',
        'pin_sandbox_no_analytics',
        'pin_partial_metrics',
        'pin_permission_denied',
        'analytics_provider_unavailable',
        'analytics_config_missing',
        'analytics_refresh_failed',
        'analytics_cancelled',
      ]) {
        final label = historyAnalyticsMessage(l, code);
        expect(label, matches(RegExp('[А-Яа-я]')));
        expect(label, isNot(contains(code)));
        if (code != 'analytics_refresh_failed') {
          expect(label, isNot(l.historyAnalyticsRefreshFailed));
        }
      }
      await tap(tester, keyed('history_card_run_9'));
      expect(find.text(l.historyTgEmbedAndSubscribers), findsOneWidget);
      await press(tester, LogicalKeyboardKey.digit2);
      expect(find.text(l.historyIgPermissionDenied), findsOneWidget);
      await press(tester, LogicalKeyboardKey.digit3);
      expect(find.text(l.historyAnalyticsRefreshFailed), findsOneWidget);
      expect(find.textContaining('untrusted exception'), findsNothing);
      expect(
        historyAnalyticsMessage(l, 'untrusted exception'),
        l.historyAnalyticsRefreshFailed,
      );
    },
  );

  test('Incomplete interactions stay unavailable, measured zero survives', () {
    PlatformMetricsSnapshot value({int? shares}) => PlatformMetricsSnapshot(
      platform: ig,
      availability: MetricAvailability.available,
      capturedAt: stamp,
      comments: 0,
      shares: shares,
    );
    expect(historyTotal([value()], HistoryChartMetric.interactions), isNull);
    expect(
      historyTotal([value(shares: 0)], HistoryChartMetric.interactions),
      0,
    );
  });

  for (final size in [const Size(900, 700), const Size(1280, 800)]) {
    for (final lang in ['en', 'ru']) {
      testWidgets('Archive and inspector at $size 2x $lang without motion', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        final vm = StudioViewModel()..setNavigationPage(AppSection.history);
        addTearDown(vm.dispose);
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: FinePostApp(viewModel: vm, locale: Locale(lang)),
          ),
        );
        await tester.pumpAndSettle();
        await tap(tester, keyed('history_card_hist_1'));
        expect(find.byType(HistoryInspectorDrawer), findsOneWidget);
        await tap(tester, keyed('history_frame_0'));
        await press(tester, LogicalKeyboardKey.escape);
        await press(tester, LogicalKeyboardKey.digit3);
        await press(tester, LogicalKeyboardKey.escape);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
