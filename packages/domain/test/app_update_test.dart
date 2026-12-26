import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:finepost_domain/finepost_domain.dart';
import 'package:test/test.dart';

AppUpdateArtifact artifact(
  AppUpdateKind kind,
  String arch, {
  String tag = 'v1.2.3',
  int size = 4,
  String sha256 =
      '9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08',
}) {
  final name = appUpdateFileName(kind, tag.substring(1));
  return AppUpdateArtifact(
    kind: kind,
    arch: arch,
    fileName: name,
    url: '$appUpdateArtifactUrlPrefix$tag/$name',
    size: size,
    sha256: sha256,
  );
}

AppUpdatePayload payload({
  String version = '1.2.3',
  String channel = 'stable',
  String appId = appUpdateAppId,
  int minSupportedBuild = 0,
  List<AppUpdateArtifact>? artifacts,
}) {
  final tag = 'v$version';
  AppUpdateChangelogEntry entry(String text) => AppUpdateChangelogEntry(
    version: version,
    date: '2026-11-27',
    markdown: text,
  );
  return AppUpdatePayload(
    schemaVersion: 1,
    appId: appId,
    channel: channel,
    version: version,
    build: appUpdateBuildOf(version),
    tag: tag,
    commit: 'a' * 40,
    releasedAt: '2026-11-27T10:00:00Z',
    minSupportedBuild: minSupportedBuild,
    notesUrl: 'https://github.com/CyberCat2033/FinePost/releases/tag/$tag',
    changelog: {
      'en': [entry('### Fixed\n\n- English')],
      'ru': [entry('### Исправлено\n\n- Русский')],
    },
    artifacts:
        artifacts ??
        [
          for (final kind in AppUpdateKind.values)
            artifact(kind, appUpdateKindArches[kind]!.single, tag: tag),
        ],
  );
}

final installed = InstalledApp(
  version: '1.2.0',
  arch: 'x64',
  installKind: AppUpdateKind.linuxTarball,
);
final keys = [AppUpdateTrustedKey('k1', appUpdateBase64(Uint8List(32)))];

Uint8List envelope(Uint8List bytes) => AppUpdateEnvelope(bytes, [
  AppUpdateSignature('k1', Uint8List(64)),
]).encode();

final class Verifier implements AppUpdateSignatureVerifier {
  bool accept = true;
  List<int>? checked;
  @override
  Future<bool> verify({
    required List<int> message,
    required List<int> signature,
    required List<int> publicKey,
  }) async {
    checked = message;
    return accept;
  }
}

final class FakeFeed implements AppUpdateFeedClient {
  FakeFeed(this.bytes);
  Uint8List bytes;
  @override
  Future<Uint8List> fetch(String channel, CancelToken token) async => bytes;
}

final class FakeDownloader implements AppUpdateDownloader {
  int cleared = 0;
  @override
  Future<void> clear() async => cleared++;
  Completer<String>? gate;
  String? failure;
  @override
  Future<String> download(
    AppUpdateArtifact artifact, {
    required void Function(int, int) onProgress,
    required CancelToken token,
  }) async {
    onProgress(artifact.size ~/ 2, artifact.size);
    if (gate != null) await Future.any<Object?>([gate!.future, token.onCancel]);
    if (failure != null) throw AppUpdateFailure(failure!);
    return '/cache/${artifact.fileName}';
  }
}

final class FakeInstaller implements AppUpdateInstaller {
  AppUpdateInstallMode allowed = AppUpdateInstallMode.automatic;
  String? verifyFailure;
  final installs = <String>[];
  final startups = <int>[];
  final revealed = <String>[];
  @override
  Future<AppUpdateInstallMode> mode(AppUpdateArtifact artifact) async =>
      allowed;
  @override
  Future<void> verify(String path, AppUpdateArtifact artifact) async {
    if (verifyFailure != null) throw AppUpdateFailure(verifyFailure!);
  }

  @override
  Future<void> install(
    String path,
    AppUpdateArtifact artifact,
    AppUpdatePayload payload,
  ) async {
    installs.add(path);
  }

  @override
  Future<void> reveal(String path) async => revealed.add(path);
  @override
  Future<void> finishStartup({required int runningBuild}) async =>
      startups.add(runningBuild);
}

final class MemoryStore implements AppUpdateStateStore {
  AppUpdateRecord record = const AppUpdateRecord();
  @override
  Future<AppUpdateRecord> read() async => record;
  @override
  Future<void> write(AppUpdateRecord value) async => record = value;
}

void main() {
  test(
    'signature is checked on prefixed raw bytes before payload JSON',
    () async {
      final verifier = Verifier()..accept = false;
      final bad = Uint8List.fromList([0xff]);
      Future<AppUpdatePayload> verify() => verifyAppUpdateManifest(
        envelope(bad),
        trustedKeys: keys,
        verifier: verifier,
      );
      await expectLater(
        verify(),
        throwsA(
          isA<AppUpdateFailure>().having(
            (e) => e.code,
            'code',
            AppUpdateCode.signature,
          ),
        ),
      );
      expect(verifier.checked, [
        ...ascii.encode('finepost-app-update-v1'),
        0,
        255,
      ]);
      verifier.accept = true;
      await expectLater(
        verify(),
        throwsA(
          isA<AppUpdateFailure>().having(
            (e) => e.code,
            'code',
            AppUpdateCode.manifestInvalid,
          ),
        ),
      );
    },
  );

  test(
    'schema, filenames, URLs and artifact pairs are bound to the release',
    () {
      final fixture = payload();
      final json = fixture.toJson();
      final first = fixture.artifacts.first.toJson();
      final second = fixture.artifacts[1];
      final invalid = [
        {...json, 'schemaVersion': 2},
        {...json, 'extra': 1},
        {...json, 'tag': 'v1.2.4'},
        {...json, 'build': 10204},
        for (final suffix in [
          '../Other',
          'issues',
          'releases/tag/v1.2.4',
          'releases/tag/v1.2.3%0a',
        ])
          {
            ...json,
            'notesUrl': 'https://github.com/CyberCat2033/FinePost/$suffix',
          },
        {...json, 'minSupportedBuild': 10300},
        {
          ...json,
          'notesUrl': 'https://github.com/CyberCat2033/FinePost/../Other',
        },
        {
          ...json,
          'artifacts': [first, first],
        },
        for (final change in [
          {'arch': 'arm64'},
          {'size': 0},
          {'sha256': 'a' * 63},
          {'extra': true},
          {'url': 'https://example.com/a'},
          {'url': '${first["url"]}?token=x'},
          {'fileName': second.fileName, 'url': second.url},
          {'fileName': '../escape'},
          {'url': '${appUpdateArtifactUrlPrefix}v1.2.4/${first["fileName"]}'},
        ])
          {
            ...json,
            'artifacts': [
              {...first, ...change},
            ],
          },
      ];
      expect(
        parseAppUpdatePayload(utf8.encode(jsonEncode(json))).toJson(),
        json,
      );
      for (final value in invalid) {
        expect(
          () => parseAppUpdatePayload(utf8.encode(jsonEncode(value))),
          throwsA(isA<AppUpdateFailure>()),
        );
      }
    },
  );

  test('selection is exact across the four desktop variants', () {
    for (final kind in AppUpdateKind.values) {
      final arch = kind == AppUpdateKind.macosTarball ? 'arm64' : 'x64';
      InstalledApp app(String cpu) =>
          InstalledApp(version: '1.2.0', arch: cpu, installKind: kind);
      expect(selectAppUpdateArtifact(payload(), app(arch))!.kind, kind);
      expect(selectAppUpdateArtifact(payload(), app('other')), isNull);
    }
    final decision = decideAppUpdate(
      payload: payload(),
      installed: InstalledApp(version: '1.2.0', arch: 'x64'),
      maxSeenBuild: 0,
    );
    expect((decision as UpdateOffered).mode, AppUpdateInstallMode.notifyOnly);
  });

  test('downgrade, replay, channels and restored state', () {
    UpdateDecision decide(AppUpdatePayload p, [int seen = 0]) =>
        decideAppUpdate(payload: p, installed: installed, maxSeenBuild: seen);
    expect(installed.build, 10200);
    expect(() => appUpdateBuildOf('1.100.0'), throwsFormatException);
    expect(
      (decide(payload(version: '1.1.99')) as UpdateRejected).code,
      AppUpdateCode.replay,
    );
    expect(
      (decide(payload(), 10204) as UpdateRejected).code,
      AppUpdateCode.replay,
    );
    expect(decide(payload(), 10203), isA<UpdateOffered>());
    expect(decide(payload(version: '1.2.0')), isA<UpdateUpToDate>());
    expect(
      (decide(payload(channel: 'beta')) as UpdateRejected).code,
      AppUpdateCode.channelMismatch,
    );
    expect(
      (decide(payload(appId: 'other')) as UpdateRejected).code,
      AppUpdateCode.appMismatch,
    );
    expect(
      (decide(payload(minSupportedBuild: 10202)) as UpdateOffered).mandatory,
      isTrue,
    );
  });

  test('dated headings and UTF-8 changelog limits', () {
    const heading = '## [0.1.0] - 2026-12-26\n';
    final source = '## [Unreleased]\n- x\n$heading- Готово';
    expect(parseKeepAChangelog(source).single.markdown, '- Готово');
    final big = heading + 'Ж' * 32769;
    expect(
      () => appUpdateChangelogForRelease(
        version: '0.1.0',
        files: {'en': source, 'ru': big},
      ),
      throwsFormatException,
    );
    final many = [
      for (var i = 30; i > 0; i--) '## [0.1.$i] - 2026-12-26\n- ok',
    ].join('\n');
    expect(
      appUpdateChangelogForRelease(
        version: '0.1.30',
        files: {'en': many, 'ru': many},
      )['en'],
      hasLength(20),
    );
    for (final markdown in ['Ж' * 32769, 'a\u0000b']) {
      final data = payload().toJson();
      final entry = payload().changelog['en']!.first.toJson()
        ..['markdown'] = markdown;
      data['changelog'] = {
        'en': [entry],
        'ru': [entry],
      };
      expect(() => AppUpdatePayload.fromJson(data), throwsFormatException);
    }
  });

  group('changelog', () {
    const en = '''
# Changelog

## [Unreleased]

### Added
- Not yet

## [1.2.0] - 2026-11-20

### Fixed
* Star bullet



- Second

## [1.1.0] - 2026-11-01

### Added
- Old

[1.2.0]: https://github.com/CyberCat2033/FinePost/releases/tag/v1.2.0
''';
    const ru = '''
## [Unreleased]

## [1.2.0] - 2026-11-20

### Исправлено
- Русский
''';

    test('parses released sections and normalizes bullets', () {
      final entries = parseKeepAChangelog(en);
      expect(entries.map((e) => e.version), ['1.2.0', '1.1.0']);
      expect(entries.first.markdown, '### Fixed\n- Star bullet\n\n- Second');
      expect(entries.last.markdown, '### Added\n- Old');
      expect(entries.first.date, '2026-11-20');
    });

    test('release selection requires the version in both files', () {
      final changelog = appUpdateChangelogForRelease(
        version: '1.2.0',
        files: {'en': en, 'ru': ru},
      );
      expect(changelog['en']!.map((e) => e.version), ['1.2.0', '1.1.0']);
      expect(
        () => appUpdateChangelogForRelease(
          version: '1.3.0',
          files: {'en': en, 'ru': ru},
        ),
        throwsFormatException,
      );
      expect(
        () => appUpdateChangelogForRelease(
          version: '1.1.0',
          files: {'en': en, 'ru': ru},
        ),
        throwsFormatException,
      );
      final notes = appUpdateReleaseNotes(changelog, '1.2.0');
      expect(notes, startsWith('## English\n\n### Fixed'));
      expect(notes, contains('## Русский\n\n### Исправлено\n- Русский'));
    });

    test(
      'changes since the installed version, newest first, ru falls back to en',
      () {
        final changelog = appUpdateChangelogForRelease(
          version: '1.2.0',
          files: {'en': en, 'ru': ru},
        );
        final ruView = appUpdateChangesSince(
          changelog,
          installedVersion: '1.0.9',
          languageCode: 'ru',
        );
        expect(ruView.map((e) => e.markdown.split('\n').last), [
          '- Русский',
          '- Old',
        ]);
        expect(
          appUpdateChangesSince(
            changelog,
            installedVersion: '1.1.0',
            languageCode: 'de',
          ).map((e) => e.version),
          ['1.2.0'],
        );
        expect(
          appUpdateChangesSince(
            changelog,
            installedVersion: '1.2.0',
            languageCode: 'en',
          ),
          isEmpty,
        );
        expect(compareAppVersions('1.10.0', '1.9.9'), greaterThan(0));
      },
    );
  });

  group('coordinator', () {
    late FakeFeed feed;
    late FakeDownloader downloader;
    late FakeInstaller installer;
    late MemoryStore store;
    var busy = false;

    Future<AppUpdateService> coordinator({bool enabled = true}) async {
      feed = FakeFeed(envelope(utf8.encode(jsonEncode(payload().toJson()))));
      downloader = FakeDownloader();
      installer = FakeInstaller();
      store = MemoryStore();
      busy = false;
      return AppUpdateService(
        installed: installed,
        trustedKeys: enabled ? keys : const [],
        feed: feed,
        verifier: Verifier(),
        downloader: downloader,
        installer: installer,
        store: store,
        activeWorkBusy: () => busy,
      );
    }

    test('without keys stays unavailable', () async {
      final c = await coordinator(enabled: false);
      expect(c.state, isA<AppUpdateUnavailable>());
      await c.check();
      expect(c.state, isA<AppUpdateUnavailable>());
    });

    test('check, download, verify, install', () async {
      final c = await coordinator();
      final seen = <Type>[];
      c.states.listen((s) => seen.add(s.runtimeType));
      await c.check();
      expect(c.state, isA<AppUpdateAvailable>());
      expect(store.record.maxSeenBuild, 10203);
      await c.download();
      expect(c.state, isA<AppUpdateReadyToInstall>());
      await c.install();
      expect(installer.installs.single, endsWith('linux-x64.tar.gz'));
      expect(store.record.pendingBuild, 10203);
      expect(seen, [
        AppUpdateChecking,
        AppUpdateAvailable,
        AppUpdateDownloading,
        AppUpdateDownloading,
        AppUpdateVerifying,
        AppUpdateReadyToInstall,
        AppUpdateInstalling,
      ]);
    });

    test('disposal during install preflight stops the handoff', () async {
      final c = await coordinator();
      await c.check();
      await c.download();
      final work = c.install();
      await c.dispose();
      await work;
      expect(installer.installs, isEmpty);
      expect(store.record.pendingBuild, isNull);
    });

    test('a synchronous listener can dispose during a state event', () async {
      final c = await coordinator();
      c.states.listen((_) => unawaited(c.dispose()));
      await c.check();
      expect(store.record.maxSeenBuild, 0);
    });

    test('a replayed older manifest is refused', () async {
      final c = await coordinator();
      store.record = const AppUpdateRecord(maxSeenBuild: 10300);
      await c.check();
      expect((c.state as AppUpdateFailed).code, AppUpdateCode.replay);
    });

    test('installer narrows the mode to notify-only', () async {
      final c = await coordinator();
      installer.allowed = AppUpdateInstallMode.notifyOnly;
      await c.check();
      final offer = (c.state as AppUpdateAvailable).offer;
      expect(offer.mode, AppUpdateInstallMode.notifyOnly);
      expect(offer.artifact, isNull);
      await c.download();
      expect(c.state, isA<AppUpdateAvailable>());
    });

    test('cancelled download returns to the offer; failures keep it', () async {
      final c = await coordinator();
      await c.check();
      downloader.gate = Completer();
      final running = c.download();
      await Future<void>.delayed(Duration.zero);
      expect(c.state, isA<AppUpdateDownloading>());
      c.cancel();
      await running;
      expect(c.state, isA<AppUpdateAvailable>());
      downloader
        ..gate = null
        ..failure = AppUpdateCode.checksum;
      await c.download();
      final failed = c.state as AppUpdateFailed;
      expect(failed.code, AppUpdateCode.checksum);
      expect(failed.offer, isNotNull);
      downloader.failure = null;
      installer.verifyFailure = AppUpdateCode.packageMismatch;
      await c.download();
      expect((c.state as AppUpdateFailed).code, AppUpdateCode.packageMismatch);
    });

    test('concurrent operations and active work block installation', () async {
      final c = await coordinator();
      final running = c.check();
      await expectLater(
        c.check(),
        throwsA(
          isA<AppUpdateFailure>().having(
            (e) => e.code,
            'code',
            AppUpdateCode.busy,
          ),
        ),
      );
      await running;
      await c.download();
      busy = true;
      await c.install();
      expect((c.state as AppUpdateFailed).code, AppUpdateCode.activeWorkBusy);
      expect(installer.installs, isEmpty);
      expect(store.record.pendingBuild, isNull);
      busy = false;
      await c.download();
      await c.install();
      expect(installer.installs, hasLength(1));
    });
    test('reveal file without replacing', () async {
      final c = await coordinator();
      installer.allowed = AppUpdateInstallMode.revealFile;
      await c.check();
      await c.download();
      await c.install();
      expect(installer.revealed, hasLength(1));
      expect(installer.installs, isEmpty);
    });

    test('startup confirms the pending build by the running build', () async {
      final c = await coordinator();
      store.record = const AppUpdateRecord(
        pendingBuild: 10200,
        maxSeenBuild: 10100,
      );
      await c.confirmStartup();
      expect(installer.startups, [10200]);
      // The installed package leaves the cache once the new build runs.
      expect(downloader.cleared, 1);
      expect(store.record.pendingBuild, isNull);
      expect(store.record.confirmedBuild, 10200);
      expect(store.record.maxSeenBuild, 10200);
      store.record = const AppUpdateRecord(pendingBuild: 10203);
      await c.confirmStartup();
      expect(installer.startups, [10200, 10200]);
    });

    test(
      'a build that did not start is said so and offered as a retry',
      () async {
        final c = await coordinator();
        // The install of 10203 handed over, but the running build is older:
        // the new one did not start and the previous one came back.
        store.record = const AppUpdateRecord(pendingBuild: 10203);
        await c.confirmStartup();
        expect(installer.startups, [10200]);
        // Kept for the offered retry.
        expect(downloader.cleared, 0);
        expect(store.record.failedBuild, 10203);
        expect(store.record.pendingBuild, isNull);
        final failed = c.state as AppUpdateFailed;
        expect(failed.code, AppUpdateCode.startFailed);
        expect(failed.offer, isNull);
        expect(
          AppUpdateRecord.fromJson(store.record.toJson()).failedBuild,
          10203,
        );
        // The same build is offered again only as that failure, with a retry.
        await c.check();
        final again = c.state as AppUpdateFailed;
        expect(again.code, AppUpdateCode.startFailed);
        expect(again.offer!.payload.build, 10203);
        await c.download();
        expect(c.state, isA<AppUpdateReadyToInstall>());
        // Once a build at least as new runs, the failure is forgotten.
        store.record = const AppUpdateRecord(failedBuild: 10100);
        await c.confirmStartup();
        expect(store.record.failedBuild, isNull);
      },
    );
  });
}
