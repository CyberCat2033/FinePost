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
          expect(db.userVersion, 1);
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

  test('rejects future schemas without downgrading', () async {
    await open().close();
    final db = sqlite3.open(path);
    addTearDown(db.dispose);
    db.userVersion = 2;
    expect(() => open(), throwsStateError);
    expect(db.userVersion, 2);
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
      expect(await repo.loadPublishHistory(), [retry, older]);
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
            ),
          },
        ),
      );
      final loaded =
          (await repo.loadPublishHistory()).single.targets[target.platform]!;
      expect(loaded.errorMessageSafe, '[REDACTED]');
      expect(loaded.detail, 'access_token=[REDACTED]');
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
