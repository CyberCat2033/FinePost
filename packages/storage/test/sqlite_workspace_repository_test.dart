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

  const bot = PlatformAccount(
    id: 'bot',
    platform: PlatformKind.telegram,
    label: 'Bot',
    handle: '@snow_bot',
    externalId: '23',
    isDefault: true,
    sortOrder: 3,
  );
  const pin = PlatformAccount(
    id: 'pin_a',
    platform: PlatformKind.pinterest,
    appId: '123',
    standardAccess: true,
    sessionExpiresAt: '2027-01-01',
    isDefault: true,
  );
  const ig = PlatformAccount(id: 'ig', platform: PlatformKind.instagram);
  const channel = TelegramChannel(
    id: 'news',
    accountId: 'bot',
    channelId: '@news',
    label: 'News',
    discussionGroupId: '-10023',
    isDefault: true,
    sortOrder: 1,
  );
  const preset = AccountPreset(
    id: 'preset_1',
    name: 'News',
    telegramChannelId: 'news',
    instagramAccountId: 'ig',
    pinterestAccountId: 'pin_a',
    sortOrder: 2,
  );
  final draft = PlatformDraft(
    platform: bot.platform,
    accountId: bot.id,
    telegramChannelId: channel.id,
    enabled: true,
    caption: 'Snow',
  );
  final scopedGroup = group.copyWith(drafts: {bot.platform: draft});

  test(
    'updating a bot keeps its channels, deleting it clears only live references',
    () async {
      final repo = open();
      for (final account in [bot, pin, ig]) {
        await repo.saveAccount(account);
      }
      await repo.saveTelegramChannel(channel);
      await repo.saveAccountPreset(preset);
      await repo.saveGroup(scopedGroup);
      await repo.saveCachedBoards(boards, accountId: pin.id);
      await repo.saveCachedBoards(boards, accountId: bot.id);

      final changed = bot.copyWith(
        label: 'New',
        handle: '@new_bot',
        externalId: '29',
      );
      await repo.saveAccount(changed);
      await repo.close();
      final reopened = open();
      expect(await reopened.loadAccounts(), [ig, pin, changed]);
      expect(await reopened.loadTelegramChannels(), [channel]);
      expect(await reopened.loadAccountPresets(), [preset]);
      expect(await reopened.loadGroups(), [scopedGroup]);

      await reopened.deleteAccount(bot.id);
      expect(await reopened.loadAccounts(), [ig, pin]);
      expect(await reopened.loadTelegramChannels(), isEmpty);
      expect(await reopened.loadAccountPresets(), [
        preset.copyWith(telegramChannelId: null),
      ]);
      expect(await reopened.loadGroups(), [
        scopedGroup.copyWith(
          drafts: {
            bot.platform: draft.copyWith(
              accountId: null,
              telegramChannelId: null,
            ),
          },
        ),
      ]);
      expect(await reopened.loadCachedBoards(accountId: bot.id), isEmpty);
      expect(await reopened.loadCachedBoards(accountId: pin.id), hasLength(2));
      await reopened.deleteAccount(pin.id);
      expect(await reopened.loadCachedBoards(), isEmpty);
      expect(
        (await reopened.loadAccountPresets()).single.instagramAccountId,
        ig.id,
      );
      await reopened.deleteAccount(ig.id);
      expect(await reopened.loadAccountPresets(), [
        AccountPreset(
          id: preset.id,
          name: preset.name,
          sortOrder: preset.sortOrder,
        ),
      ]);
    },
  );

  test(
    'defaults are per platform for accounts and global across bots for channels',
    () async {
      final repo = open(memory: true);
      final secondBot = bot.copyWith(id: 'another', sortOrder: 0);
      final secondChannel = channel.copyWith(
        id: 'another',
        accountId: secondBot.id,
        channelId: '@other',
        sortOrder: 0,
      );
      for (final account in [bot, pin, secondBot]) {
        await repo.saveAccount(account);
      }
      expect(await repo.loadAccounts(), [
        pin,
        secondBot,
        bot.copyWith(isDefault: false),
      ]);
      await repo.saveTelegramChannel(channel);
      await repo.saveTelegramChannel(secondChannel);
      final expected = [secondChannel, channel.copyWith(isDefault: false)];
      expect(await repo.loadTelegramChannels(), expected);
      await expectLater(
        repo.saveTelegramChannel(channel.copyWith(accountId: 'missing')),
        throwsA(isA<SqliteException>()),
      );
      expect(await repo.loadTelegramChannels(), expected);
      await repo.deleteAccount(bot.id);
      expect(await repo.loadTelegramChannels(), [secondChannel]);
    },
  );

  test(
    'editing and deleting a channel preserves its bot and unrelated references',
    () async {
      final repo = open(memory: true);
      await repo.saveAccount(bot);
      await repo.saveTelegramChannel(channel);
      await repo.saveGroup(scopedGroup);
      await repo.saveAccountPreset(preset);
      final edited = channel.copyWith(
        channelId: '@edited',
        label: 'Edited',
        discussionGroupId: '',
      );
      await repo.saveTelegramChannel(edited);
      expect(await repo.loadTelegramChannels(), [edited]);
      await repo.deleteTelegramChannel(edited.id);
      expect(await repo.loadTelegramChannels(), isEmpty);
      expect(await repo.loadAccounts(), [bot]);
      expect(await repo.loadAccountPresets(), [
        preset.copyWith(telegramChannelId: null),
      ]);
      expect(await repo.loadGroups(), [
        scopedGroup.copyWith(
          drafts: {bot.platform: draft.copyWith(telegramChannelId: null)},
        ),
      ]);
    },
  );

  test(
    'preset edits keep order and deleting only the active one clears settings',
    () async {
      final repo = open(memory: true);
      final other = preset.copyWith(id: 'preset_2', sortOrder: 0);
      final edited = preset.copyWith(name: 'Local', pinterestAccountId: null);
      await repo.saveAccountPreset(preset);
      await repo.saveAccountPreset(other);
      await repo.saveAccountPreset(edited);
      expect(await repo.loadAccountPresets(), [other, edited]);
      await repo.saveSettings(settings.copyWith(activePresetId: ''));
      expect(await repo.loadSettings(), settings);
      final active = settings.copyWith(activePresetId: preset.id);
      await repo.saveSettings(active);
      expect(await repo.loadSettings(), active);
      await repo.saveSettings(settings);
      expect(await repo.loadSettings(), settings);
      await repo.saveSettings(active);
      await repo.deleteAccountPreset(other.id);
      expect(await repo.loadSettings(), active);
      await repo.deleteAccountPreset(preset.id);
      expect(await repo.loadAccountPresets(), isEmpty);
      expect(await repo.loadSettings(), settings);
    },
  );

  test(
    'board replacements isolate accounts, mixed writes only replace legacy scope',
    () async {
      final repo = open(memory: true);
      final a = boards.first.copyWith(accountId: 'pin_a');
      final b = a.copyWith(accountId: 'pin_b', name: 'B');
      final sibling = boards.last.copyWith(accountId: 'pin_b');
      await repo.saveCachedBoards([b], accountId: ' pin_a ');
      await repo.saveCachedBoards([b, sibling], accountId: 'pin_b');
      expect(await repo.loadCachedBoards(accountId: 'pin_a'), [
        b.copyWith(accountId: 'pin_a'),
      ]);
      await repo.saveCachedBoards([a], accountId: 'pin_a');
      expect(await repo.loadCachedBoards(accountId: ' pin_b '), [b, sibling]);
      final updated = b.copyWith(name: 'Updated');
      await repo.saveCachedBoards([
        boards.first,
        updated.copyWith(accountId: ' pin_b '),
      ]);
      expect(await repo.loadCachedBoards(accountId: ' '), [boards.first]);
      expect(
        await repo.loadCachedBoards(),
        unorderedEquals([boards.first, a, updated, sibling]),
      );
      await repo.saveCachedBoards([]);
      expect(
        await repo.loadCachedBoards(),
        unorderedEquals([a, updated, sibling]),
      );
      await repo.saveCachedBoards([], accountId: 'pin_a');
      expect(await repo.loadCachedBoards(), [updated, sibling]);
    },
  );

  test(
    'history and hash identities retain account and destination after deletion',
    () async {
      final repo = open();
      await repo.saveAccount(bot);
      await repo.saveTelegramChannel(channel);
      final sent = target.copyWith(
        accountId: bot.id,
        destinationId: channel.channelId,
        destinationLabel: channel.label,
      );
      final history = run.copyWith(
        targets: {
          sent.platform: sent.copyWith(destinationAddress: channel.channelId),
          pin.platform: PublishTargetState(
            platform: pin.platform,
            boardId: 'board',
            standardAccess: false,
            updatedAt: time,
          ),
        },
      );
      await repo.savePublishRun(history);
      PublishedHashRecord hash(
        String account,
        String destination, {
        String? label,
        DateTime? at,
      }) => PublishedHashRecord(
        sha256: 'sha',
        pHash: '0011223344556677',
        label: 'Snow',
        platform: bot.platform,
        accountId: account,
        destinationId: destination,
        destinationLabel: label,
        publishedAt: at,
        remoteUrl: at == null ? null : target.remoteUrl,
      );
      final first = hash(bot.id, channel.channelId, label: channel.label);
      final otherChannel = hash(bot.id, '@other', label: 'Other');
      final otherBot = hash('another', channel.channelId);
      await repo.savePublishedHashes([first, otherChannel, otherBot]);
      expect(await repo.loadPublishedHashes(), [first, otherChannel, otherBot]);
      await repo.savePublishedHashes([
        hash(bot.id, channel.channelId, label: 'Renamed'),
        hash(bot.id, channel.channelId, at: time),
      ]);
      await repo.deleteAccount(bot.id);
      await repo.close();
      final reopened = open();
      expect(await reopened.loadPublishHistory(), [history]);
      expect(await reopened.loadPublishedHashes(), [
        hash(bot.id, channel.channelId, label: 'Renamed', at: time),
        otherChannel,
        otherBot,
      ]);
    },
  );

  void createV1(Database db) {
    db.execute(File(p.join('test', 'workspace_v1.sql')).readAsStringSync());
    expect(db.userVersion, 1);
  }

  test(
    'v1 migration preserves every stored column and supports scoped writes',
    () async {
      Directory(p.dirname(path)).createSync(recursive: true);
      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      createV1(db);
      final original = {
        for (final table in [
          'app_settings',
          'media_items',
          'post_groups',
          'post_group_items',
          'platform_drafts',
          'publish_runs',
          'publish_targets',
          'published_media_hashes',
          'cached_boards',
        ])
          table: db.select('SELECT * FROM $table ORDER BY rowid'),
      };
      final repo = open();
      expect(db.userVersion, 2);
      expect(db.select('PRAGMA foreign_key_check'), isEmpty);
      for (final entry in original.entries) {
        final columns = entry.value.columnNames.join(',');
        final rows = db.select(
          'SELECT $columns FROM ${entry.key} ORDER BY rowid',
        );
        expect(rows, entry.value, reason: entry.key);
      }
      expect(
        await repo.loadSettings(),
        const AppSettings(localeCode: 'ru', telegramChannelId: '@snow'),
      );
      expect((await repo.loadMediaItems()).single.embedding, [1.0]);
      final legacy = (await repo.loadGroups()).single;
      expect(legacy.mediaIds, ['m']);
      final oldDraft = legacy.drafts[pin.platform]!;
      expect(oldDraft.accountId, isNull);
      expect(oldDraft.telegramChannelId, isNull);
      final oldRun = (await repo.loadPublishHistory()).single;
      final oldTarget = oldRun.targets[bot.platform]!;
      expect(oldTarget.remotePostId, '42');
      expect(oldTarget.accountId, isNull);
      expect(oldTarget.destinationId, isNull);
      expect(oldTarget.destinationLabel, isNull);
      expect(oldTarget.destinationAddress, isNull);
      expect(oldTarget.boardId, isNull);
      expect(oldTarget.standardAccess, isNull);
      final oldHash = (await repo.loadPublishedHashes()).single;
      expect(oldHash.accountId, isNull);
      expect(oldHash.destinationId, isNull);
      expect(oldHash.destinationLabel, isNull);
      const board = PinterestBoard(
        id: 'b',
        name: 'Snow',
        description: 'Cold',
        privacy: 'public',
      );
      expect(await repo.loadCachedBoards(accountId: ''), [board]);

      await repo.saveAccount(bot);
      await repo.saveAccount(pin);
      await repo.saveTelegramChannel(channel);
      await repo.saveAccountPreset(preset);
      await repo.saveCachedBoards([board], accountId: pin.id);
      await repo.saveGroup(scopedGroup);
      final sent = oldTarget.copyWith(
        accountId: bot.id,
        destinationId: channel.channelId,
        destinationLabel: channel.label,
      );
      final newRun = oldRun.copyWith(
        id: 'new',
        targets: {
          bot.platform: sent.copyWith(destinationAddress: channel.channelId),
          pin.platform: PublishTargetState(
            platform: pin.platform,
            boardId: board.id,
            standardAccess: true,
            updatedAt: time,
          ),
        },
      );
      await repo.savePublishRun(newRun);
      final newHash = PublishedHashRecord(
        sha256: oldHash.sha256,
        pHash: oldHash.pHash,
        label: oldHash.label,
        platform: oldHash.platform,
        accountId: bot.id,
        destinationId: channel.channelId,
        destinationLabel: channel.label,
      );
      await repo.savePublishedHashes([oldHash, newHash]);
      await repo.close();
      final reopened = open();
      expect(await reopened.loadAccounts(), [pin, bot]);
      expect(await reopened.loadTelegramChannels(), [channel]);
      expect(await reopened.loadAccountPresets(), [preset]);
      expect(await reopened.loadGroups(), [scopedGroup, legacy]);
      expect(await reopened.loadPublishHistory(), [newRun, oldRun]);
      expect(await reopened.loadPublishedHashes(), [oldHash, newHash]);
      expect(await reopened.loadCachedBoards(), [
        board,
        board.copyWith(accountId: pin.id),
      ]);
    },
  );

  test('failed board rebuild rolls back v1 DDL and allows retry', () async {
    Directory(p.dirname(path)).createSync(recursive: true);
    final db = sqlite3.open(path);
    addTearDown(db.dispose);
    createV1(db);
    db.execute('CREATE TABLE cached_boards_v1 (id TEXT)');
    expect(() => open(), throwsA(isA<SqliteException>()));
    expect(db.userVersion, 1);
    expect(db.select('SELECT * FROM cached_boards').single['synced_at'], 108);
    db.execute('DROP TABLE cached_boards_v1');
    expect((await open().loadCachedBoards()).single.id, 'b');
    expect(db.userVersion, 2);
  });

  test(
    'credential values and scoped keys never reach account metadata, SQLite or WAL',
    () async {
      final repo = open();
      await repo.saveSettings(settings);
      await repo.saveAccount(bot);
      await repo.saveTelegramChannel(channel);
      await repo.saveAccountPreset(preset);
      final random = Random.secure();
      final marker = base64UrlEncode(
        List.generate(24, (_) => random.nextInt(256)),
      );
      final token = '12345678:AA$marker';
      final hex = List.generate(
        32,
        (_) => random.nextInt(16).toRadixString(16),
      ).join();
      final unsafe = [
        token,
        hex,
        '${hex.toUpperCase()}$hex',
        for (final prefix in [
          'IGAA',
          'IGQV',
          'EAAG',
          'pina_',
          'pinr_',
          'ghp_',
          'github_pat_',
        ])
          '$prefix${marker.substring(0, 8)}',
        '123456789:$marker',
        'IGAA$marker',
        'pina_$marker',
        'Bearer $marker',
        'access_token=$marker',
        SecretKeys.telegramBotTokenFor(bot.id),
        SecretKeys.instagramAppSecretFor(ig.id),
        SecretKeys.pinterestRefreshTokenFor(pin.id),
      ];
      for (final value in unsafe) {
        await expectLater(
          repo.saveSettings(settings.copyWith(activePresetId: value)),
          throwsFormatException,
        );
        for (final account in [
          bot.copyWith(id: value),
          bot.copyWith(label: value),
          bot.copyWith(handle: value),
          bot.copyWith(externalId: value),
          bot.copyWith(appId: value),
          bot.copyWith(sessionExpiresAt: value),
        ]) {
          await expectLater(repo.saveAccount(account), throwsFormatException);
        }
        for (final changed in [
          channel.copyWith(channelId: value),
          channel.copyWith(label: value),
          channel.copyWith(discussionGroupId: value),
        ]) {
          await expectLater(
            repo.saveTelegramChannel(changed),
            throwsFormatException,
          );
        }
        await expectLater(
          repo.saveAccountPreset(preset.copyWith(name: value)),
          throwsFormatException,
        );
      }
      expect(await repo.loadSettings(), settings);
      expect(await repo.loadAccounts(), [bot]);
      expect(await repo.loadTelegramChannels(), [channel]);
      expect(await repo.loadAccountPresets(), [preset]);

      final unsafeTarget = target.copyWith(
        destinationId: token,
        destinationLabel: 'pina_$marker',
        destinationAddress: 'IGAA$marker',
        boardId: hex,
      );
      await repo.savePublishRun(
        run.copyWith(targets: {bot.platform: unsafeTarget}),
      );
      await repo.savePublishedHashes([
        PublishedHashRecord(
          label: 'Safe',
          destinationId: SecretKeys.telegramBotTokenFor(bot.id),
          destinationLabel: 'Bearer $marker',
        ),
      ]);
      final stored =
          (await repo.loadPublishHistory()).single.targets[bot.platform]!;
      final hash = (await repo.loadPublishedHashes()).single;
      expect(stored.destinationId, '[REDACTED]');
      expect(stored.destinationLabel, '[REDACTED]');
      expect(stored.destinationAddress, '[REDACTED]');
      expect(stored.boardId, '[REDACTED]');
      expect(hash.destinationId, '[REDACTED]');
      expect(hash.destinationLabel, '[REDACTED]');
      void check(String file) {
        final raw = latin1.decode(File(file).readAsBytesSync());
        expect([marker, ...unsafe].any(raw.contains), isFalse);
      }

      check('$path-wal');
      await repo.close();
      check(path);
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

  test('rejects future schemas without downgrading', () async {
    await open().close();
    final db = sqlite3.open(path);
    addTearDown(db.dispose);
    db.userVersion = SqliteWorkspaceRepository.schemaVersion + 1;
    expect(() => open(), throwsStateError);
    expect(db.userVersion, SqliteWorkspaceRepository.schemaVersion + 1);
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
