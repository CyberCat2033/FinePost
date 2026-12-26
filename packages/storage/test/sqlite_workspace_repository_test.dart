import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:finepost_storage/finepost_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  final time = DateTime.utc(2026, 12, 12, 9, 8, 7, 6, 5);
  final photo = MediaItem(
    id: 'one',
    sourcePath: '/images/one.jpg',
    fileName: 'one.jpg',
    fileSizeBytes: 12345,
    width: 2400,
    height: 1600,
    capturedAt: time,
    exif: const ExifSummary(
      cameraModel: 'Camera',
      lensModel: 'Prime',
      focalLengthMm: 35,
      aperture: 1.8,
      iso: 400,
      hasGps: true,
    ),
    sha256: 'abc',
    pHash: '0011223344556677',
    thumbnailPath: '/cache/one.jpg',
    embedding: [1, -0.5, 0.25],
    embeddingModel: 'SigLIP',
    dominantColorHex: '#F25432',
    isDuplicate: true,
    duplicateNote: 'Published in March',
    artAssetPath: 'images/one.jpg',
  );
  final second = MediaItem(
    id: 'two',
    sourcePath: '/two.png',
    fileName: 'two.png',
  );
  final group = PostGroup(
    id: 'photos',
    title: 'Горы',
    isManualLocked: true,
    sortOrder: 3,
    mediaIds: ['two', 'one'],
    coverMediaId: 'two',
    capturedAt: time,
    stylePreset: CaptionStylePreset.photojournalism,
    contextHint: 'Закат',
    tgAttachOriginals: true,
    igCropMode: InstagramCropMode.fitBlur,
    stripGps: false,
    includeExifInAi: true,
    paletteSeed: '#531002',
    drafts: {
      PlatformKind.pinterest: PlatformDraft(
        platform: PlatformKind.pinterest,
        enabled: true,
        title: 'Evening',
        caption: '🌄 "Mountain"\nHike',
        hashtags: ['#peak', '#вечер'],
        boardId: 'board',
        pinterestAllPhotos: true,
      ),
      PlatformKind.instagram: PlatformDraft(platform: PlatformKind.instagram),
    },
  );
  final text = PostGroup(
    id: 'text',
    sortOrder: 1,
    igCropMode: InstagramCropMode.crop4x5,
  );
  final target = PublishTargetState(
    platform: PlatformKind.telegram,
    status: PublishTargetStatus.partialFailed,
    remotePostId: '42',
    destinationId: '@mountains',
    remotePostIds: ['42', '43'],
    remoteUrl: 'https://example.org/42',
    commentStatus: CommentDeliveryStatus.failed,
    errorCode: 'timeout',
    errorMessageSafe: 'Timed out',
    attemptCount: 3,
    detail: 'Retry originals',
    updatedAt: time,
  );
  final run = PublishRun(
    id: 'run',
    groupId: group.id,
    groupTitle: group.title,
    photoCount: 2,
    coverPreviewPath: photo.thumbnailPath,
    coverArtAssetPath: photo.artAssetPath,
    paletteSeed: group.paletteSeed,
    tgAttachOriginals: true,
    createdAt: time,
    completedAt: time.add(const Duration(seconds: 2)),
    targets: {
      target.platform: target,
      PlatformKind.instagram: PublishTargetState(
        platform: PlatformKind.instagram,
        status: PublishTargetStatus.published,
        updatedAt: time,
      ),
    },
  );
  final snapshot = PublishedPostSnapshot(
    runId: run.id,
    groupTitle: group.title,
    paletteSeed: group.paletteSeed,
    capturedAt: time,
    media: [
      const PublishedMediaSnapshot(
        mediaId: 'two',
        fileName: 'two.png',
        sourcePath: '/two.png',
      ),
      PublishedMediaSnapshot(
        mediaId: photo.id,
        fileName: photo.fileName,
        sourcePath: photo.sourcePath,
        previewPath: photo.thumbnailPath,
        artAssetPath: photo.artAssetPath,
        width: photo.width,
        height: photo.height,
        sha256: photo.sha256,
        position: 1,
      ),
    ],
    targets: {
      PlatformKind.telegram: PublishedTargetSnapshot(
        platform: PlatformKind.telegram,
        caption: '🌄 "Mountain"\nHike',
        tgAttachOriginals: true,
      ),
      PlatformKind.instagram: PublishedTargetSnapshot(
        platform: PlatformKind.instagram,
        igCropMode: InstagramCropMode.fitBlur,
      ),
      PlatformKind.pinterest: PublishedTargetSnapshot(
        platform: PlatformKind.pinterest,
        title: 'Evening',
        hashtags: ['#peak', '#вечер'],
        boardId: 'board',
        boardName: 'Trips',
        pinterestAllPhotos: true,
      ),
    },
  );
  final metrics = PlatformMetricsSnapshot(
    platform: PlatformKind.telegram,
    availability: MetricAvailability.available,
    capturedAt: time,
    batchId: 'refresh-1',
    views: 10,
    reach: 9,
    likes: 0,
    comments: 1,
    saves: 2,
    shares: 3,
    clicks: 4,
    outboundClicks: 5,
    subscribers: 99,
  );
  final unavailable = PlatformMetricsSnapshot(
    platform: PlatformKind.instagram,
    availability: MetricAvailability.permissionDenied,
    capturedAt: time,
    noteSafe: 'Missing permission',
    errorCode: 'denied',
  );
  final older = run.copyWith(
    id: 'old',
    createdAt: time.subtract(const Duration(microseconds: 1)),
    completedAt: null,
    targets: {},
  );
  final hashes = [
    PublishedHashRecord(
      sha256: photo.sha256,
      pHash: photo.pHash,
      label: 'Mountain',
      platform: target.platform,
      publishedAt: time,
      remoteUrl: target.remoteUrl,
    ),
    const PublishedHashRecord(sha256: 'xyz', label: 'Previously published'),
  ];
  const boards = [
    PinterestBoard(
      id: 'board',
      name: 'Trips',
      description: 'Travel',
      privacy: 'public',
    ),
    PinterestBoard(id: 'other', name: 'Other'),
  ];
  const settings = AppSettings(
    canvasMode: CanvasModePreference.dynamicMaterialYou,
    brightness: AppBrightnessPreference.system,
    aiBaseUrl: 'http://localhost:9000/v1',
    aiModel: 'local:vision',
    clusteringSensitivity: 0.42,
    defaultStripGps: false,
    defaultIncludeExifInAi: true,
    defaultTgAttachOriginals: true,
    stagingProvider: StagingProviderKind.cloudflaredTunnel,
    pinterestDefaultAllPhotos: true,
    localeCode: 'ru',
    telegramChannelId: '@mountains',
    telegramDiscussionGroupId: '-10042',
    instagramUserId: '123',
    instagramAppId: '456',
    r2AccountId: 'account',
    r2BucketName: 'photos',
    r2PublicBaseUrl: 'https://images.example.org',
    cloudflaredBinaryPath: '/usr/local/bin/cloudflared',
    pinterestAppId: '987',
    pinterestStandardAccess: true,
  );

  late Directory dir;
  late String path;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('finepost_db_');
    path = p.join(dir.path, 'data', 'finepost.sqlite');
  });
  tearDown(() => dir.delete(recursive: true));

  SqliteWorkspaceRepository open({bool memory = false}) {
    final repo = memory
        ? SqliteWorkspaceRepository.inMemory()
        : SqliteWorkspaceRepository.open(databasePath: path);
    addTearDown(repo.close);
    return repo;
  }

  Future<void> seed(WorkspaceRepository repo) async {
    await repo.saveMediaItems([photo, second]);
    await repo.saveGroup(group);
    await repo.saveGroup(text);
    await repo.savePublishRun(run);
    await repo.savePublishRun(older);
    await repo.savePublishedHashes(hashes);
    await repo.saveCachedBoards(boards);
    await repo.saveSettings(settings);
  }

  Future<void> checkPersistentData(WorkspaceRepository repo) async {
    expect(await repo.loadPublishHistory(), [run, older]);
    expect(await repo.loadPublishedHashes(), hashes);
    expect(await repo.loadCachedBoards(), boards);
    expect(await repo.loadSettings(), settings);
  }

  test(
    'Instagram auth modes round-trip and legacy settings use Instagram Login',
    () async {
      final repo = open();
      for (final mode in [
        InstagramAuthMode.instagramLogin,
        InstagramAuthMode.facebookBusinessSystemUser,
      ]) {
        await repo.saveSettings(settings.copyWith(instagramAuthMode: mode));
        expect((await repo.loadSettings()).instagramAuthMode, mode);
      }
      final db = sqlite3.open(path);
      try {
        db.execute("DELETE FROM app_settings WHERE key = 'instagramAuthMode'");
      } finally {
        db.dispose();
      }
      final legacy = await repo.loadSettings();
      expect(legacy.instagramAuthMode, InstagramAuthMode.instagramLogin);
      expect(legacy.instagramUserId, settings.instagramUserId);
    },
  );

  test(
    'Unified Login stores only empty or decimal Instagram account IDs',
    () async {
      final repo = open();
      final unified = settings.copyWith(
        instagramAuthMode: InstagramAuthMode.facebookBusinessSystemUser,
      );
      for (final id in ['', '12345678901234567']) {
        await repo.saveSettings(unified.copyWith(instagramUserId: id));
        expect((await repo.loadSettings()).instagramUserId, id);
      }
      await expectLater(
        repo.saveSettings(unified.copyWith(instagramUserId: 'opaqueMarker123')),
        throwsFormatException,
      );
      expect((await repo.loadSettings()).instagramUserId, '12345678901234567');
    },
  );

  test('file reopen restores every domain field and ordering', () async {
    final repo = open();
    if (!Platform.isWindows) {
      expect((await File(path).parent.stat()).mode & 0x1ff, 0x1c0);
    }
    expect(await repo.loadSettings(), const AppSettings());
    await seed(repo);
    await repo.close();
    await repo.close();
    final reopened = open();
    expect(await reopened.loadMediaItems(), [photo, second]);
    expect(await reopened.loadGroups(), [text, group]);
    await checkPersistentData(reopened);
  });

  test(
    'schema and WAL survive repeat open, embeddings use little-endian float32',
    () async {
      for (var i = 0; i < 2; i++) {
        final repo = open();
        if (i == 0) await repo.saveMediaItems([photo]);
        await repo.close();
        final db = sqlite3.open(path);
        try {
          expect(db.userVersion, 2);
          expect(db.select('PRAGMA journal_mode').single.values.single, 'wal');
          expect(
            db
                .select('SELECT embedding_blob FROM media_items')
                .single
                .values
                .single,
            [0, 0, 128, 63, 0, 0, 0, 191, 0, 0, 128, 62],
          );
        } finally {
          db.dispose();
        }
      }
    },
  );

  test(
    'duplicate creation cannot overwrite a run from another connection',
    () async {
      final repo = open();
      final other = open();
      await repo.createPublishRun(run, snapshot: snapshot);
      await expectLater(
        other.createPublishRun(older, snapshot: snapshot),
        throwsArgumentError,
      );
      await expectLater(
        other.createPublishRun(
          run.copyWith(
            groupTitle: 'Collision',
            targets: {target.platform: target.copyWith(remotePostId: 'other')},
          ),
          snapshot: PublishedPostSnapshot(
            runId: run.id,
            capturedAt: older.createdAt,
          ),
        ),
        throwsA(isA<SqliteException>()),
      );
      expect(await other.loadPublishHistory(), [run]);
      expect(await other.loadPublishSnapshot(run.id), snapshot);
    },
  );

  test('snapshot insert failure rolls back the run and its targets', () async {
    final repo = open();
    final db = sqlite3.open(path);
    addTearDown(db.dispose);
    db.execute("""
      CREATE TRIGGER reject_snapshot BEFORE INSERT ON publish_snapshots
      BEGIN SELECT RAISE(ABORT, 'snapshot rejected'); END;
    """);
    await expectLater(
      repo.createPublishRun(run, snapshot: snapshot),
      throwsA(isA<SqliteException>()),
    );
    expect(await repo.loadPublishHistory(), isEmpty);
    expect(db.select('SELECT * FROM publish_targets'), isEmpty);
    expect(await repo.loadPublishSnapshot(run.id), isNull);
  });

  test(
    'snapshot retry only adds platforms missing from the first capture',
    () async {
      final repo = open();
      const pin = PlatformKind.pinterest;
      const tg = PlatformKind.telegram;
      await repo.createPublishRun(run);
      await repo.savePublishSnapshot(
        PublishedPostSnapshot(
          runId: run.id,
          groupTitle: snapshot.groupTitle,
          paletteSeed: snapshot.paletteSeed,
          capturedAt: time,
          media: snapshot.media,
          targets: {...snapshot.targets}..remove(pin),
        ),
      );
      await repo.savePublishSnapshot(
        PublishedPostSnapshot(
          runId: run.id,
          groupTitle: 'Edited',
          paletteSeed: '#000000',
          capturedAt: older.createdAt,
          targets: {
            tg: PublishedTargetSnapshot(platform: tg, caption: 'Edited'),
            pin: snapshot.targets[pin]!,
          },
        ),
      );
      expect(await repo.loadPublishSnapshot(run.id), snapshot);
    },
  );

  test(
    'search finds all snapshot fields across runs immediately after reopen',
    () async {
      final repo = open();
      await repo.createPublishRun(run, snapshot: snapshot);
      await repo.createPublishRun(
        older,
        snapshot: PublishedPostSnapshot(
          runId: older.id,
          capturedAt: older.createdAt,
          targets: {
            target.platform: PublishedTargetSnapshot(
              platform: target.platform,
              caption: 'Earlier',
            ),
          },
        ),
      );
      await repo.close();
      final index = await open().loadPublishSearchIndex();
      expect(index[older.id], 'earlier');
      expect(
        index[run.id],
        'горы 🌄 "mountain"\nhike evening #peak #вечер trips board',
      );
    },
  );

  test('publication tiers and metric batches survive reopen', () async {
    final repo = open();
    const pin = PlatformKind.pinterest;
    final runs = [
      for (final tier in [true, false, null])
        run.copyWith(
          id: 'tier-$tier',
          targets: {
            pin: PublishTargetState(
              platform: pin,
              updatedAt: time,
              isSandbox: tier,
            ),
          },
        ),
    ];
    for (final item in runs) {
      await repo.createPublishRun(item);
    }
    await repo.saveMetricSnapshots(runs.first.id, [metrics, unavailable]);
    await repo.close();
    final reopened = open();
    expect(await reopened.loadPublishHistory(), unorderedEquals(runs));
    final saved = await reopened.loadMetricSnapshots(runs.first.id);
    expect(saved.first.batchId, 'refresh-1');
    expect(saved.last.batchId, isNull);
  });

  test(
    'metric diagnostics are bounded and stripped of control characters',
    () async {
      final repo = open(memory: true);
      await repo.createPublishRun(run);
      await repo.saveMetricSnapshots(run.id, [
        PlatformMetricsSnapshot(
          platform: target.platform,
          availability: MetricAvailability.failed,
          capturedAt: time,
          noteSafe: 'line\n${'n' * 1000}',
          errorCode: 'code\x00${'e' * 1000}',
        ),
      ]);
      final stored = (await repo.loadMetricSnapshots(run.id)).single;
      expect(stored.noteSafe, startsWith('line n'));
      expect(stored.noteSafe, hasLength(512));
      expect(stored.errorCode, startsWith('code e'));
      expect(stored.errorCode, hasLength(128));
    },
  );

  test(
    'v2 history survives reopen, retry, and deletion of the source group',
    () async {
      final repo = open();
      await repo.saveGroup(group);
      await repo.savePublishRun(run);
      expect(await repo.loadPublishSnapshot(run.id), isNull);
      expect(await repo.loadLatestMetricsByRun(), isEmpty);
      await repo.savePublishSnapshot(snapshot);
      await repo.saveMetricSnapshots(run.id, [metrics, unavailable]);
      await repo.close();

      final reopened = open();
      expect(await reopened.loadPublishHistory(), [run]);
      expect(await reopened.loadPublishSnapshot(run.id), snapshot);
      expect(await reopened.loadMetricSnapshots(run.id), [
        metrics,
        unavailable,
      ]);

      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      db.execute(
        "UPDATE publish_targets SET profile_id='account' WHERE platform='telegram'",
      );
      final retry = run.copyWith(
        completedAt: null,
        targets: {
          target.platform: target.copyWith(
            status: PublishTargetStatus.queued,
            attemptCount: 4,
            remotePostIds: ['42', '43', '44'],
          ),
        },
      );
      await reopened.savePublishRun(retry);
      final merged = retry.copyWith(
        targets: {...run.targets, ...retry.targets},
      );
      expect(
        db
            .select(
              "SELECT profile_id FROM publish_targets WHERE platform='telegram'",
            )
            .single['profile_id'],
        'account',
      );
      expect(await reopened.loadPublishHistory(), [merged]);
      expect(await reopened.loadPublishSnapshot(run.id), snapshot);
      expect(await reopened.loadMetricSnapshots(run.id), [
        metrics,
        unavailable,
      ]);

      await reopened.savePublishSnapshot(
        PublishedPostSnapshot(
          runId: run.id,
          capturedAt: time,
          groupTitle: 'Modified draft',
        ),
      );
      await reopened.deleteGroup(group.id);
      expect(await reopened.loadGroups(), isEmpty);
      expect(await reopened.loadPublishHistory(), [merged]);
      expect(await reopened.loadPublishSnapshot(run.id), snapshot);
      expect(await reopened.loadMetricSnapshots(run.id), [
        metrics,
        unavailable,
      ]);
    },
  );

  test(
    'metrics use capture time then insertion order per run and platform',
    () async {
      final repo = open();
      await repo.savePublishRun(run);
      await repo.savePublishRun(older);
      await repo.savePublishRun(run.copyWith(id: 'empty'));
      final latest = PlatformMetricsSnapshot(
        platform: target.platform,
        availability: MetricAvailability.failed,
        capturedAt: time,
        errorCode: 'timeout',
      );
      final earlier = PlatformMetricsSnapshot(
        platform: target.platform,
        availability: MetricAvailability.available,
        capturedAt: older.createdAt,
        views: 2,
      );
      await repo.saveMetricSnapshots(run.id, [metrics, unavailable]);
      await repo.saveMetricSnapshots(run.id, [latest, earlier]);
      await repo.saveMetricSnapshots(older.id, [metrics]);
      expect(await repo.loadMetricSnapshots(run.id), [
        earlier,
        metrics,
        unavailable,
        latest,
      ]);
      expect(await repo.loadMetricSnapshots('empty'), isEmpty);
      final byRun = await repo.loadLatestMetricsByRun();
      expect(byRun.keys, unorderedEquals([run.id, older.id]));
      expect(byRun[run.id], unorderedEquals([latest, unavailable]));
      expect(byRun[older.id], [metrics]);
    },
  );

  test(
    'v1 file upgrades in place and accepts snapshots for legacy runs',
    () async {
      await File(path).parent.create(recursive: true);
      final db = sqlite3.open(path);
      try {
        db.execute(_v1Schema);
        db.execute("""
        INSERT INTO publish_runs VALUES
          ('run', 'photos', 'Горы', 2, 0, 'partiallyPublished', 123, 456);
        INSERT INTO publish_targets VALUES
          ('run:pinterest', 'run', 'pinterest', 'partialFailed', 'p1, p2',
           NULL, 'notApplicable', 'timeout', 'Timed out', 2, NULL, 456);
        PRAGMA user_version = 1;
      """);
      } finally {
        db.dispose();
      }
      final repo = open();
      final legacy = (await repo.loadPublishHistory()).single;
      expect(legacy.groupTitle, 'Горы');
      expect(legacy.createdAt.microsecondsSinceEpoch, 123);
      expect(legacy.completedAt!.microsecondsSinceEpoch, 456);
      expect(legacy.coverPreviewPath, isNull);
      final pin = legacy.targets[PlatformKind.pinterest]!;
      expect(pin.status, PublishTargetStatus.partialFailed);
      expect(pin.errorMessageSafe, 'Timed out');
      expect(pin.attemptCount, 2);
      expect(pin.destinationId, isNull);
      expect(pin.isSandbox, isNull);
      expect(pin.remotePostId, 'p1, p2');
      expect(pin.remotePostIds, isEmpty);
      expect(pin.effectiveRemotePostIds, ['p1', 'p2']);
      await repo.savePublishSnapshot(snapshot);
      await repo.saveMetricSnapshots(legacy.id, [metrics]);
      await repo.close();
      final migrated = sqlite3.open(path);
      try {
        expect(migrated.userVersion, 2);
        expect(migrated.select('PRAGMA foreign_key_check'), isEmpty);
        expect(
          migrated
              .select('SELECT profile_id, schedule_id FROM publish_runs')
              .single
              .values,
          everyElement(isNull),
        );
        expect(
          migrated
              .select('SELECT profile_id FROM publish_targets')
              .single
              .values
              .single,
          isNull,
        );
      } finally {
        migrated.dispose();
      }
      final reopened = open();
      expect(await reopened.loadPublishHistory(), [legacy]);
      expect(await reopened.loadPublishSnapshot(legacy.id), snapshot);
      expect(await reopened.loadMetricSnapshots(legacy.id), [metrics]);
    },
  );

  test('a failed v1 migration rolls back all schema changes', () async {
    await File(path).parent.create(recursive: true);
    final db = sqlite3.open(path);
    addTearDown(db.dispose);
    db.execute(_v1Schema);
    db.execute('CREATE TABLE publish_snapshots (dummy TEXT)');
    db.userVersion = 1;
    expect(() => open(), throwsA(isA<SqliteException>()));
    expect(db.userVersion, 1);
    expect(
      db.select('PRAGMA table_info(publish_runs)').map((r) => r['name']),
      isNot(contains('cover_preview_path')),
    );
    expect(
      db.select('PRAGMA table_info(publish_targets)').map((r) => r['name']),
      isNot(contains('destination_id')),
    );
  });

  test('rejects future schemas without downgrading', () async {
    await open().close();
    final db = sqlite3.open(path);
    addTearDown(db.dispose);
    db.userVersion = 3;
    expect(() => open(), throwsStateError);
    expect(db.userVersion, 3);
  });

  test(
    'replaceWorkspace cascades drafts and membership only, rolls back errors',
    () async {
      final repo = open(memory: true);
      await seed(repo);
      final invalid = group.copyWith(mediaIds: ['two', 'two']);
      await expectLater(
        repo.replaceWorkspace(mediaItems: [second], groups: [text, invalid]),
        throwsA(isA<SqliteException>()),
      );
      expect(await repo.loadMediaItems(), [photo, second]);
      expect(await repo.loadGroups(), [text, group]);
      await checkPersistentData(repo);
      final replacement = PostGroup(id: group.id, mediaIds: ['two']);
      await repo.replaceWorkspace(mediaItems: [second], groups: [replacement]);
      expect(await repo.loadMediaItems(), [second]);
      expect(await repo.loadGroups(), [replacement]);
      await checkPersistentData(repo);
    },
  );

  test(
    'incremental saves and deletes remove stale children and preserve siblings',
    () async {
      final repo = open(memory: true);
      await seed(repo);
      final updated = photo.copyWith(
        isDuplicate: false,
        duplicateNote: null,
        embedding: null,
      );
      await repo.saveMediaItems([updated]);
      expect(await repo.loadMediaItems(), [updated, second]);
      await repo.deleteMediaItem(second.id);
      expect(await repo.loadMediaItems(), [updated]);
      expect(await repo.loadGroups(), [
        text,
        group.copyWith(mediaIds: ['one'], coverMediaId: null),
      ]);
      final changed = PostGroup(id: group.id, sortOrder: 2);
      await repo.saveGroup(changed);
      expect(await repo.loadGroups(), [text, changed]);
      await repo.deleteGroup(changed.id);
      expect(await repo.loadGroups(), [text]);
      final retry = run.copyWith(
        targets: {target.platform: target.copyWith(attemptCount: 4)},
      );
      await repo.savePublishRun(retry);
      expect(await repo.loadPublishHistory(), [
        retry.copyWith(targets: {...run.targets, ...retry.targets}),
        older,
      ]);
      await repo.savePublishedHashes(hashes);
      expect(await repo.loadPublishedHashes(), hashes);
      await repo.saveCachedBoards([]);
      expect(await repo.loadCachedBoards(), isEmpty);
    },
  );

  test(
    'settings reject embedded credentials without changing saved values',
    () async {
      final repo = open(memory: true);
      await repo.saveSettings(settings);
      for (final unsafe in [
        settings.copyWith(aiBaseUrl: 'https://user:pass@example.org'),
        settings.copyWith(
          r2PublicBaseUrl: 'https://example.org/?access_token=invalid',
        ),
        settings.copyWith(aiModel: 'Bearer invalid'),
        settings.copyWith(telegramChannelId: 'token=invalid'),
      ]) {
        await expectLater(repo.saveSettings(unsafe), throwsFormatException);
        expect(await repo.loadSettings(), settings);
      }
    },
  );

  test(
    'no plaintext in database, WAL, or vault, even in target diagnostics',
    () async {
      final repo = open();
      final vaultFile = File(p.join(dir.path, 'vault.enc'));
      final vault = EncryptedFileSecretVault(
        vaultPath: vaultFile.path,
        keyPath: p.join(dir.path, 'vault.key'),
      );
      final random = Random.secure();
      final markers = <String>[];
      for (final key in SecretKeys.all) {
        final marker = base64UrlEncode(
          List.generate(24, (_) => random.nextInt(256)),
        );
        markers.add(marker);
        await vault.write(key, marker);
      }
      await repo.saveSettings(settings);
      await repo.savePublishRun(
        run.copyWith(
          targets: {
            target.platform: target.copyWith(
              errorMessageSafe: 'Bearer ${markers.first}',
              detail: 'access_token=${markers.last}',
              destinationId: 'Bearer ${markers.first}',
              remotePostIds: ['token=${markers.last}'],
            ),
          },
        ),
      );
      final loaded =
          (await repo.loadPublishHistory()).single.targets[target.platform]!;
      expect(loaded.errorMessageSafe, '[REDACTED]');
      expect(loaded.detail, 'access_token=[REDACTED]');
      expect(loaded.destinationId, '[REDACTED]');
      expect(loaded.remotePostIds, ['token=[REDACTED]']);
      await repo.saveMetricSnapshots(run.id, [
        PlatformMetricsSnapshot(
          platform: target.platform,
          availability: MetricAvailability.failed,
          capturedAt: time,
          noteSafe: 'Bearer ${markers.first}',
          errorCode: 'access_token=${markers.last}',
        ),
      ]);
      final stored = (await repo.loadMetricSnapshots(run.id)).single;
      expect(stored.noteSafe, '[REDACTED]');
      expect(stored.errorCode, 'access_token=[REDACTED]');
      expect(stored.hasAnyMetric, isFalse);
      Future<void> check(File file) async {
        final contents = latin1.decode(await file.readAsBytes());
        expect(markers.any(contents.contains), isFalse);
        expect(SecretKeys.all.any(contents.contains), isFalse);
      }

      await check(File('$path-wal'));
      await repo.close();
      await check(File(path));
      await check(vaultFile);
    },
  );
}

// Frozen v1 schema, independent of production migrations.
const _v1Schema = '''
CREATE TABLE media_items (
  id TEXT PRIMARY KEY NOT NULL, source_path TEXT NOT NULL, file_name TEXT NOT NULL,
  file_size_bytes INTEGER NOT NULL, sha256 TEXT, phash TEXT,
  width INTEGER NOT NULL, height INTEGER NOT NULL, captured_at INTEGER,
  camera_model TEXT, lens_model TEXT, exif_summary_json TEXT NOT NULL,
  thumbnail_path TEXT, embedding_blob BLOB, embedding_model TEXT,
  dominant_color_hex TEXT, is_duplicate INTEGER NOT NULL, duplicate_note TEXT,
  art_asset_path TEXT, imported_at INTEGER NOT NULL
);
CREATE TABLE post_groups (
  id TEXT PRIMARY KEY NOT NULL, title TEXT NOT NULL, is_manual_locked INTEGER NOT NULL,
  cover_media_id TEXT, sort_order INTEGER NOT NULL, captured_at INTEGER,
  context_hint TEXT NOT NULL, style_preset TEXT NOT NULL,
  tg_attach_originals INTEGER NOT NULL, ig_aspect_mode TEXT NOT NULL,
  strip_gps INTEGER NOT NULL, include_exif_in_ai INTEGER NOT NULL,
  palette_seed TEXT, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL
);
CREATE TABLE post_group_items (
  group_id TEXT NOT NULL REFERENCES post_groups(id) ON DELETE CASCADE,
  media_id TEXT NOT NULL, position INTEGER NOT NULL,
  PRIMARY KEY (group_id, media_id)
);
CREATE TABLE platform_drafts (
  group_id TEXT NOT NULL REFERENCES post_groups(id) ON DELETE CASCADE,
  platform TEXT NOT NULL, enabled INTEGER NOT NULL, caption TEXT NOT NULL,
  title TEXT NOT NULL, hashtags_json TEXT NOT NULL, board_id TEXT,
  pinterest_all_photos INTEGER NOT NULL, updated_at INTEGER NOT NULL,
  PRIMARY KEY (group_id, platform)
);
CREATE TABLE publish_runs (
  id TEXT PRIMARY KEY NOT NULL, group_id TEXT NOT NULL, group_title TEXT NOT NULL,
  photo_count INTEGER NOT NULL, tg_attach_originals INTEGER NOT NULL,
  status TEXT NOT NULL, created_at INTEGER NOT NULL, completed_at INTEGER
);
CREATE TABLE publish_targets (
  id TEXT PRIMARY KEY NOT NULL,
  run_id TEXT NOT NULL REFERENCES publish_runs(id) ON DELETE CASCADE,
  platform TEXT NOT NULL, status TEXT NOT NULL, remote_post_id TEXT,
  remote_url TEXT, comment_status TEXT NOT NULL, error_code TEXT,
  error_message_safe TEXT, attempt_count INTEGER NOT NULL, detail TEXT,
  updated_at INTEGER NOT NULL
);
CREATE INDEX targets_by_run ON publish_targets(run_id);
CREATE TABLE published_media_hashes (
  id INTEGER PRIMARY KEY AUTOINCREMENT, sha256 TEXT, phash TEXT,
  label TEXT NOT NULL, platform TEXT, published_at INTEGER, remote_url TEXT
);
CREATE UNIQUE INDEX published_identity ON published_media_hashes (
  coalesce(sha256,''), coalesce(phash,''), coalesce(platform,''), label
);
CREATE TABLE cached_boards (
  platform TEXT NOT NULL, board_id TEXT NOT NULL, name TEXT NOT NULL,
  description TEXT NOT NULL, privacy TEXT NOT NULL, synced_at INTEGER NOT NULL,
  PRIMARY KEY (platform, board_id)
);
CREATE TABLE app_settings (key TEXT PRIMARY KEY NOT NULL, value_json TEXT NOT NULL);
''';
