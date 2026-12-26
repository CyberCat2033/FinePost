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
        destinationAddress: '123',
        instagramAuthMode: InstagramAuthMode.facebookBusinessSystemUser,
        status: PublishTargetStatus.published,
        updatedAt: time,
      ),
    },
  );
  final snapshot = PublishedPostSnapshot(
    runId: run.id,
    groupTitle: group.title,
    paletteSeed: group.paletteSeed,
    stripGps: false,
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
        accountId: 'bot',
        destinationId: 'news',
        destinationLabel: 'News',
        destinationAddress: '@news',
        caption: '🌄 "Mountain"\nHike',
        tgAttachOriginals: true,
      ),
      PlatformKind.instagram: PublishedTargetSnapshot(
        platform: PlatformKind.instagram,
        destinationAddress: '123',
        instagramAuthMode: InstagramAuthMode.facebookBusinessSystemUser,
        igCropMode: InstagramCropMode.fitBlur,
      ),
      PlatformKind.pinterest: PublishedTargetSnapshot(
        platform: PlatformKind.pinterest,
        accountId: 'pin_a',
        destinationId: 'board',
        title: 'Evening',
        hashtags: ['#peak', '#вечер'],
        boardId: 'board',
        standardAccess: false,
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
  final unifiedAccount = ig.copyWith(
    instagramAuthMode: InstagramAuthMode.facebookBusinessSystemUser,
    externalId: '00123456789012345',
  );

  test('Instagram account auth mode survives an update and reopen', () async {
    final repo = open();
    await repo.saveAccount(ig.copyWith(externalId: 'legacy'));
    await repo.saveAccount(unifiedAccount);
    await repo.close();
    final reopened = open();
    expect(await reopened.loadAccounts(), [unifiedAccount]);
    for (final id in ['', '123x', ' 123', '12 3', '+123', '123\n']) {
      await expectLater(
        reopened.saveAccount(unifiedAccount.copyWith(externalId: id)),
        throwsFormatException,
      );
    }
    final db = sqlite3.open(path);
    addTearDown(db.dispose);
    for (final column in [
      "instagram_auth_mode='unknown'",
      "external_id='123x'",
    ]) {
      expect(
        () => db.execute('UPDATE platform_accounts SET $column'),
        throwsA(isA<SqliteException>()),
      );
    }
    expect(await reopened.loadAccounts(), [unifiedAccount]);
    await reopened.saveAccount(ig);
    expect(await reopened.loadAccounts(), [ig]);
  });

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
      for (final id in ['opaqueMarker123', ' 123', '123 ', ' ']) {
        await expectLater(
          repo.saveSettings(unified.copyWith(instagramUserId: id)),
          throwsFormatException,
        );
      }
      expect((await repo.loadSettings()).instagramUserId, '12345678901234567');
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

  const v5Columns = {
    'media_items': {
      'sharpness_score': 'REAL',
      'is_culled': 'INTEGER',
      'cull_reason': 'TEXT',
      'burst_group_id': 'TEXT',
    },
    'post_groups': {'watermark_json': 'TEXT'},
    'platform_drafts': {
      'language_config_json': 'TEXT',
      'language_variants_json': 'TEXT',
    },
  };

  const v6Columns = {
    'media_items': {'media_kind': 'TEXT', 'video_metadata_json': 'TEXT'},
    'publish_targets': {'intermediate_upload_id': 'TEXT'},
  };

  void downgradeColumns(Database db, int version) {
    for (final table in [
      ...v6Columns.entries,
      if (version < 5) ...v5Columns.entries,
    ]) {
      for (final column in table.value.keys) {
        db.execute('ALTER TABLE ${table.key} DROP COLUMN $column');
      }
    }
    db.execute("DELETE FROM app_settings WHERE key='videoExport'");
    db.userVersion = version;
  }

  void checkV6(Database db) {
    expect(SqliteWorkspaceRepository.schemaVersion, 6);
    expect(db.userVersion, 6);
    for (final table in [...v5Columns.entries, ...v6Columns.entries]) {
      final columns = db.select('PRAGMA table_info(${table.key})');
      for (final column in table.value.entries) {
        final info = columns.singleWhere((r) => r['name'] == column.key);
        expect(info['type'], column.value);
        final defaultValue = switch (column.key) {
          'is_culled' => '0',
          'media_kind' => "'photo'",
          _ => null,
        };
        expect(info['notnull'], defaultValue == null ? 0 : 1);
        expect(info['dflt_value'], defaultValue);
      }
    }
    expect(
      db.select('PRAGMA table_info(publish_runs)').map((r) => r['name']),
      contains('schedule_id'),
    );
    expect(
      db
          .select('PRAGMA index_info(idx_scheduled_posts_status_time)')
          .map((r) => r['name']),
      ['status', 'scheduled_at_utc'],
    );
    expect(
      db.select('PRAGMA table_info(publish_targets)').map((r) => r['name']),
      contains('instagram_auth_mode'),
    );
    expect(
      db.select(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'",
      ),
      hasLength(15),
    );
    expect(db.select('PRAGMA foreign_key_check'), isEmpty);
  }

  ScheduledPost scheduled({
    String id = 'schedule',
    PublishedPostSnapshot? capture,
  }) => ScheduledPost(
    id: id,
    groupId: group.id,
    title: 'Winter',
    scheduledAtUtc: time,
    timezoneName: 'MSK',
    snapshot: capture ?? snapshot,
    createdAtUtc: time,
    updatedAtUtc: time,
  );

  const mark = WatermarkConfig(
    mode: WatermarkMode.png,
    logoPath: '/images/印.png',
    anchor: WatermarkAnchor.centerLeft,
    opacity: 0.9,
    scale: 0.4,
    marginRatio: 0.06,
    applyToTelegramOriginals: true,
  );
  final bilingual = PlatformLanguageConfig(
    primaryLanguage: 'EN',
    secondaryLanguage: 'RU',
    bilingualSeparator: '\n—\n',
  );

  final video = MediaItem(
    id: 'clip',
    kind: MediaKind.video,
    fileName: 'clip.mov',
    sourcePath: '/video/clip.mov',
    thumbnailPath: '/cache/cover.jpg',
    width: 1920,
    height: 1080,
    fileSizeBytes: 12345678,
    video: VideoMetadata(
      durationMs: 12000,
      fps: 29.97,
      videoCodec: 'H264',
      audioCodec: 'AAC',
      hasAudio: true,
      bitrateBps: 8000000,
      rotationDegrees: 90,
      coverTimestampMs: 3000,
      keyframePaths: ['/cache/1.jpg', '/cache/2.jpg'],
      hasGpsMetadata: true,
    ),
  );

  test(
    'v5 rows migrate as photos and v6 repairs a partially added column set',
    () async {
      final repo = open();
      await seed(repo);
      final scored = photo.copyWith(sharpnessScore: 44.5);
      await repo.saveMediaItems([scored]);
      await repo.close();
      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      downgradeColumns(db, 5);
      final upgraded = open();
      checkV6(db);
      expect(await upgraded.loadMediaItems(), [scored, second]);
      await checkPersistentData(upgraded);
      await upgraded.saveMediaItems([video]);
      await upgraded.close();
      db.execute('''
      ALTER TABLE publish_targets DROP COLUMN intermediate_upload_id;
      PRAGMA user_version = 5;
    ''');
      for (var i = 0; i < 2; i++) {
        final reopened = open();
        checkV6(db);
        expect(await reopened.loadMediaItems(), [scored, second, video]);
        await checkPersistentData(reopened);
        await reopened.close();
      }
    },
  );

  test(
    'v6 media, history and scheduled frames survive reopen and item updates',
    () async {
      final repo = open();
      await repo.saveMediaItems([photo, video]);
      final capture = snapshot.copyWith(
        media: [
          PublishedMediaFrame(
            mediaId: video.id,
            fileName: video.fileName,
            sourcePath: video.sourcePath,
            previewPath: video.thumbnailPath,
            kind: video.kind,
            video: video.video,
          ),
        ],
      );
      await repo.createPublishRun(run, snapshot: capture);
      await repo.saveScheduledPost(scheduled(capture: capture));
      await repo.close();
      final reopened = open();
      expect(await reopened.loadMediaItems(), [photo, video]);
      expect(await reopened.loadPublishSnapshot(run.id), capture);
      expect((await reopened.loadScheduledPosts()).single.snapshot, capture);
      final changed = video.copyWith(
        video: video.video!.copyWith(coverTimestampMs: 100),
      );
      await reopened.saveMediaItems([changed]);
      expect(await reopened.loadMediaItems(), [photo, changed]);
      final replacement = photo.copyWith(id: video.id);
      await reopened.saveMediaItems([replacement]);
      expect(await reopened.loadMediaItems(), [photo, replacement]);
      expect(await reopened.loadPublishSnapshot(run.id), capture);
    },
  );

  test(
    'invalid metadata leaves the video kind, poster and adjacent rows intact',
    () async {
      final repo = open();
      final other = video.copyWith(id: 'other');
      await repo.saveMediaItems([photo, video, other]);
      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      for (final raw in [
        null,
        '{',
        '[]',
        '{}',
        '{"durationMs":-1}',
        '{"durationMs":"bad"}',
        '{"durationMs":123,"keyframePaths":[42]}',
      ]) {
        db.execute('UPDATE media_items SET video_metadata_json=? WHERE id=?', [
          raw,
          video.id,
        ]);
        expect(await repo.loadMediaItems(), [
          photo,
          video.copyWith(video: null),
          other,
        ]);
      }
    },
  );

  test(
    'intermediate uploads persist independently and can be replaced and cleared',
    () async {
      const ig = PlatformKind.instagram;
      const pin = PlatformKind.pinterest;
      final repo = open();
      final uploading = run.copyWith(
        targets: {
          ig: PublishTargetState(
            platform: ig,
            status: PublishTargetStatus.staging,
            intermediateUploadId: 'container',
            updatedAt: time,
          ),
          pin: PublishTargetState(
            platform: pin,
            status: PublishTargetStatus.partialFailed,
            remotePostIds: ['confirmed'],
            intermediateUploadId: 'media',
            updatedAt: time,
          ),
        },
      );
      await repo.createPublishRun(uploading);
      await repo.close();
      final reopened = open();
      final restored = (await reopened.loadPublishHistory()).single;
      expect(restored, uploading);
      expect(restored.targets[ig]!.effectiveRemotePostIds, isEmpty);
      expect(restored.targets[pin]!.effectiveRemotePostIds, ['confirmed']);
      final updated = restored.copyWith(
        targets: {
          ig: restored.targets[ig]!.copyWith(
            intermediateUploadId: 'replacement',
          ),
          pin: restored.targets[pin]!.copyWith(intermediateUploadId: null),
        },
      );
      await reopened.savePublishRun(updated);
      expect(await reopened.loadPublishHistory(), [updated]);
    },
  );

  test(
    'video metadata privacy persists independently of photo GPS removal',
    () async {
      final repo = open();
      final prefs = settings.copyWith(
        defaultStripGps: true,
        videoExport: settings.videoExport.copyWith(stripMetadata: false),
      );
      await repo.saveSettings(prefs);
      await repo.close();
      final reopened = open();
      final restored = await reopened.loadSettings();
      expect(restored.defaultStripGps, isTrue);
      expect(restored.videoExport.stripMetadata, isFalse);
      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      db.execute("""UPDATE app_settings SET value_json='{"maxExportWidth":720}'
                  WHERE key='videoExport'""");
      final legacy = await reopened.loadSettings();
      expect(legacy.videoExport.maxExportWidth, 720);
      expect(legacy.videoExport.stripMetadata, isTrue);
      expect(legacy.defaultStripGps, isTrue);
    },
  );

  test(
    'video export settings round-trip and damaged values restore CPU defaults',
    () async {
      final repo = open();
      const custom = VideoExportSettings(
        ffmpegPath: '/local tools/ffmpeg',
        ffprobePath: '/local tools/ffprobe',
        enableHardwareEncoding: true,
        autoTranscodeTelegramOver50Mb: true,
        maxExportWidth: 720,
        maxExportHeight: 1280,
      );
      final prefs = settings.copyWith(videoExport: custom);
      await repo.saveSettings(prefs);
      await repo.close();
      final reopened = open();
      expect(await reopened.loadSettings(), prefs);
      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      for (final raw in [
        '{',
        '{"enableHardwareEncoding":"true"}',
        '{"enableHardwareEncoding":true,"maxExportWidth":0}',
      ]) {
        db.execute(
          "UPDATE app_settings SET value_json=? WHERE key='videoExport'",
          [raw],
        );
        expect(await reopened.loadSettings(), settings);
      }
      await reopened.saveSettings(settings);
      expect(await reopened.loadSettings(), settings);
    },
  );

  test(
    'v5 round-trips culling, watermark override and multilingual drafts, then clears them',
    () async {
      final repo = open();
      await seed(repo);
      final frame = photo.copyWith(
        sharpnessScore: 18.125,
        isCulled: true,
        cullReason: CullReason.burstDuplicate,
        burstGroupId: 'burst:two',
      );
      final best = second.copyWith(
        sharpnessScore: 124.5,
        burstGroupId: 'burst:two',
      );
      final draft = group.drafts[PlatformKind.pinterest]!.copyWith(
        languageConfig: bilingual,
        languageVariants: {
          'en+ru': CaptionVariant(
            caption: 'Evening / Вечер',
            title: 'Moon',
            hashtags: ['#peak', '#гора'],
          ),
          'ja': CaptionVariant(caption: '月'),
        },
      );
      final configured = group.copyWith(
        watermarkOverride: mark,
        drafts: {...group.drafts, draft.platform: draft},
      );
      final disabled = text.copyWith(
        watermarkOverride: const WatermarkConfig.off(),
      );
      await repo.saveMediaItems([frame, best]);
      await repo.saveGroup(configured);
      await repo.saveGroup(disabled);
      await repo.close();
      final reopened = open();
      expect(await reopened.loadMediaItems(), [frame, best]);
      expect(await reopened.loadGroups(), [disabled, configured]);
      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      expect(
        db
            .select("SELECT cull_reason FROM media_items WHERE id='one'")
            .single['cull_reason'],
        'burst_duplicate',
      );
      await reopened.saveMediaItems([photo, second]);
      await reopened.saveGroup(group);
      expect(await reopened.loadMediaItems(), [photo, second]);
      expect(await reopened.loadGroups(), [disabled, group]);
    },
  );

  test(
    'v5 settings and snapshot watermark survive reopen and history merging',
    () async {
      final repo = open();
      final prefs = settings.copyWith(
        defaultWatermark: mark,
        defaultCaptionLanguages: {
          PlatformKind.telegram: bilingual,
          PlatformKind.instagram: PlatformLanguageConfig(
            primaryLanguage: 'zh-Hant',
          ),
        },
        cullBlurThreshold: 16.25,
        cullBurstHammingThreshold: 13,
      );
      final capture = snapshot.copyWith(
        watermark: mark,
        watermarkLogoSha256: 'ab' * 32,
        coverMediaId: 'one',
      );
      await repo.saveSettings(prefs);
      await repo.createPublishRun(run, snapshot: capture.copyWith(targets: {}));
      await repo.savePublishSnapshot(snapshot);
      await repo.saveScheduledPost(scheduled(capture: capture));
      await repo.close();
      final reopened = open();
      expect(await reopened.loadSettings(), prefs);
      expect(await reopened.loadPublishSnapshot(run.id), capture);
      expect((await reopened.loadScheduledPosts()).single.snapshot, capture);
      final index = await reopened.loadPublishSearchIndex();
      expect(index[run.id], contains('mountain'));
      expect(index[run.id], isNot(contains('印.png')));
    },
  );

  test(
    'bad v5 JSON is isolated per field, variant, platform and snapshot',
    () async {
      final repo = open();
      await seed(repo);
      await repo.savePublishSnapshot(snapshot);
      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      db.execute(r'''
      UPDATE media_items SET cull_reason='unknown' WHERE id='one';
      UPDATE post_groups SET watermark_json='{' WHERE id='photos';
      UPDATE platform_drafts SET language_config_json='[]', language_variants_json='invalid';
      UPDATE platform_drafts SET language_variants_json='{
        "ru":{"caption":"Горы","hashtags":["#лес"]},
        "de":{"caption":42},"fr":{"caption":"soir","hashtags":[1]},
        "bad+key+name":{"caption":"ignored"},"pt":false
      }' WHERE platform='pinterest';
      UPDATE app_settings SET value_json='{' WHERE key='defaultWatermark';
      UPDATE app_settings SET value_json='{"telegram":{"primaryLanguage":"RU"},
        "instagram":{"primaryLanguage":"??"},"unknown":{}}' WHERE key='defaultCaptionLanguages';
      UPDATE app_settings SET value_json='"bad"' WHERE key='cullBlurThreshold';
      UPDATE app_settings SET value_json='72' WHERE key='cullBurstHammingThreshold';
      UPDATE publish_snapshots SET targets_json=json_set(targets_json, '$.watermark',
        json('{"mode":"text","text":[],"applyToTelegramOriginals":true}'));
    ''');
      expect(await repo.loadMediaItems(), [photo, second]);
      final groups = await repo.loadGroups();
      expect(groups.first, text);
      final loaded = groups.last;
      expect(loaded.watermarkOverride!.isEnabled, isTrue);
      expect(loaded.watermarkOverride!.validate(), isNotNull);
      final draft = loaded.drafts[PlatformKind.pinterest]!;
      expect(draft.languageConfig, isNull);
      expect(draft.caption, group.drafts[draft.platform]!.caption);
      expect(draft.languageVariants, {
        'ru': CaptionVariant(caption: 'Горы', hashtags: ['#лес']),
      });
      expect(loaded.drafts[PlatformKind.instagram]!.languageVariants, isEmpty);
      expect(
        await repo.loadSettings(),
        settings.copyWith(
          defaultCaptionLanguages: {
            PlatformKind.telegram: PlatformLanguageConfig(
              primaryLanguage: 'ru',
            ),
          },
        ),
      );
      expect(
        await repo.loadPublishSnapshot(run.id),
        snapshot.copyWith(hasCorruptWatermark: true),
      );
      db.execute("UPDATE publish_snapshots SET targets_json='{'");
      expect(await repo.loadPublishSnapshot(run.id), isNull);
      expect(
        (await repo.loadPublishSearchIndex())[run.id],
        group.title.toLowerCase(),
      );
    },
  );

  test(
    'corrupt watermarks quarantine only the damaged schedule and block claims',
    () async {
      final repo = open();
      final valid = scheduled(
        id: 'valid',
        capture: snapshot.copyWith(watermark: mark),
      );
      await repo.saveScheduledPost(valid);
      await repo.saveScheduledPost(scheduled(id: 'damaged'));
      await repo.createPublishRun(run, snapshot: snapshot);
      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      for (final raw in [
        '[]',
        '"bad"',
        '{}',
        '{"mode":"png"}',
        '{"mode":"text","text":[]}',
        '{"mode":"unknown"}',
      ]) {
        db.execute(
          r"""
        UPDATE scheduled_posts SET snapshot_json=json_set(snapshot_json,
          '$.targets.watermark',json(?)) WHERE id='damaged'
      """,
          [raw],
        );
        db.execute(
          r"UPDATE publish_snapshots SET targets_json=json_set(targets_json, '$.watermark', json(?))",
          [raw],
        );
        expect(await repo.loadScheduledPosts(), [valid], reason: raw);
        expect(
          await repo.claimScheduledPost(
            'damaged',
            instanceId: 'worker',
            claimedAtUtc: time,
            allowMissed: true,
          ),
          isFalse,
        );
        expect(
          await repo.loadPublishSnapshot(run.id),
          snapshot.copyWith(hasCorruptWatermark: true),
        );
      }
      expect(db.select('SELECT id FROM scheduled_posts'), hasLength(2));
      db.execute(r"""
      UPDATE scheduled_posts SET snapshot_json=json_set(snapshot_json, '$.targets.watermark', null) WHERE id='damaged';
      UPDATE publish_snapshots SET targets_json=json_set(targets_json, '$.watermark', null);
    """);
      expect(await repo.loadPublishSnapshot(run.id), snapshot);
      expect(
        await repo.loadScheduledPosts(),
        containsAll([valid, scheduled(id: 'damaged')]),
      );
      db.execute(
        "UPDATE scheduled_posts SET snapshot_json=? WHERE id='damaged'",
        [
          jsonEncode({
            ...snapshot.toJson(),
            'watermark': {'mode': 'unknown'},
          }),
        ],
      );
      expect(await repo.loadScheduledPosts(), [valid]);
      await repo.saveScheduledPost(
        scheduled(
          id: 'damaged',
          capture: snapshot.copyWith(hasCorruptWatermark: true),
        ),
      );
      expect(await repo.loadScheduledPosts(), [valid]);
    },
  );

  test(
    'nested settings reject credentials before replacing existing values',
    () async {
      final repo = open();
      await repo.saveSettings(settings);
      for (final config in [
        settings.copyWith(
          videoExport: const VideoExportSettings(ffmpegPath: 'token=invalid'),
        ),
        settings.copyWith(
          videoExport: const VideoExportSettings(ffprobePath: 'token=invalid'),
        ),
        settings.copyWith(
          defaultWatermark: const WatermarkConfig(
            mode: WatermarkMode.text,
            text: 'token=invalid',
          ),
        ),
        settings.copyWith(
          defaultCaptionLanguages: {
            PlatformKind.telegram: bilingual.copyWith(
              bilingualSeparator: 'token=invalid',
            ),
          },
        ),
      ]) {
        await expectLater(repo.saveSettings(config), throwsFormatException);
        expect(await repo.loadSettings(), settings);
      }
    },
  );

  test('v4 to v6 preserves existing rows, defaults and repeated opens', () async {
    final repo = open();
    await seed(repo);
    await repo.saveScheduledPost(scheduled());
    await repo.savePublishSnapshot(snapshot);
    await repo.close();
    final db = sqlite3.open(path);
    addTearDown(db.dispose);
    downgradeColumns(db, 4);
    db.execute(
      "DELETE FROM app_settings WHERE key IN ('defaultWatermark', 'defaultCaptionLanguages', 'cullBlurThreshold', 'cullBurstHammingThreshold')",
    );
    for (var i = 0; i < 2; i++) {
      final upgraded = open();
      checkV6(db);
      expect(await upgraded.loadMediaItems(), [photo, second]);
      expect(await upgraded.loadGroups(), [text, group]);
      expect(await upgraded.loadScheduledPosts(), [scheduled()]);
      expect(await upgraded.loadPublishSnapshot(run.id), snapshot);
      await checkPersistentData(upgraded);
      await upgraded.close();
    }
  });

  test(
    'v5 migration retries partial upgrades without overwriting existing scores',
    () async {
      final repo = open();
      await repo.saveMediaItems([photo.copyWith(sharpnessScore: 76.5)]);
      await repo.close();
      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      db.execute('''
      ALTER TABLE media_items DROP COLUMN is_culled;
      ALTER TABLE platform_drafts DROP COLUMN language_config_json;
      PRAGMA user_version = 4;
    ''');
      final upgraded = open();
      checkV6(db);
      expect((await upgraded.loadMediaItems()).single.sharpnessScore, 76.5);
    },
  );

  test(
    'v3 preserves existing schedule links and snapshots without a tier',
    () async {
      final repo = open();
      final linked = run.copyWith(scheduleId: 'old');
      await repo.createPublishRun(linked, snapshot: snapshot);
      await repo.close();
      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      downgradeColumns(db, 3);
      db.execute("""
      DROP TABLE scheduled_posts;
      UPDATE publish_snapshots SET targets_json =
        json_remove(targets_json, '\$.pinterest.standardAccess');
    """);
      final upgraded = open();
      checkV6(db);
      expect(await upgraded.loadPublishHistory(), [linked]);
      final legacy = (await upgraded.loadPublishSnapshot(
        run.id,
      ))!.targets[PlatformKind.pinterest]!;
      expect(legacy.boardId, 'board');
      expect(legacy.standardAccess, isNull);
      expect(await upgraded.loadScheduledPosts(), isEmpty);
      await upgraded.saveScheduledPost(scheduled());
      await upgraded.close();
      expect(await open().loadScheduledPosts(), [scheduled()]);
    },
  );

  test(
    'failed v4 migration rolls back column and version before retry',
    () async {
      await open().close();
      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      db.execute('''
      DROP TABLE scheduled_posts;
      ALTER TABLE publish_runs DROP COLUMN schedule_id;
      CREATE TABLE scheduled_posts(id TEXT PRIMARY KEY);
      PRAGMA user_version = 3;
    ''');
      expect(() => open(), throwsA(isA<SqliteException>()));
      expect(db.userVersion, 3);
      expect(
        db.select('PRAGMA table_info(publish_runs)').map((r) => r['name']),
        isNot(contains('schedule_id')),
      );
      db.execute('DROP TABLE scheduled_posts');
      await open().close();
      checkV6(db);
    },
  );

  test(
    'v4 rejects an indexable schedule table missing a required column',
    () async {
      await open().close();
      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      db.execute('''
      ALTER TABLE scheduled_posts DROP COLUMN snapshot_json;
      PRAGMA user_version = 3;
    ''');
      expect(() => open(), throwsA(isA<SqliteException>()));
      expect(db.userVersion, 3);
    },
  );

  test(
    'bad JSON, unknown enums and wrong types leave valid posts runnable',
    () async {
      final repo = open();
      final valid = scheduled();
      for (final id in ['bad-json', 'bad-status', 'bad-type', valid.id]) {
        await repo.saveScheduledPost(scheduled(id: id));
      }
      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      db.execute('''
      UPDATE scheduled_posts SET snapshot_json='{' WHERE id='bad-json';
      UPDATE scheduled_posts SET status='unknown' WHERE id='bad-status';
      UPDATE scheduled_posts SET snapshot_json='{"runId":42}' WHERE id='bad-type';
    ''');
      expect(await repo.loadScheduledPosts(), [valid]);
      expect(
        await repo.claimScheduledPost(
          valid.id,
          instanceId: 'live',
          claimedAtUtc: time,
          expectedScheduledAtUtc: time,
        ),
        isTrue,
      );
      expect(db.select('SELECT id FROM scheduled_posts'), hasLength(4));
    },
  );

  test(
    'queue and History freeze Telegram policy and default legacy JSON to false',
    () async {
      final repo = open();
      final capture = snapshot.copyWith(
        skipOversizedTelegramOriginals: true,
        media: const [
          PublishedMediaSnapshot(
            mediaId: 'shot',
            fileName: 'shot.jpg',
            sourcePath: '/home/user/botanical/shot.jpg',
          ),
        ],
        targets: {
          PlatformKind.telegram: PublishedTargetSnapshot(
            platform: PlatformKind.telegram,
            caption: 'Basic photography guide',
          ),
        },
      );
      await repo.saveScheduledPost(scheduled(capture: capture));
      await repo.createPublishRun(run, snapshot: capture);
      expect((await repo.loadScheduledPosts()).single.snapshot, capture);
      expect(await repo.loadPublishSnapshot(run.id), capture);
      expect(
        (await repo.loadPublishSearchIndex())[run.id],
        contains('basic photography guide'),
      );

      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      db.execute(r'''
      UPDATE scheduled_posts SET snapshot_json =
        json_remove(snapshot_json, '$.targets.skipOversizedTelegramOriginals');
      UPDATE publish_snapshots SET targets_json =
        json_remove(targets_json, '$.skipOversizedTelegramOriginals');
    ''');
      final legacy = capture.copyWith(skipOversizedTelegramOriginals: false);
      expect((await repo.loadScheduledPosts()).single.snapshot, legacy);
      expect(await repo.loadPublishSnapshot(run.id), legacy);
    },
  );

  test(
    'queue upsert, frozen routing, ordering and history survive reopen',
    () async {
      final repo = open();
      final first = scheduled(
        id: 'z',
      ).copyWith(scheduledAtUtc: DateTime.utc(2026, 12, 12, 9, 8, 7, 6));
      final later = scheduled();
      await repo.saveScheduledPost(later);
      await repo.saveScheduledPost(first);
      final linked = run.copyWith(scheduleId: later.id);
      await repo.createPublishRun(linked, snapshot: snapshot);
      await repo.close();
      final reopened = open();
      expect(await reopened.loadScheduledPosts(), [first, later]);
      expect(await reopened.loadPublishHistory(), [linked]);
      expect(await reopened.loadPublishSnapshot(run.id), snapshot);
      final updated = later.copyWith(
        title: 'Updated',
        status: ScheduledPostStatus.partiallyPublished,
        lastRunId: run.id,
        claimedBy: 'worker',
        claimedAtUtc: time,
        updatedAtUtc: time.add(const Duration(seconds: 1)),
        errorMessageSafe: 'timeout',
      );
      await reopened.saveScheduledPost(updated);
      await reopened.deleteScheduledPost(first.id);
      expect(await reopened.loadScheduledPosts(), [updated]);
      await reopened.deleteScheduledPost(updated.id);
      expect(await reopened.loadScheduledPosts(), isEmpty);
      expect(await reopened.loadPublishHistory(), [linked]);
      await reopened.savePublishRun(run);
      expect(await reopened.loadPublishHistory(), [run]);
    },
  );

  test(
    'one connection wins a claim, missed requires opt-in and terminal states stay closed',
    () async {
      final repo = open();
      final other = open();
      final post = scheduled();
      final at = time.add(const Duration(seconds: 3));
      Future<bool> claim(
        WorkspaceRepository store,
        String owner, {
        bool allow = false,
      }) => store.claimScheduledPost(
        post.id,
        instanceId: owner,
        claimedAtUtc: at.toLocal(),
        expectedScheduledAtUtc: post.scheduledAtUtc,
        allowMissed: allow,
      );
      expect(await claim(repo, 'one'), isFalse);
      await repo.saveScheduledPost(post);
      expect(await Future.wait([claim(repo, 'one'), claim(other, 'two')]), [
        true,
        false,
      ]);
      expect(await claim(repo, 'one', allow: true), isFalse);
      expect(await other.loadScheduledPosts(), [
        post.copyWith(
          status: ScheduledPostStatus.running,
          claimedBy: 'one',
          claimedAtUtc: at,
          updatedAtUtc: at,
        ),
      ]);
      await repo.saveScheduledPost(
        post.copyWith(status: ScheduledPostStatus.missed),
      );
      expect(await claim(other, 'two'), isFalse);
      expect(await claim(other, 'two', allow: true), isTrue);
      expect(await claim(repo, 'one', allow: true), isFalse);
      for (final status in [
        ScheduledPostStatus.published,
        ScheduledPostStatus.partiallyPublished,
        ScheduledPostStatus.failed,
        ScheduledPostStatus.cancelled,
      ]) {
        await repo.saveScheduledPost(post.copyWith(status: status));
        expect(await claim(other, 'two', allow: true), isFalse);
      }
    },
  );

  test(
    'automatic claims require the exact due deadline within grace',
    () async {
      final timer = open();
      final editor = open();
      final post = scheduled();
      await timer.saveScheduledPost(post);
      final postponed = time.add(const Duration(microseconds: 1));
      expect(
        await editor.updateScheduledPostIfUnchanged(
          post.copyWith(scheduledAtUtc: postponed, updatedAtUtc: postponed),
          expectedStatus: post.status,
          expectedUpdatedAtUtc: time,
        ),
        isTrue,
      );
      Future<bool> claim(DateTime now, DateTime? expected) =>
          timer.claimScheduledPost(
            post.id,
            instanceId: 'timer',
            claimedAtUtc: now.toLocal(),
            expectedScheduledAtUtc: expected?.toLocal(),
          );
      expect(await claim(time, postponed), isFalse);
      expect(await claim(postponed, time), isFalse);
      expect(await claim(postponed, null), isFalse);
      final cutoff = postponed.add(const Duration(seconds: 30));
      expect(
        await claim(cutoff.add(const Duration(microseconds: 1)), postponed),
        isFalse,
      );
      expect(await claim(cutoff, postponed), isTrue);
    },
  );

  test(
    'stale edits cannot replace a newer revision, claim or publication',
    () async {
      final editor = open();
      final worker = open();
      final post = scheduled();
      final at = time.add(const Duration(seconds: 1));
      await editor.saveScheduledPost(post);
      Future<bool> reschedule() => editor.updateScheduledPostIfUnchanged(
        post.copyWith(scheduledAtUtc: at, updatedAtUtc: at),
        expectedStatus: post.status,
        expectedUpdatedAtUtc: post.updatedAtUtc,
      );
      expect(await reschedule(), isTrue);
      expect(await reschedule(), isFalse);
      expect(
        await worker.claimScheduledPost(
          post.id,
          instanceId: 'worker',
          claimedAtUtc: at,
          expectedScheduledAtUtc: at,
        ),
        isTrue,
      );
      expect(await reschedule(), isFalse);
      final running = (await worker.loadScheduledPosts()).single;
      expect(running.status, ScheduledPostStatus.running);
      final published = running.copyWith(
        status: ScheduledPostStatus.published,
        claimedBy: null,
        claimedAtUtc: null,
      );
      Future<bool> finish(String owner) =>
          worker.updateScheduledPostIfUnchanged(
            published,
            expectedStatus: running.status,
            expectedUpdatedAtUtc: at,
            expectedClaimedBy: owner,
          );
      expect(await finish('stale'), isFalse);
      expect(await finish('worker'), isTrue);
      expect(await reschedule(), isFalse);
      expect(
        await editor.updateScheduledPostIfUnchanged(
          post.copyWith(status: ScheduledPostStatus.cancelled),
          expectedStatus: post.status,
          expectedUpdatedAtUtc: at,
        ),
        isFalse,
      );
      expect(await editor.loadScheduledPosts(), [published]);
    },
  );

  test(
    'crash recovery uses the latest linked run and keeps confirmed IDs',
    () async {
      final repo = open();
      final post = scheduled().copyWith(
        status: ScheduledPostStatus.running,
        claimedBy: 'old',
        claimedAtUtc: time,
      );
      await repo.saveScheduledPost(post);
      final linked = run.copyWith(scheduleId: post.id);
      await repo.createPublishRun(linked);
      await repo.createPublishRun(older.copyWith(scheduleId: post.id));
      final now = time.add(const Duration(minutes: 1));
      await repo.createPublishRun(
        run.copyWith(id: 'other', scheduleId: 'other', createdAt: now),
      );
      await repo.close();
      final reopened = open();
      expect(
        await reopened.findLatestPublishRunByScheduleId('missing'),
        isNull,
      );
      final latest = (await reopened.findLatestPublishRunByScheduleId(
        post.id,
      ))!;
      expect(latest, linked);
      final recovered = SchedulePlanner.reconcileOnStartup(
        await reopened.loadScheduledPosts(),
        now,
        'new',
        linkedRunsByScheduleId: {post.id: latest},
      ).single;
      expect(recovered.status, ScheduledPostStatus.partiallyPublished);
      expect(recovered.lastRunId, linked.id);
      expect(
        await reopened.updateScheduledPostIfUnchanged(
          recovered,
          expectedStatus: post.status,
          expectedUpdatedAtUtc: time,
          expectedClaimedBy: post.claimedBy,
        ),
        isTrue,
      );
      expect(await reopened.loadScheduledPosts(), [recovered]);
      expect(
        await reopened.claimScheduledPost(
          post.id,
          instanceId: 'new',
          claimedAtUtc: now,
          allowMissed: true,
        ),
        isFalse,
      );
      final saved = (await reopened.findLatestPublishRunByScheduleId(post.id))!;
      expect(saved.targets[target.platform]!.remotePostIds, ['42', '43']);
    },
  );

  test(
    'queue redacts each string before JSON encoding and retains media hashes',
    () async {
      final repo = open();
      const marker = 'dummyValue';
      const unsafe = 'Bearer $marker';
      final digest = 'a' * 64;
      final capture = PublishedPostSnapshot(
        runId: 'capture',
        groupTitle: unsafe,
        capturedAt: time,
        media: [
          PublishedMediaSnapshot(
            mediaId: 'frame',
            fileName: 'winter.jpg',
            sourcePath: '/images/winter.jpg?token=$marker',
            sha256: digest,
          ),
        ],
        targets: {
          PlatformKind.pinterest: PublishedTargetSnapshot(
            platform: PlatformKind.pinterest,
            caption: 'token=$marker',
            title: unsafe,
            hashtags: [unsafe],
            boardName: unsafe,
            destinationLabel: unsafe,
            boardId: 'board',
            standardAccess: true,
          ),
        },
      );
      await repo.saveScheduledPost(
        scheduled(
          capture: capture,
        ).copyWith(title: unsafe, errorMessageSafe: 'token=$marker'),
      );
      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      expect(
        db.select('SELECT * FROM scheduled_posts').single.values.join(),
        isNot(contains(marker)),
      );
      final saved = (await repo.loadScheduledPosts()).single;
      expect(saved.title, '[REDACTED]');
      expect(saved.errorMessageSafe, contains('[REDACTED]'));
      expect(saved.snapshot.media.single.sha256, digest);
      expect(saved.snapshot.targets.values.single.standardAccess, isTrue);
      expect(
        saved.snapshot.targets.values.single.caption,
        contains('[REDACTED]'),
      );
    },
  );

  void createV1(Database db) {
    db.execute(File(p.join('test', 'workspace_v1.sql')).readAsStringSync());
    expect(db.userVersion, 1);
  }

  Database createV2(String migration) {
    Directory(p.dirname(path)).createSync(recursive: true);
    final db = sqlite3.open(path);
    addTearDown(db.dispose);
    createV1(db);
    db.execute(migration);
    expect(db.userVersion, 2);
    return db;
  }

  test(
    'history v2 to v6 keeps legacy snapshots, metrics and targets',
    () async {
      final db = createV2(_historyV2);
      db.execute('''
      UPDATE publish_runs SET cover_preview_path='preview.jpg';
      UPDATE publish_targets SET destination_id='@snow', remote_post_ids_json='["42","43"]';
      INSERT INTO publish_snapshots VALUES ('run','Winter',NULL,105,'[]',
        '{"telegram":{"caption":"Snow","title":"","hashtags":[],"boardId":null,
          "boardName":null,"pinterestAllPhotos":false,"tgAttachOriginals":true,
          "igCropMode":"original"}}',107);
      INSERT INTO publish_metric_snapshots VALUES
        (1,'run','telegram','available',108,'{"views":17}',NULL,NULL);
    ''');
      final repo = open();
      checkV6(db);
      final history = (await repo.loadPublishHistory()).single;
      expect(history.coverPreviewPath, 'preview.jpg');
      expect(history.targets[bot.platform]!.instagramAuthMode, isNull);
      expect((await repo.loadPublishSnapshot(run.id))!.stripGps, isTrue);
      expect(history.targets[bot.platform]!.destinationId, '@snow');
      expect(history.targets[bot.platform]!.remotePostIds, ['42', '43']);
      expect(history.targets[bot.platform]!.accountId, isNull);
      final legacy = PublishedTargetSnapshot(
        platform: bot.platform,
        caption: 'Snow',
        tgAttachOriginals: true,
      );
      expect((await repo.loadPublishSnapshot(run.id))!.targets, {
        bot.platform: legacy,
      });
      expect(await repo.loadPublishSearchIndex(), {run.id: 'winter snow'});
      await repo.savePublishSnapshot(snapshot);
      await repo.saveAccount(unifiedAccount);
      await repo.saveCachedBoards(boards, accountId: pin.id);
      await repo.close();
      final reopened = open();
      expect(await reopened.loadAccounts(), [unifiedAccount]);
      expect((await reopened.loadCachedBoards(accountId: '')).single.id, 'b');
      expect(
        (await reopened.loadLatestMetricsByRun())[run.id]!.single.views,
        17,
      );
      expect((await reopened.loadPublishSnapshot(run.id))!.targets, {
        ...snapshot.targets,
        bot.platform: legacy,
      });
    },
  );

  test(
    'an early v3 database gains the nullable target mode on reopen',
    () async {
      final repo = open();
      await repo.savePublishRun(run);
      await repo.close();
      final db = sqlite3.open(path);
      addTearDown(db.dispose);
      downgradeColumns(db, 3);
      db.execute('''
        DROP TABLE scheduled_posts;
        ALTER TABLE publish_runs DROP COLUMN schedule_id;
        ALTER TABLE publish_targets DROP COLUMN instagram_auth_mode;
      ''');
      final upgraded = open();
      checkV6(db);
      final targets = (await upgraded.loadPublishHistory()).single.targets;
      expect(targets[PlatformKind.instagram]!.instagramAuthMode, isNull);
      await upgraded.savePublishRun(run);
      await upgraded.close();
      expect(await open().loadPublishHistory(), [run]);
    },
  );

  test('multi-account v2 to v6 preserves routing and adds history', () async {
    final db = createV2(_accountsV2);
    db.execute('''
      INSERT INTO platform_accounts VALUES
        ('ig','instagram','','','','',0,'',0,0),
        ('bot','telegram','Bot','@snow_bot','23','',0,'',1,3);
      INSERT INTO telegram_channels VALUES ('news','bot','@news','News','-10023',1,1);
      INSERT INTO account_presets VALUES ('preset_1','News','news','ig','pin_a',2);
      UPDATE platform_drafts SET account_id='pin_a';
      UPDATE publish_targets SET account_id='bot', destination_id='news',
        destination_label='News', destination_address='@news';
      UPDATE published_media_hashes SET account_id='bot', destination_id='news';
      INSERT INTO cached_boards VALUES ('pinterest','pin_a','b','Private','','secret',109);
    ''');
    final repo = open();
    checkV6(db);
    expect(await repo.loadAccounts(), [ig, bot]);
    expect(await repo.loadTelegramChannels(), [channel]);
    expect(await repo.loadAccountPresets(), [preset]);
    expect(
      (await repo.loadGroups()).single.drafts[pin.platform]!.accountId,
      pin.id,
    );
    final sent =
        (await repo.loadPublishHistory()).single.targets[bot.platform]!;
    expect(sent.accountId, bot.id);
    expect(sent.destinationId, channel.id);
    expect(sent.destinationAddress, channel.channelId);
    expect(sent.destinationLabel, channel.label);
    expect(sent.remotePostIds, isEmpty);
    expect((await repo.loadPublishedHashes()).single.accountId, bot.id);
    expect(
      (await repo.loadCachedBoards(accountId: pin.id)).single.name,
      'Private',
    );
    expect((await repo.loadCachedBoards(accountId: '')).single.name, 'Snow');
    await repo.saveAccount(unifiedAccount);
    await repo.savePublishSnapshot(snapshot);
    await repo.saveMetricSnapshots(run.id, [metrics]);
    await repo.close();
    final reopened = open();
    expect(await reopened.loadAccounts(), [unifiedAccount, bot]);
    expect(await reopened.loadPublishSnapshot(run.id), snapshot);
    expect(await reopened.loadMetricSnapshots(run.id), [metrics]);
  });

  test(
    'v1 to v6 migration preserves every stored column and supports scoped writes',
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
      checkV6(db);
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
    checkV6(db);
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
        SecretKeys.instagramSystemUserAccessTokenFor(ig.id),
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
      await repo.savePublishSnapshot(
        PublishedPostSnapshot(
          runId: run.id,
          capturedAt: time,
          targets: {
            bot.platform: PublishedTargetSnapshot(
              platform: bot.platform,
              destinationId: token,
              destinationLabel: 'pina_$marker',
              destinationAddress: 'IGAA$marker',
              boardId: hex,
            ),
          },
        ),
      );
      final saved = (await repo.loadPublishSnapshot(
        run.id,
      ))!.targets[bot.platform]!;
      expect(saved.destinationId, '[REDACTED]');
      expect(saved.destinationLabel, '[REDACTED]');
      expect(saved.destinationAddress, '[REDACTED]');
      expect(saved.boardId, '[REDACTED]');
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
          checkV6(db);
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
          stripGps: snapshot.stripGps,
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
    'history survives reopen, retry, and deletion of the source group',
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
            accountId: 'bot',
            destinationId: 'news',
            destinationLabel: 'News',
            destinationAddress: '@news',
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
        createV1(db);
        db.execute("""
        DELETE FROM publish_targets;
        DELETE FROM publish_runs;
        INSERT INTO publish_runs VALUES
          ('run', 'photos', 'Горы', 2, 0, 'partiallyPublished', 123, 456);
        INSERT INTO publish_targets VALUES
          ('run:pinterest', 'run', 'pinterest', 'partialFailed', 'p1, p2',
           NULL, 'notApplicable', 'timeout', 'Timed out', 2, NULL, 456);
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
        checkV6(migrated);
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
    createV1(db);
    db.execute('CREATE TABLE publish_snapshots (dummy TEXT)');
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

  test('only the R2 account field accepts a 32-digit hex identifier', () async {
    final repo = open(memory: true);
    const id = '0123456789abcdef0123456789abcdef';
    final configured = settings.copyWith(r2AccountId: id);
    await repo.saveSettings(configured);
    await repo.saveSettings(configured.copyWith(localeCode: 'en'));
    for (final unsafe in [
      configured.copyWith(aiModel: id),
      for (final value in [
        id.toUpperCase(),
        '$id$id',
        'Bearer example',
        'ghp_example',
        'EAAexample',
        'IGexample',
        'pina_example',
        'botToken',
        '123456789:$id',
      ])
        configured.copyWith(r2AccountId: value),
    ]) {
      await expectLater(repo.saveSettings(unsafe), throwsFormatException);
    }
    expect(await repo.loadSettings(), configured.copyWith(localeCode: 'en'));
  });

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

// Frozen branch migrations applied to workspace_v1.sql, independent of v3 DDL.
const _historyV2 = '''
ALTER TABLE publish_runs ADD COLUMN cover_preview_path TEXT;
ALTER TABLE publish_runs ADD COLUMN cover_art_asset_path TEXT;
ALTER TABLE publish_runs ADD COLUMN palette_seed TEXT;
ALTER TABLE publish_runs ADD COLUMN profile_id TEXT;
ALTER TABLE publish_runs ADD COLUMN schedule_id TEXT;
ALTER TABLE publish_targets ADD COLUMN destination_id TEXT;
ALTER TABLE publish_targets ADD COLUMN is_sandbox INTEGER;
ALTER TABLE publish_targets ADD COLUMN remote_post_ids_json TEXT NOT NULL DEFAULT '[]';
ALTER TABLE publish_targets ADD COLUMN profile_id TEXT;
CREATE TABLE publish_snapshots (
  run_id TEXT PRIMARY KEY NOT NULL REFERENCES publish_runs(id) ON DELETE CASCADE,
  group_title TEXT NOT NULL, palette_seed TEXT, captured_at INTEGER NOT NULL,
  media_json TEXT NOT NULL, targets_json TEXT NOT NULL, created_at INTEGER NOT NULL
);
CREATE TABLE publish_metric_snapshots (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  run_id TEXT NOT NULL REFERENCES publish_runs(id) ON DELETE CASCADE,
  platform TEXT NOT NULL, availability TEXT NOT NULL, captured_at INTEGER NOT NULL,
  metrics_json TEXT NOT NULL, note_safe TEXT, error_code TEXT
);
CREATE INDEX IF NOT EXISTS runs_by_created ON publish_runs(created_at DESC);
CREATE INDEX IF NOT EXISTS metrics_by_run_time
  ON publish_metric_snapshots(run_id, platform, captured_at DESC);
PRAGMA user_version = 2;
''';

const _accountsV2 = '''
CREATE TABLE platform_accounts (
  id TEXT PRIMARY KEY NOT NULL, platform TEXT NOT NULL, label TEXT NOT NULL,
  handle TEXT NOT NULL, external_id TEXT NOT NULL, app_id TEXT NOT NULL,
  standard_access INTEGER NOT NULL, session_expires_at TEXT NOT NULL,
  is_default INTEGER NOT NULL, sort_order INTEGER NOT NULL
);
CREATE INDEX accounts_by_platform ON platform_accounts(platform, sort_order);
CREATE TABLE telegram_channels (
  id TEXT PRIMARY KEY NOT NULL,
  account_id TEXT NOT NULL REFERENCES platform_accounts(id) ON DELETE CASCADE,
  channel_id TEXT NOT NULL, label TEXT NOT NULL, discussion_group_id TEXT NOT NULL,
  is_default INTEGER NOT NULL, sort_order INTEGER NOT NULL
);
CREATE INDEX telegram_channels_by_account ON telegram_channels(account_id, sort_order);
CREATE TABLE account_presets (
  id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL, telegram_channel_id TEXT,
  instagram_account_id TEXT, pinterest_account_id TEXT, sort_order INTEGER NOT NULL
);
ALTER TABLE platform_drafts ADD COLUMN account_id TEXT;
ALTER TABLE platform_drafts ADD COLUMN telegram_channel_id TEXT;
ALTER TABLE publish_targets ADD COLUMN account_id TEXT;
ALTER TABLE publish_targets ADD COLUMN destination_id TEXT;
ALTER TABLE publish_targets ADD COLUMN destination_label TEXT;
ALTER TABLE publish_targets ADD COLUMN destination_address TEXT;
ALTER TABLE publish_targets ADD COLUMN board_id TEXT;
ALTER TABLE publish_targets ADD COLUMN standard_access INTEGER;
ALTER TABLE published_media_hashes ADD COLUMN account_id TEXT;
ALTER TABLE published_media_hashes ADD COLUMN destination_id TEXT;
ALTER TABLE published_media_hashes ADD COLUMN destination_label TEXT;
DROP INDEX IF EXISTS published_identity;
CREATE UNIQUE INDEX published_identity ON published_media_hashes (
  coalesce(sha256,''), coalesce(phash,''), coalesce(platform,''),
  coalesce(account_id,''), coalesce(destination_id,''), label
);
ALTER TABLE cached_boards RENAME TO cached_boards_v1;
CREATE TABLE cached_boards (
  platform TEXT NOT NULL, account_id TEXT NOT NULL DEFAULT '',
  board_id TEXT NOT NULL, name TEXT NOT NULL,
  description TEXT NOT NULL, privacy TEXT NOT NULL, synced_at INTEGER NOT NULL,
  PRIMARY KEY (platform, account_id, board_id)
);
INSERT INTO cached_boards (platform, account_id, board_id, name, description, privacy, synced_at)
SELECT platform, '', board_id, name, description, privacy, synced_at FROM cached_boards_v1;
DROP TABLE cached_boards_v1;
PRAGMA user_version = 2;
''';
