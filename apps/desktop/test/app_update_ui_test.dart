import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:finepost_desktop/src/app.dart';
import 'package:finepost_desktop/src/state/studio_view_model.dart';
import 'package:finepost_desktop/src/ui/l10n_helpers.dart';
import 'package:finepost_desktop/src/update/app_update_controller.dart';
import 'package:finepost_desktop/src/update/app_update_settings_store.dart';
import 'package:finepost_desktop/src/update/app_update_view.dart';
import 'package:finepost_storage/finepost_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'studio_shell_test.dart' show keyed, press, tap;

final _now = DateTime.utc(2026, 12, 26, 12);
const _release = 'https://github.com/CyberCat2033/FinePost/releases/tag/';

Uint8List _manifest(String version) {
  AppUpdateChangelogEntry notes(String text) => AppUpdateChangelogEntry(
    version: version,
    date: '2026-12-25',
    markdown: text,
  );
  AppUpdateArtifact artifact(AppUpdateKind kind) {
    final name = appUpdateFileName(kind, version);
    return AppUpdateArtifact(
      kind: kind,
      arch: appUpdateKindArches[kind]!.single,
      fileName: name,
      url: '${appUpdateArtifactUrlPrefix}v$version/$name',
      size: 1000,
      sha256: 'a' * 64,
    );
  }

  final payload = AppUpdatePayload(
    schemaVersion: 1,
    appId: appUpdateAppId,
    channel: 'stable',
    version: version,
    build: appUpdateBuildOf(version),
    tag: 'v$version',
    commit: 'a' * 40,
    releasedAt: '2026-12-25T12:00:00Z',
    minSupportedBuild: 0,
    notesUrl: '${_release}v$version',
    changelog: {
      'en': [
        notes('### Added\n- Faster previews\n- Improved keyboard navigation'),
      ],
      'ru': [
        notes(
          '### Добавлено\n- Быстрый предпросмотр\n- Улучшена навигация с клавиатуры',
        ),
      ],
    },
    artifacts: AppUpdateKind.values.map(artifact).toList(),
  );
  return AppUpdateEnvelope(utf8.encode(jsonEncode(payload.toJson())), [
    AppUpdateSignature('k1', Uint8List(64)),
  ]).encode();
}

class _SlowClose extends Fake implements WorkspaceRepository {
  final closing = Completer<void>();
  @override
  Future<void> close() => closing.future;
}

class _Verifier implements AppUpdateSignatureVerifier {
  bool valid = true;
  @override
  Future<bool> verify({
    required List<int> message,
    required List<int> signature,
    required List<int> publicKey,
  }) async => valid;
}

class _Rig
    implements
        AppUpdateRepository,
        AppUpdateFeedClient,
        AppUpdateDownloader,
        AppUpdateInstaller {
  AppUpdateRecord record = const AppUpdateRecord();
  AppUpdatePreferences preferences = (
    autoCheckUpdates: true,
    notifyUpdates: true,
  );
  final verifier = _Verifier();
  final events = <String>[];
  final launched = <Uri>[];
  String version = '0.2.0';
  String? feedError, verificationError, installError;
  bool busy = false, failSave = false, pause = false;
  int checks = 0, downloads = 0;
  AppUpdateInstallMode modeAllowed = AppUpdateInstallMode.automatic;
  Completer<void>? feedGate;
  AppUpdateGuard? guard;

  AppUpdateController controller({
    AppUpdateKind? kind = AppUpdateKind.linuxTarball,
    bool startup = false,
    String installedVersion = '0.1.0',
    AppUpdateRepository? repository,
  }) {
    final c = AppUpdateController(
      installed: InstalledApp(
        version: installedVersion,
        installKind: kind,
        arch: kind == AppUpdateKind.macosTarball ? 'arm64' : 'x64',
      ),
      settings: AppUpdateSettingsStore(repository ?? this),
      verifier: verifier,
      feed: this,
      installer: this,
      downloader: this,
      activeWorkBusy: () => guard?.busy ?? busy,
      onInstallFailure: guard?.recover,
      now: () => _now,
      allowStartupNetworkCheck: startup,
      openUrl: (uri) async => launched.add(uri),
    );
    addTearDown(c.dispose);
    return c;
  }

  @override
  Future<AppUpdatePreferences> loadUpdatePreferences() async => preferences;
  @override
  Future<void> saveUpdatePreferences({
    bool? autoCheckUpdates,
    bool? notifyUpdates,
  }) async {
    if (failSave) throw StateError('private detail');
    preferences = (
      autoCheckUpdates: autoCheckUpdates ?? preferences.autoCheckUpdates,
      notifyUpdates: notifyUpdates ?? preferences.notifyUpdates,
    );
  }

  @override
  Future<AppUpdateRecord> loadUpdateRecord() async => record;
  @override
  Future<void> saveUpdateRecord(AppUpdateRecord value) async => record = value;
  @override
  Future<Uint8List> fetch(String channel, CancelToken token) async {
    checks++;
    await feedGate?.future;
    if (feedError != null) throw AppUpdateFailure(feedError!);
    return _manifest(version);
  }

  @override
  Future<String> download(
    AppUpdateArtifact artifact, {
    required void Function(int, int) onProgress,
    required CancelToken token,
  }) async {
    downloads++;
    onProgress(500, artifact.size);
    if (pause) await token.onCancel;
    token.checkUpdate();
    onProgress(artifact.size, artifact.size);
    return 'archive';
  }

  @override
  Future<void> clear() async => events.add('clear');
  @override
  Future<void> finishStartup({required int runningBuild}) async =>
      events.add('start:$runningBuild');
  @override
  Future<AppUpdateInstallMode> mode(AppUpdateArtifact artifact) async =>
      modeAllowed;
  @override
  Future<void> verify(String path, AppUpdateArtifact artifact) async {
    events.add('verify');
    if (verificationError != null) throw AppUpdateFailure(verificationError!);
  }

  @override
  Future<void> install(
    String path,
    AppUpdateArtifact artifact,
    AppUpdatePayload payload,
  ) async {
    if (guard != null) {
      await guard!.beforeApply();
      events.add('flushed');
    }
    events.add('install');
    if (installError != null) throw AppUpdateFailure(installError!);
  }

  @override
  Future<void> reveal(String path) async => events.add('reveal:$path');
}

Future<StudioViewModel> _mount(
  WidgetTester tester,
  AppUpdateController c, {
  bool scaled = false,
  AppSettings settings = const AppSettings(),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = scaled
      ? const Size(900, 700)
      : const Size(1280, 800);
  addTearDown(tester.view.reset);
  final vm = StudioViewModel(initialSettings: settings);
  addTearDown(vm.dispose);
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        textScaler: TextScaler.linear(scaled ? 2 : 1),
        disableAnimations: scaled,
      ),
      child: FinePostApp(viewModel: vm, appUpdateController: c),
    ),
  );
  await tester.pumpAndSettle();
  return vm;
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
        ).readAsBytes().then(ByteData.sublistView),
      );
    }
    await loader.load();
    final icons = FontLoader('MaterialIcons');
    icons.addFont(
      File.fromUri(
        fonts.resolve('MaterialIcons-Regular.otf'),
      ).readAsBytes().then(ByteData.sublistView),
    );
    await icons.load();
  });

  test(
    'release version follows pubspec, independent of Flutter build suffix',
    () {
      final version = RegExp(
        r'^version: ([^+\s]+)',
        multiLine: true,
      ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
      expect(desktopAppVersion, version);
      expect(
        _Rig().controller(installedVersion: desktopAppVersion).installed.build,
        appUpdateBuildOf(version!),
      );
    },
  );

  test(
    'startup confirms, clears cache, checks once and joins concurrent manual requests',
    () async {
      final rig = _Rig()
        ..record = const AppUpdateRecord(pendingBuild: 100)
        ..feedGate = Completer<void>();
      final c = rig.controller(startup: true);
      await c.initialize();
      await c.initialize();
      await Future<void>.delayed(Duration.zero);
      expect(rig.events, ['start:100', 'clear']);
      expect(rig.record.confirmedBuild, 100);
      expect(rig.record.maxSeenBuild, 100);
      expect(c.state, isA<AppUpdateChecking>());
      final manual = c.checkForUpdates(manual: true);
      rig.feedGate!.complete();
      await manual;
      expect(c.state, isA<AppUpdateAvailable>());
      expect(rig.record.maxSeenBuild, 200);
      expect(rig.record.lastCheckedAt, _now);
      expect(rig.checks, 1);
      await c.initialize();
      expect(rig.checks, 1);
    },
  );

  test(
    'network is opt-in and automatic checks require a stale record and permission',
    () async {
      for (final (network, automatic, hours, count) in [
        (false, true, 25, 0),
        (true, false, 25, 0),
        (true, true, 24, 0),
        (true, true, 25, 1),
      ]) {
        final rig = _Rig()
          ..preferences = (autoCheckUpdates: automatic, notifyUpdates: true)
          ..record = AppUpdateRecord(
            lastCheckedAt: _now.subtract(Duration(hours: hours)),
          );
        final c = rig.controller(startup: network);
        await c.initialize();
        await Future<void>.delayed(Duration.zero);
        expect(rig.checks, count);
        await c.checkForUpdates(manual: true);
        expect(rig.checks, count + 1);
      }
    },
  );

  test(
    'rollback remains visible, preserves the high water mark and permits retry',
    () async {
      final rig = _Rig()
        ..record = const AppUpdateRecord(pendingBuild: 200, maxSeenBuild: 200);
      final c = rig.controller(startup: true);
      await c.initialize();
      expect(c.errorCode, AppUpdateCode.startFailed);
      expect(rig.events, ['start:100']);
      expect(rig.record.failedBuild, 200);
      expect(rig.record.pendingBuild, isNull);
      await c.checkForUpdates(manual: true);
      expect(c.offer!.payload.build, 200);
      expect(c.errorCode, AppUpdateCode.startFailed);
      rig.version = '0.1.1';
      await c.checkForUpdates();
      expect(c.errorCode, AppUpdateCode.replay);
      expect(rig.record.maxSeenBuild, 200);
    },
  );

  test(
    'dismissal survives relaunch, resets manually and never hides a newer build',
    () async {
      final rig = _Rig();
      final c = rig.controller();
      await c.checkForUpdates();
      await c.dismissBanner();
      expect(rig.record.dismissedBuild, 200);
      final next = rig.controller();
      await next.checkForUpdates();
      expect(next.shouldShowBanner, isFalse);
      expect(next.offer, isNotNull);
      await next.checkForUpdates(manual: true);
      expect(next.shouldShowBanner, isTrue);
      expect(rig.record.dismissedBuild, isNull);
      await next.dismissBanner();
      rig.version = '0.2.1';
      await next.checkForUpdates();
      expect(next.shouldShowBanner, isTrue);
    },
  );

  for (final kind in AppUpdateKind.values) {
    test('${kind.wire} verifies before automatic handoff', () async {
      final rig = _Rig();
      final c = rig.controller(kind: kind);
      await c.checkForUpdates();
      expect(c.offer!.artifact!.kind, kind);
      await c.downloadAndInstall();
      expect(rig.events, ['start:100', 'verify', 'install']);
      expect(rig.record.pendingBuild, 200);
    });
    if (kind == AppUpdateKind.windowsInstaller) continue;
    test(
      '${kind.wire} read-only verifies, waits, rechecks and reveals',
      () async {
        final rig = _Rig()..modeAllowed = AppUpdateInstallMode.revealFile;
        final c = rig.controller(kind: kind);
        await c.checkForUpdates();
        await c.downloadAndInstall();
        expect(c.state, isA<AppUpdateReadyToInstall>());
        expect(rig.events, ['start:100', 'verify']);
        await c.revealDownloadedArchive();
        expect(rig.events, ['start:100', 'verify', 'verify', 'reveal:archive']);
        expect(rig.record.pendingBuild, isNull);
      },
    );
  }

  test(
    'missing marker only opens a trusted release without downloading',
    () async {
      final rig = _Rig();
      final c = rig.controller(kind: null);
      await c.checkForUpdates();
      expect(c.offer!.mode, AppUpdateInstallMode.notifyOnly);
      await c.downloadAndInstall();
      expect(rig.downloads, 0);
      await c.openReleasePage();
      expect(rig.launched.single.toString(), '${_release}v0.2.0');
      for (final url in [
        'http://github.com/CyberCat2033/FinePost/releases/tag/v1',
        'https://github.com.example/CyberCat2033/FinePost/releases/tag/v1',
        'https://github.com/CyberCat2033/FinePost-other/releases/tag/v1',
        'https://user@github.com/CyberCat2033/FinePost/releases/tag/v1',
        '$_release../v1',
        '$_release%2e%2e/v1',
        '${_release}v1?query',
        '${_release}v1#frag',
        '${_release}v1.2.3\n',
        '${_release}v1.2.3&calc',
        '${_release}v1.2.3%0d',
        '$_release--help',
        '${_release}v1.2.3|cmd',
        '${_release}v1.2.3\u0000',
      ]) {
        expect(trustedReleaseUri(url), isNull);
      }
    },
  );

  test(
    'dispose cancels checks and downloads without late writes or notifications',
    () async {
      final rig = _Rig()..feedGate = Completer<void>();
      final c = rig.controller();
      final work = c.checkForUpdates();
      await Future<void>.delayed(Duration.zero);
      expect(rig.checks, 1);
      c.dispose();
      rig.feedGate!.complete();
      await work;
      expect(rig.record.lastCheckedAt, isNull);
      expect(rig.record.maxSeenBuild, 100);
      await c.checkForUpdates();
      expect(rig.checks, 1);

      final next = rig.controller();
      await next.checkForUpdates();
      rig.pause = true;
      final download = next.downloadAndInstall();
      await next.downloadAndInstall();
      await next.setAutoCheck(false);
      expect(next.autoCheckUpdates, isTrue);
      expect(rig.downloads, 1);
      next.dispose();
      next.cancelDownload();
      await download;
      expect(rig.events, isNot(contains('install')));
    },
  );

  test('a state listener may dispose before download starts', () async {
    final rig = _Rig();
    final c = rig.controller();
    await c.checkForUpdates();
    c.addListener(c.dispose);
    await c.downloadAndInstall();
    expect(rig.downloads, 0);
    expect(rig.events, isNot(contains('install')));
  });

  testWidgets('a slow close aborts the handoff within ten seconds', (
    tester,
  ) async {
    final repo = _SlowClose();
    final vm = StudioViewModel(repository: repo);
    addTearDown(vm.dispose);
    final guard = AppUpdateGuard(vm, repo, reopen: () {});
    final rig = _Rig()..guard = guard;
    final c = rig.controller();
    await c.checkForUpdates();
    final attempt = c.downloadAndInstall();
    await tester.pump();
    expect(vm.applyingUpdate, isTrue);
    await tester.pump(const Duration(seconds: 10));
    await attempt;
    expect(c.errorCode, AppUpdateCode.storage);
    expect(vm.applyingUpdate, isFalse);
    expect(rig.record.pendingBuild, isNull);
    repo.closing.complete();
    await tester.pump();
    expect(rig.events, isNot(contains('install')));
  });

  test(
    'a scheduled claim blocks the final guard without interrupting the queue',
    () async {
      final repo = SqliteWorkspaceRepository.inMemory();
      final vm = StudioViewModel(repository: repo, scheduleClock: () => _now);
      addTearDown(() async {
        vm.dispose();
        await vm.flushPersistence();
        await repo.close();
      });
      await repo.saveScheduledPost(
        ScheduledPost(
          id: 'later',
          groupId: 'group',
          title: 'Draft',
          scheduledAtUtc: _now.add(const Duration(hours: 1)),
          timezoneName: 'UTC',
          createdAtUtc: _now,
          updatedAtUtc: _now,
          snapshot: PublishedPostSnapshot(
            runId: 'snapshot',
            capturedAt: _now,
            groupTitle: 'Draft',
            media: const [],
            targets: {
              PlatformKind.telegram: PublishedTargetSnapshot(
                platform: PlatformKind.telegram,
                accountId: 'account',
                destinationId: 'channel',
                destinationAddress: '@example',
                caption: 'Draft',
              ),
            },
          ),
        ),
      );
      await vm.scheduleController.hydrate();
      final guard = AppUpdateGuard(vm, repo, reopen: () {});
      expect(guard.busy, isFalse);
      final pending = vm.scheduleController.publishNow('later');
      expect(guard.busy, isTrue);
      await expectLater(
        guard.beforeApply(),
        throwsA(
          isA<AppUpdateFailure>().having(
            (e) => e.code,
            'code',
            AppUpdateCode.activeWorkBusy,
          ),
        ),
      );
      await pending;
      expect(guard.busy, isFalse);
      expect(vm.scheduleController.available, isTrue);
    },
  );

  test(
    'new write restrictions during download require an explicit reveal',
    () async {
      final rig = _Rig();
      final c = rig.controller(kind: AppUpdateKind.macosTarball);
      await c.checkForUpdates();
      rig.modeAllowed = AppUpdateInstallMode.revealFile;
      await c.downloadAndInstall();
      expect(c.offer!.mode, AppUpdateInstallMode.revealFile);
      expect(rig.events, ['start:100', 'verify']);
      await c.revealDownloadedArchive();
      expect(rig.events.last, 'reveal:archive');
    },
  );

  test('busy work blocks handoff and a retry installs once', () async {
    final rig = _Rig()..busy = true;
    final c = rig.controller();
    await c.checkForUpdates();
    await c.downloadAndInstall();
    expect(c.errorCode, AppUpdateCode.activeWorkBusy);
    expect(rig.events, isNot(contains('install')));
    expect(rig.record.pendingBuild, isNull);
    rig.busy = false;
    await c.downloadAndInstall();
    expect(rig.events.last, 'install');
  });

  test(
    'real guard sees import, AI and publish even after selecting another group',
    () async {
      final vm = StudioViewModel();
      addTearDown(vm.dispose);
      final scan = vm.importPaths(['missing.jpg']);
      expect(vm.activeWorkBusy, isTrue);
      await scan;
      final ai = vm.generateAiCaptions(delay: const Duration(milliseconds: 5));
      expect(vm.activeWorkBusy, isTrue);
      await ai;
      final publish = vm.publishActiveGroup(
        delay: const Duration(milliseconds: 5),
      );
      vm.selectGroup(vm.groups.last.id);
      expect(vm.activeWorkBusy, isTrue);
      await publish;
      expect(vm.activeWorkBusy, isFalse);
    },
  );

  test(
    'handoff drains SQLite, pauses scheduling and restores the workspace on launch failure',
    () async {
      final dir = Directory.systemTemp.createTempSync('update-handoff-');
      final path = '${dir.path}/workspace.sqlite';
      final repo = SqliteWorkspaceRepository.open(databasePath: path);
      final vm = StudioViewModel(
        repository: repo,
        scheduleLockPath: '${dir.path}/schedule.lock',
      );
      addTearDown(() async {
        vm.dispose();
        await vm.flushPersistence();
        await repo.close();
        dir.deleteSync(recursive: true);
      });
      await vm.hydrate();
      final guard = AppUpdateGuard(
        vm,
        repo,
        reopen: repo.reopenAfterUpdateFailure,
      );
      final rig = _Rig()
        ..guard = guard
        ..installError = AppUpdateCode.installFailed;
      final c = rig.controller(repository: repo);
      await c.checkForUpdates();
      vm.setLocaleCode('ru');
      await c.downloadAndInstall();
      expect(c.errorCode, AppUpdateCode.installFailed);
      expect(rig.events, ['start:100', 'verify', 'flushed', 'install']);
      expect((await repo.loadSettings()).localeCode, 'ru');
      expect((await repo.loadUpdateRecord()).pendingBuild, isNull);
      expect(vm.applyingUpdate, isFalse);
      expect(vm.scheduleController.available, isTrue);
      rig.installError = null;
      await c.downloadAndInstall();
      expect(vm.applyingUpdate, isTrue);
      expect(vm.scheduleController.available, isFalse);
      final reopened = SqliteWorkspaceRepository.open(databasePath: path);
      expect((await reopened.loadUpdateRecord()).pendingBuild, 200);
      await reopened.close();
    },
  );

  test(
    'network, verification, storage and install failures expose stable codes',
    () async {
      final rig = _Rig()..feedError = AppUpdateCode.network;
      final c = rig.controller();
      await c.checkForUpdates();
      expect(c.errorCode, AppUpdateCode.network);
      rig.feedError = null;
      rig.verifier.valid = false;
      await c.checkForUpdates();
      expect(c.errorCode, AppUpdateCode.signature);
      expect(rig.record.maxSeenBuild, 100);
      rig.verifier.valid = true;
      await c.checkForUpdates();
      rig.verificationError = AppUpdateCode.checksum;
      await c.downloadAndInstall();
      expect(c.errorCode, AppUpdateCode.checksum);
      expect(rig.events, isNot(contains('install')));
      rig.verificationError = null;
      for (final code in [
        AppUpdateCode.installPermission,
        AppUpdateCode.installFailed,
      ]) {
        rig.installError = code;
        await c.downloadAndInstall();
        expect(c.errorCode, code);
        expect(rig.record.pendingBuild, isNull);
      }
      rig.failSave = true;
      await c.setAutoCheck(false);
      expect(c.autoCheckUpdates, isTrue);
      expect(c.errorCode, AppUpdateCode.storage);
    },
  );

  testWidgets(
    'startup never polls, and dialog actions traverse in both directions',
    (tester) async {
      final rig = _Rig();
      final c = rig.controller(startup: true);
      await _mount(tester, c);
      expect(rig.checks, 1);
      await tester.pump(const Duration(days: 3));
      expect(rig.checks, 1);
      final notes = Focus.of(tester.element(find.text("What's new")));
      notes.requestFocus();
      await tester.pump();
      await press(tester, LogicalKeyboardKey.enter);
      expect(find.byType(AppUpdateChangelogDialog), findsOneWidget);
      final release = Focus.of(tester.element(find.text('Open release page')));
      release.requestFocus();
      await tester.pump();
      await press(tester, LogicalKeyboardKey.tab);
      expect(Focus.of(tester.element(find.text('Close'))).hasFocus, isTrue);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await press(tester, LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(release.hasFocus, isTrue);
      await press(tester, LogicalKeyboardKey.enter);
      expect(rig.launched, hasLength(1));
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.byType(AppUpdateChangelogDialog), findsNothing);
    },
  );

  testWidgets('banner, changelog, Escape, settings, Later and manual recheck', (
    tester,
  ) async {
    final rig = _Rig();
    final c = rig.controller();
    await c.checkForUpdates();
    await _mount(tester, c);
    expect(find.text('FinePost 0.2.0 is available'), findsOneWidget);
    await tap(tester, find.text("What's new"));
    expect(find.byType(AppUpdateChangelogDialog), findsOneWidget);
    expect(find.text('Faster previews'), findsOneWidget);
    expect(find.text('Added'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.byType(AppUpdateChangelogDialog), findsNothing);
    await tap(tester, keyed('nav_settings'));
    expect(find.byType(AppUpdateBanner), findsNothing);
    expect(find.byType(AppUpdateSettingsCard), findsOneWidget);
    expect(find.text('Signed (Ed25519)'), findsOneWidget);
    await tap(tester, keyed('nav_studio'));
    await tap(tester, find.byTooltip('Later'));
    expect(keyed('app_update_banner'), findsNothing);
    await tap(tester, keyed('nav_settings'));
    expect(find.text('0.1.0 -> 0.2.0'), findsOneWidget);
    await tap(tester, find.text('Check now'));
    expect(rig.checks, 2);
    expect(c.shouldShowBanner, isTrue);
    await tap(tester, find.text('Check for updates automatically'));
    await tap(tester, find.text('Show update notifications'));
    expect(rig.preferences, (autoCheckUpdates: false, notifyUpdates: false));
    await tap(tester, keyed('nav_studio'));
    expect(keyed('app_update_banner'), findsNothing);
  });

  testWidgets(
    'settings progress, last check, localized errors and keyboard activation',
    (tester) async {
      final rig = _Rig()
        ..version = '0.1.0'
        ..feedGate = Completer<void>();
      final c = rig.controller();
      final vm = await _mount(tester, c);
      vm.setNavigationPage(AppSection.settings);
      await tester.pumpAndSettle();
      final button = find.text('Check now');
      Focus.of(tester.element(button)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.byType(FpCircularProgress), findsWidgets);
      rig.feedGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('You’re up to date'), findsOneWidget);
      expect(find.textContaining('Last checked'), findsOneWidget);
      for (final locale in ['en', 'ru']) {
        vm.setLocaleCode(locale);
        await tester.pumpAndSettle();
        final l = tester.element(find.byType(AppUpdateSettingsCard)).l10n;
        for (final entry in {
          AppUpdateCode.network: l.appUpdateNetworkError,
          AppUpdateCode.checksum: l.appUpdateVerificationError,
          AppUpdateCode.signature: l.appUpdateVerificationError,
          AppUpdateCode.storage: l.appUpdateStorageError,
          AppUpdateCode.installPermission: l.appUpdateStorageError,
          AppUpdateCode.installFailed: l.appUpdateInstallError,
          AppUpdateCode.activeWorkBusy: l.appUpdateBusyError,
          AppUpdateCode.startFailed: l.appUpdateStartupError,
          AppUpdateCode.unavailable: l.appUpdateUnavailable,
        }.entries) {
          rig.feedError = entry.key;
          await c.checkForUpdates(manual: true);
          await tester.pumpAndSettle();
          expect(find.text(entry.value), findsOneWidget);
        }
      }
    },
  );

  testWidgets(
    'download progress, cancel and retry, then reveal a verified archive',
    (tester) async {
      final rig = _Rig()
        ..modeAllowed = AppUpdateInstallMode.revealFile
        ..pause = true;
      final c = rig.controller(kind: AppUpdateKind.windowsPortable);
      await c.checkForUpdates();
      await _mount(tester, c);
      await tap(tester, find.text('Download archive'));
      expect((c.state as AppUpdateDownloading).received, 500);
      expect(find.textContaining('50%'), findsOneWidget);
      expect(find.byType(FpLinearProgress), findsOneWidget);
      await tap(tester, find.text('Cancel'));
      expect(c.state, isA<AppUpdateAvailable>());
      expect(rig.events, ['start:100']);
      rig.pause = false;
      await tap(tester, find.text('Download archive'));
      expect(rig.downloads, 2);
      await tap(tester, find.text('Reveal file'));
      expect(rig.events.last, 'reveal:archive');
    },
  );

  testWidgets(
    'active locale changes changelog and heading while dialog is open',
    (tester) async {
      final rig = _Rig();
      final c = rig.controller(kind: null);
      await c.checkForUpdates();
      final vm = await _mount(tester, c);
      await tap(tester, find.text("What's new"));
      expect(find.text('Faster previews'), findsOneWidget);
      vm.setLocaleCode('ru');
      await tester.pumpAndSettle();
      expect(find.text('Быстрый предпросмотр'), findsOneWidget);
      expect(find.text('Добавлено'), findsOneWidget);
      await tap(
        tester,
        find.descendant(
          of: find.byType(AppUpdateChangelogDialog),
          matching: find.text('Открыть страницу релиза'),
        ),
      );
      expect(rig.launched, hasLength(1));
      expect(rig.downloads, 0);
      await press(tester, LogicalKeyboardKey.escape);
    },
  );

  for (final canvas in CanvasModePreference.values) {
    for (final brightness in [
      AppBrightnessPreference.light,
      AppBrightnessPreference.dark,
    ]) {
      testWidgets('900x700 at 2x, reduced motion, $canvas $brightness', (
        tester,
      ) async {
        final rig = _Rig();
        final c = rig.controller(kind: AppUpdateKind.windowsInstaller);
        await c.checkForUpdates();
        final vm = await _mount(
          tester,
          c,
          scaled: true,
          settings: AppSettings(
            brightness: brightness,
            canvasMode: canvas,
            localeCode: 'ru',
          ),
        );
        final context = tester.element(keyed('app_update_banner'));
        expect(MediaQuery.textScalerOf(context).scale(14), 28);
        expect(MediaQuery.disableAnimationsOf(context), isTrue);
        expect(find.text('Скачать и установить'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tap(tester, find.text('Что нового'));
        expect(find.text('Быстрый предпросмотр'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await press(tester, LogicalKeyboardKey.escape);
        vm.setNavigationPage(AppSection.settings);
        await tester.pumpAndSettle();
        expect(find.byType(AppUpdateSettingsCard), findsOneWidget);
        expect(tester.takeException(), isNull);
        rig.pause = true;
        await tap(tester, find.text('Скачать и установить'));
        expect(find.byType(FpLinearProgress), findsOneWidget);
        expect(tester.takeException(), isNull);
        c.cancelDownload();
        await tester.pumpAndSettle();
      });
    }
  }
}
