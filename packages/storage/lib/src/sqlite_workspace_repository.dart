import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:finepost_domain/finepost_domain.dart';
import 'package:sqlite3/sqlite3.dart';

import 'private_files.dart';
import 'storage_paths.dart';

part 'schema.dart';
part 'settings.dart';

final class SqliteWorkspaceRepository implements WorkspaceRepository {
  static const schemaVersion = 4;

  factory SqliteWorkspaceRepository.open({String? databasePath}) {
    final path = databasePath ?? defaultDatabasePath();
    ensurePrivateParent(File(path));
    return SqliteWorkspaceRepository._(sqlite3.open(path), file: true);
  }

  factory SqliteWorkspaceRepository.inMemory() =>
      SqliteWorkspaceRepository._(sqlite3.openInMemory(), file: false);

  SqliteWorkspaceRepository._(this._db, {required bool file}) {
    try {
      _db.execute('PRAGMA foreign_keys = ON; PRAGMA busy_timeout = 5000;');
      if (file) _db.execute('PRAGMA journal_mode = WAL');
      _transaction(() {
        final version = _db.userVersion;
        if (version == 0) {
          _db.execute(_schema);
        } else if (version == 1 || version == 2) {
          _upgradeToV3(_db);
        } else if (version < 0 || version > schemaVersion) {
          throw StateError(
            'Unsupported FinePost database version $version (expected $schemaVersion).',
          );
        }
        _upgradeToV4(_db);
        if (version != schemaVersion) _db.userVersion = schemaVersion;
      });
    } catch (_) {
      _db.dispose();
      rethrow;
    }
  }

  final Database _db;
  bool _closed = false;

  @override
  Future<void> close() async {
    if (_closed) return;
    _db.dispose();
    _closed = true;
  }

  T _transaction<T>(T Function() action, {bool readOnly = false}) {
    _db.execute(readOnly ? 'BEGIN' : 'BEGIN IMMEDIATE');
    try {
      final result = action();
      _db.execute('COMMIT');
      return result;
    } catch (_) {
      if (!_db.autocommit) _db.execute('ROLLBACK');
      rethrow;
    }
  }

  void _batch(String sql, Iterable<List<Object?>> rows) {
    final statement = _db.prepare(sql);
    try {
      for (final row in rows) {
        statement.execute(row);
      }
    } finally {
      statement.dispose();
    }
  }

  @override
  Future<List<MediaItem>> loadMediaItems() async =>
      _db.select('SELECT * FROM media_items ORDER BY rowid').map((r) {
        final exif =
            jsonDecode(r['exif_summary_json'] as String)
                as Map<String, dynamic>;
        return MediaItem(
          id: r['id'] as String,
          sourcePath: r['source_path'] as String,
          fileName: r['file_name'] as String,
          fileSizeBytes: r['file_size_bytes'] as int,
          sha256: r['sha256'] as String?,
          pHash: r['phash'] as String?,
          width: r['width'] as int,
          height: r['height'] as int,
          capturedAt: _date(r['captured_at']),
          exif: ExifSummary(
            cameraModel: r['camera_model'] as String?,
            lensModel: r['lens_model'] as String?,
            focalLengthMm: exif['focalLengthMm'] as double?,
            aperture: exif['aperture'] as double?,
            iso: exif['iso'] as int?,
            hasGps: exif['hasGps'] as bool,
          ),
          thumbnailPath: r['thumbnail_path'] as String?,
          embedding: _unpack(r['embedding_blob'] as Uint8List?),
          embeddingModel: r['embedding_model'] as String?,
          dominantColorHex: r['dominant_color_hex'] as String?,
          isDuplicate: r['is_duplicate'] == 1,
          duplicateNote: r['duplicate_note'] as String?,
          artAssetPath: r['art_asset_path'] as String?,
        );
      }).toList();

  @override
  Future<void> saveMediaItems(List<MediaItem> items) async =>
      _transaction(() => _saveMedia(items));

  void _saveMedia(List<MediaItem> items) {
    final now = DateTime.now().microsecondsSinceEpoch;
    _batch(
      '''
      INSERT INTO media_items (
        id, source_path, file_name, file_size_bytes, sha256, phash, width, height,
        captured_at, camera_model, lens_model, exif_summary_json, thumbnail_path,
        embedding_blob, embedding_model, dominant_color_hex, is_duplicate,
        duplicate_note, art_asset_path, imported_at
      ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
      ON CONFLICT(id) DO UPDATE SET
        source_path=excluded.source_path, file_name=excluded.file_name,
        file_size_bytes=excluded.file_size_bytes, sha256=excluded.sha256, phash=excluded.phash,
        width=excluded.width, height=excluded.height, captured_at=excluded.captured_at,
        camera_model=excluded.camera_model, lens_model=excluded.lens_model,
        exif_summary_json=excluded.exif_summary_json, thumbnail_path=excluded.thumbnail_path,
        embedding_blob=excluded.embedding_blob, embedding_model=excluded.embedding_model,
        dominant_color_hex=excluded.dominant_color_hex, is_duplicate=excluded.is_duplicate,
        duplicate_note=excluded.duplicate_note, art_asset_path=excluded.art_asset_path
    ''',
      items.map(
        (m) => [
          m.id,
          m.sourcePath,
          m.fileName,
          m.fileSizeBytes,
          m.sha256,
          m.pHash,
          m.width,
          m.height,
          m.capturedAt?.microsecondsSinceEpoch,
          m.exif.cameraModel,
          m.exif.lensModel,
          jsonEncode({
            'focalLengthMm': m.exif.focalLengthMm,
            'aperture': m.exif.aperture,
            'iso': m.exif.iso,
            'hasGps': m.exif.hasGps,
          }),
          m.thumbnailPath,
          _pack(m.embedding),
          m.embeddingModel,
          m.dominantColorHex,
          m.isDuplicate,
          m.duplicateNote,
          m.artAssetPath,
          now,
        ],
      ),
    );
  }

  @override
  Future<void> deleteMediaItem(String mediaId) async => _transaction(() {
    _db.execute('DELETE FROM post_group_items WHERE media_id=?', [mediaId]);
    _db.execute(
      'UPDATE post_groups SET cover_media_id=NULL WHERE cover_media_id=?',
      [mediaId],
    );
    _db.execute('DELETE FROM media_items WHERE id=?', [mediaId]);
  });

  @override
  Future<void> replaceWorkspace({
    required List<MediaItem> mediaItems,
    required List<PostGroup> groups,
  }) async => _transaction(() {
    _db.execute('DELETE FROM post_groups; DELETE FROM media_items;');
    _saveMedia(mediaItems);
    for (final group in groups) {
      _saveGroup(group);
    }
  });

  @override
  Future<List<PostGroup>> loadGroups() async => _transaction(() {
    final items = <String, List<String>>{};
    final drafts = <String, Map<PlatformKind, PlatformDraft>>{};
    for (final r in _db.select(
      'SELECT * FROM post_group_items ORDER BY group_id, position',
    )) {
      (items[r['group_id'] as String] ??= []).add(r['media_id'] as String);
    }
    for (final r in _db.select('SELECT * FROM platform_drafts')) {
      final platform = PlatformKind.values.byName(r['platform'] as String);
      (drafts[r['group_id'] as String] ??= {})[platform] = PlatformDraft(
        platform: platform,
        accountId: r['account_id'] as String?,
        telegramChannelId: r['telegram_channel_id'] as String?,
        enabled: r['enabled'] == 1,
        caption: r['caption'] as String,
        title: r['title'] as String,
        hashtags: (jsonDecode(r['hashtags_json'] as String) as List<dynamic>)
            .cast<String>(),
        boardId: r['board_id'] as String?,
        pinterestAllPhotos: r['pinterest_all_photos'] == 1,
      );
    }
    return _db
        .select('SELECT * FROM post_groups ORDER BY sort_order, rowid')
        .map((r) {
          final id = r['id'] as String;
          return PostGroup(
            id: id,
            mediaIds: items[id] ?? const [],
            drafts: drafts[id] ?? const {},
            title: r['title'] as String,
            isManualLocked: r['is_manual_locked'] == 1,
            coverMediaId: r['cover_media_id'] as String?,
            sortOrder: r['sort_order'] as int,
            capturedAt: _date(r['captured_at']),
            contextHint: r['context_hint'] as String,
            stylePreset: CaptionStylePreset.values.byName(
              r['style_preset'] as String,
            ),
            tgAttachOriginals: r['tg_attach_originals'] == 1,
            igCropMode: _cropNames.keys.firstWhere(
              (mode) => _cropNames[mode] == r['ig_aspect_mode'],
            ),
            stripGps: r['strip_gps'] == 1,
            includeExifInAi: r['include_exif_in_ai'] == 1,
            paletteSeed: r['palette_seed'] as String?,
          );
        })
        .toList();
  }, readOnly: true);

  @override
  Future<void> saveGroup(PostGroup group) async =>
      _transaction(() => _saveGroup(group));

  void _saveGroup(PostGroup group) {
    final now = DateTime.now().microsecondsSinceEpoch;
    // REPLACE cascades to the old membership and drafts, keeping the creation time.
    _db.execute(
      '''
      INSERT OR REPLACE INTO post_groups (
        id, title, is_manual_locked, cover_media_id, sort_order, captured_at,
        context_hint, style_preset, tg_attach_originals, ig_aspect_mode, strip_gps,
        include_exif_in_ai, palette_seed, created_at, updated_at
      ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,coalesce(
        (SELECT created_at FROM post_groups WHERE id=?),?),?)
    ''',
      [
        group.id,
        group.title,
        group.isManualLocked,
        group.coverMediaId,
        group.sortOrder,
        group.capturedAt?.microsecondsSinceEpoch,
        group.contextHint,
        group.stylePreset.name,
        group.tgAttachOriginals,
        _cropNames[group.igCropMode],
        group.stripGps,
        group.includeExifInAi,
        group.paletteSeed,
        group.id,
        now,
        now,
      ],
    );
    _batch(
      'INSERT INTO post_group_items (group_id, media_id, position) VALUES (?,?,?)',
      group.mediaIds.indexed.map((entry) => [group.id, entry.$2, entry.$1]),
    );
    _batch(
      '''
      INSERT INTO platform_drafts (
        group_id, platform, enabled, caption, title, hashtags_json, board_id,
        pinterest_all_photos, updated_at, account_id, telegram_channel_id
      ) VALUES (?,?,?,?,?,?,?,?,?,?,?)
    ''',
      group.drafts.values.map(
        (d) => [
          group.id,
          d.platform.name,
          d.enabled,
          d.caption,
          d.title,
          jsonEncode(d.hashtags),
          d.boardId,
          d.pinterestAllPhotos,
          now,
          _checkedMetadata(d.accountId),
          _checkedMetadata(d.telegramChannelId),
        ],
      ),
    );
  }

  @override
  Future<void> deleteGroup(String groupId) async =>
      _db.execute('DELETE FROM post_groups WHERE id=?', [groupId]);

  @override
  Future<AppSettings> loadSettings() async => _decodeSettings({
    for (final row in _db.select('SELECT * FROM app_settings'))
      row['key'] as String: jsonDecode(row['value_json'] as String),
  });

  @override
  Future<void> saveSettings(AppSettings settings) async {
    final values = _encodeSettings(settings);
    _transaction(() {
      _db.execute('DELETE FROM app_settings');
      _batch(
        'INSERT INTO app_settings (key, value_json) VALUES (?,?)',
        values.entries.map((entry) => [entry.key, jsonEncode(entry.value)]),
      );
    });
  }

  @override
  Future<List<PlatformAccount>> loadAccounts() async => _db
      .select(
        'SELECT * FROM platform_accounts ORDER BY platform, sort_order, rowid',
      )
      .map(
        (r) => PlatformAccount(
          id: r['id'] as String,
          platform: PlatformKind.values.byName(r['platform'] as String),
          label: r['label'] as String,
          handle: r['handle'] as String,
          externalId: r['external_id'] as String,
          appId: r['app_id'] as String,
          instagramAuthMode: InstagramAuthMode.values.byName(
            r['instagram_auth_mode'] as String,
          ),
          standardAccess: r['standard_access'] == 1,
          sessionExpiresAt: r['session_expires_at'] as String,
          isDefault: r['is_default'] == 1,
          sortOrder: r['sort_order'] as int,
        ),
      )
      .toList();

  @override
  Future<void> saveAccount(PlatformAccount account) async => _transaction(() {
    if (account.platform == PlatformKind.instagram) {
      _validateInstagramId(account.instagramAuthMode, account.externalId);
    }
    if (account.isDefault) {
      _db.execute(
        'UPDATE platform_accounts SET is_default=0 WHERE platform=? AND id<>? AND is_default=1',
        [account.platform.name, account.id],
      );
    }
    // REPLACE would cascade-delete the bot's channels.
    _db.execute(
      '''
      INSERT INTO platform_accounts (
        id, platform, label, handle, external_id, app_id, standard_access,
        session_expires_at, is_default, sort_order, instagram_auth_mode
      ) VALUES (?,?,?,?,?,?,?,?,?,?,?)
      ON CONFLICT(id) DO UPDATE SET
        platform=excluded.platform, label=excluded.label, handle=excluded.handle,
        external_id=excluded.external_id, app_id=excluded.app_id,
        instagram_auth_mode=excluded.instagram_auth_mode,
        standard_access=excluded.standard_access, session_expires_at=excluded.session_expires_at,
        is_default=excluded.is_default, sort_order=excluded.sort_order
    ''',
      [
        _checkedMetadata(account.id),
        account.platform.name,
        _checkedMetadata(account.label),
        _checkedMetadata(account.handle),
        _checkedMetadata(account.externalId),
        _checkedMetadata(account.appId),
        account.standardAccess,
        _checkedMetadata(account.sessionExpiresAt),
        account.isDefault,
        account.sortOrder,
        account.instagramAuthMode.name,
      ],
    );
  });

  @override
  Future<void> deleteAccount(String accountId) async => _transaction(() {
    _db.execute('DELETE FROM platform_accounts WHERE id=?', [accountId]);
    _db.execute('''
      UPDATE account_presets SET instagram_account_id=NULL
        WHERE instagram_account_id NOT IN (SELECT id FROM platform_accounts);
      UPDATE account_presets SET pinterest_account_id=NULL
        WHERE pinterest_account_id NOT IN (SELECT id FROM platform_accounts);
      UPDATE account_presets SET telegram_channel_id=NULL
        WHERE telegram_channel_id NOT IN (SELECT id FROM telegram_channels);
      UPDATE platform_drafts SET account_id=NULL
        WHERE account_id NOT IN (SELECT id FROM platform_accounts);
      UPDATE platform_drafts SET telegram_channel_id=NULL
        WHERE telegram_channel_id NOT IN (SELECT id FROM telegram_channels);
    ''');
    _db.execute('DELETE FROM cached_boards WHERE account_id=?', [accountId]);
  });

  @override
  Future<List<TelegramChannel>> loadTelegramChannels() async => _db
      .select('SELECT * FROM telegram_channels ORDER BY sort_order, rowid')
      .map(
        (r) => TelegramChannel(
          id: r['id'] as String,
          accountId: r['account_id'] as String,
          channelId: r['channel_id'] as String,
          label: r['label'] as String,
          discussionGroupId: r['discussion_group_id'] as String,
          isDefault: r['is_default'] == 1,
          sortOrder: r['sort_order'] as int,
        ),
      )
      .toList();

  @override
  Future<void> saveTelegramChannel(
    TelegramChannel channel,
  ) async => _transaction(() {
    _db.execute(
      '''
      INSERT INTO telegram_channels (
        id, account_id, channel_id, label, discussion_group_id, is_default, sort_order
      ) VALUES (?,?,?,?,?,?,?)
      ON CONFLICT(id) DO UPDATE SET
        account_id=excluded.account_id, channel_id=excluded.channel_id,
        label=excluded.label, discussion_group_id=excluded.discussion_group_id,
        is_default=excluded.is_default, sort_order=excluded.sort_order
    ''',
      [
        _checkedMetadata(channel.id),
        _checkedMetadata(channel.accountId),
        _checkedMetadata(channel.channelId),
        _checkedMetadata(channel.label),
        _checkedMetadata(channel.discussionGroupId),
        channel.isDefault,
        channel.sortOrder,
      ],
    );
    if (channel.isDefault) {
      _db.execute(
        'UPDATE telegram_channels SET is_default=0 WHERE id<>? AND is_default=1',
        [channel.id],
      );
    }
  });

  @override
  Future<void> deleteTelegramChannel(
    String channelId,
  ) async => _transaction(() {
    _db.execute('DELETE FROM telegram_channels WHERE id=?', [channelId]);
    _db.execute(
      'UPDATE account_presets SET telegram_channel_id=NULL WHERE telegram_channel_id=?',
      [channelId],
    );
    _db.execute(
      'UPDATE platform_drafts SET telegram_channel_id=NULL WHERE telegram_channel_id=?',
      [channelId],
    );
  });

  @override
  Future<List<AccountPreset>> loadAccountPresets() async => _db
      .select('SELECT * FROM account_presets ORDER BY sort_order, rowid')
      .map(
        (r) => AccountPreset(
          id: r['id'] as String,
          name: r['name'] as String,
          telegramChannelId: r['telegram_channel_id'] as String?,
          instagramAccountId: r['instagram_account_id'] as String?,
          pinterestAccountId: r['pinterest_account_id'] as String?,
          sortOrder: r['sort_order'] as int,
        ),
      )
      .toList();

  @override
  Future<void> saveAccountPreset(AccountPreset preset) async {
    _db.execute(
      '''
      INSERT INTO account_presets (
        id, name, telegram_channel_id, instagram_account_id, pinterest_account_id, sort_order
      ) VALUES (?,?,?,?,?,?)
      ON CONFLICT(id) DO UPDATE SET
        name=excluded.name, telegram_channel_id=excluded.telegram_channel_id,
        instagram_account_id=excluded.instagram_account_id,
        pinterest_account_id=excluded.pinterest_account_id, sort_order=excluded.sort_order
    ''',
      [
        _checkedMetadata(preset.id),
        _checkedMetadata(preset.name),
        _checkedMetadata(preset.telegramChannelId),
        _checkedMetadata(preset.instagramAccountId),
        _checkedMetadata(preset.pinterestAccountId),
        preset.sortOrder,
      ],
    );
  }

  @override
  Future<void> deleteAccountPreset(String presetId) async => _transaction(() {
    _db.execute('DELETE FROM account_presets WHERE id=?', [presetId]);
    _db.execute(
      "DELETE FROM app_settings WHERE key='activePresetId' AND value_json=?",
      [jsonEncode(presetId)],
    );
  });

  @override
  Future<List<ScheduledPost>> loadScheduledPosts() async => _db
      .select('SELECT * FROM scheduled_posts ORDER BY scheduled_at_utc, id')
      .map((row) {
        final data =
            jsonDecode(row['snapshot_json'] as String) as Map<String, dynamic>;
        return ScheduledPost(
          id: row['id'] as String,
          groupId: row['group_id'] as String,
          title: row['title'] as String,
          scheduledAtUtc: DateTime.parse(row['scheduled_at_utc'] as String),
          timezoneName: row['timezone_name'] as String,
          status: ScheduledPostStatus.values.byName(row['status'] as String),
          snapshot: _decodeSnapshot(
            runId: data['runId'] as String,
            groupTitle: data['groupTitle'] as String,
            paletteSeed: data['paletteSeed'] as String?,
            capturedAt: _date(data['capturedAt'])!,
            media: data['media'] as List<dynamic>,
            targets: data['targets'] as Map<String, dynamic>,
          ),
          lastRunId: row['last_run_id'] as String?,
          claimedBy: row['claimed_by'] as String?,
          claimedAtUtc: row['claimed_at_utc'] == null
              ? null
              : DateTime.parse(row['claimed_at_utc'] as String),
          errorMessageSafe: row['error_message_safe'] as String?,
          createdAtUtc: DateTime.parse(row['created_at_utc'] as String),
          updatedAtUtc: DateTime.parse(row['updated_at_utc'] as String),
        );
      })
      .toList();

  @override
  Future<void> saveScheduledPost(ScheduledPost post) async {
    final snapshot = post.snapshot;
    _db.execute(
      '''
      INSERT INTO scheduled_posts (
        id, group_id, title, scheduled_at_utc, timezone_name, status, snapshot_json,
        last_run_id, claimed_by, claimed_at_utc, error_message_safe, created_at_utc, updated_at_utc
      ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)
      ON CONFLICT(id) DO UPDATE SET
        group_id=excluded.group_id, title=excluded.title,
        scheduled_at_utc=excluded.scheduled_at_utc, timezone_name=excluded.timezone_name,
        status=excluded.status, snapshot_json=excluded.snapshot_json,
        last_run_id=excluded.last_run_id, claimed_by=excluded.claimed_by,
        claimed_at_utc=excluded.claimed_at_utc, error_message_safe=excluded.error_message_safe,
        updated_at_utc=excluded.updated_at_utc
    ''',
      [
        post.id,
        post.groupId,
        _redact(post.title),
        _utcText(post.scheduledAtUtc),
        post.timezoneName,
        post.status.name,
        jsonEncode({
          'runId': SecretSanitizer.redact(snapshot.runId),
          'groupTitle': _redact(snapshot.groupTitle),
          'paletteSeed': _redact(snapshot.paletteSeed),
          'capturedAt': snapshot.capturedAt.microsecondsSinceEpoch,
          'media': _encodeMedia(snapshot, scheduled: true),
          'targets': _encodeTargets(snapshot, scheduled: true),
        }),
        post.lastRunId,
        post.claimedBy,
        post.claimedAtUtc?.toIso8601String(),
        _redact(post.errorMessageSafe),
        post.createdAtUtc.toIso8601String(),
        post.updatedAtUtc.toIso8601String(),
      ],
    );
  }

  @override
  Future<bool> claimScheduledPost(
    String scheduleId, {
    required String instanceId,
    required DateTime claimedAtUtc,
    bool allowMissed = false,
  }) async {
    final at = claimedAtUtc.toUtc().toIso8601String();
    _db.execute(
      '''
      UPDATE scheduled_posts
      SET status='running', claimed_by=?, claimed_at_utc=?, updated_at_utc=?
      WHERE id=? AND status IN ('scheduled', ?)
    ''',
      [instanceId, at, at, scheduleId, allowMissed ? 'missed' : null],
    );
    return _db.updatedRows > 0;
  }

  @override
  Future<void> deleteScheduledPost(String scheduleId) async {
    _db.execute('DELETE FROM scheduled_posts WHERE id=?', [scheduleId]);
  }

  @override
  Future<List<PublishRun>> loadPublishHistory() async => _transaction(() {
    final targets = <String, Map<PlatformKind, PublishTargetState>>{};
    for (final r in _db.select('SELECT * FROM publish_targets')) {
      final platform = PlatformKind.values.byName(r['platform'] as String);
      (targets[r['run_id'] as String] ??= {})[platform] = PublishTargetState(
        platform: platform,
        accountId: r['account_id'] as String?,
        destinationId: r['destination_id'] as String?,
        destinationLabel: r['destination_label'] as String?,
        destinationAddress: r['destination_address'] as String?,
        instagramAuthMode: _decodeAuthMode(r['instagram_auth_mode']),
        boardId: r['board_id'] as String?,
        standardAccess: r['standard_access'] == null
            ? null
            : r['standard_access'] == 1,
        status: PublishTargetStatus.values.byName(r['status'] as String),
        remotePostId: r['remote_post_id'] as String?,
        isSandbox: r['is_sandbox'] == null ? null : r['is_sandbox'] == 1,
        remotePostIds:
            (jsonDecode(r['remote_post_ids_json'] as String) as List<dynamic>)
                .cast<String>(),
        remoteUrl: r['remote_url'] as String?,
        commentStatus: CommentDeliveryStatus.values.byName(
          r['comment_status'] as String,
        ),
        errorCode: r['error_code'] as String?,
        errorMessageSafe: r['error_message_safe'] as String?,
        attemptCount: r['attempt_count'] as int,
        detail: r['detail'] as String?,
        updatedAt: _date(r['updated_at'])!,
      );
    }
    return _db
        .select(
          'SELECT * FROM publish_runs ORDER BY created_at DESC, rowid DESC',
        )
        .map((r) {
          final id = r['id'] as String;
          return PublishRun(
            id: id,
            scheduleId: r['schedule_id'] as String?,
            groupId: r['group_id'] as String,
            groupTitle: r['group_title'] as String,
            photoCount: r['photo_count'] as int,
            coverPreviewPath: r['cover_preview_path'] as String?,
            coverArtAssetPath: r['cover_art_asset_path'] as String?,
            paletteSeed: r['palette_seed'] as String?,
            tgAttachOriginals: r['tg_attach_originals'] == 1,
            targets: targets[id] ?? const {},
            createdAt: _date(r['created_at'])!,
            completedAt: _date(r['completed_at']),
          );
        })
        .toList();
  }, readOnly: true);

  @override
  Future<void> createPublishRun(
    PublishRun run, {
    PublishedPostSnapshot? snapshot,
  }) async => _transaction(() {
    if (snapshot != null && snapshot.runId != run.id) {
      throw ArgumentError('Snapshot belongs to another run');
    }
    _writePublishRun(run, insertOnly: true);
    if (snapshot != null) _insertSnapshot(snapshot);
  });

  @override
  Future<void> savePublishRun(PublishRun run) async =>
      _transaction(() => _writePublishRun(run, insertOnly: false));

  void _writePublishRun(PublishRun run, {required bool insertOnly}) {
    const insertRun = '''
      INSERT INTO publish_runs (
        id, group_id, group_title, photo_count, tg_attach_originals, status,
        created_at, completed_at, cover_preview_path, cover_art_asset_path, palette_seed, schedule_id
      ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)
    ''';
    const updateRun = '''
      ON CONFLICT(id) DO UPDATE SET
        group_id=excluded.group_id, group_title=excluded.group_title,
        photo_count=excluded.photo_count, tg_attach_originals=excluded.tg_attach_originals,
        status=excluded.status, created_at=excluded.created_at, completed_at=excluded.completed_at,
        cover_preview_path=excluded.cover_preview_path,
        cover_art_asset_path=excluded.cover_art_asset_path, palette_seed=excluded.palette_seed,
        schedule_id=excluded.schedule_id
    ''';
    _db.execute(insertOnly ? insertRun : insertRun + updateRun, [
      run.id,
      run.groupId,
      run.groupTitle,
      run.photoCount,
      run.tgAttachOriginals,
      run.overallStatus.name,
      run.createdAt.microsecondsSinceEpoch,
      run.completedAt?.microsecondsSinceEpoch,
      run.coverPreviewPath,
      run.coverArtAssetPath,
      run.paletteSeed,
      run.scheduleId,
    ]);
    const insertTarget = '''
      INSERT INTO publish_targets (
        id, run_id, platform, status, remote_post_id, remote_url, comment_status,
        error_code, error_message_safe, attempt_count, detail, updated_at,
        destination_id, remote_post_ids_json, is_sandbox, account_id,
        destination_label, destination_address, board_id, standard_access, instagram_auth_mode
      ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
    ''';
    const updateTarget = '''
      ON CONFLICT(id) DO UPDATE SET
        status=excluded.status, remote_post_id=excluded.remote_post_id,
        remote_url=excluded.remote_url, comment_status=excluded.comment_status,
        error_code=excluded.error_code, error_message_safe=excluded.error_message_safe,
        attempt_count=excluded.attempt_count, detail=excluded.detail, updated_at=excluded.updated_at,
        destination_id=excluded.destination_id, remote_post_ids_json=excluded.remote_post_ids_json,
        is_sandbox=excluded.is_sandbox, account_id=excluded.account_id,
        destination_label=excluded.destination_label, destination_address=excluded.destination_address,
        board_id=excluded.board_id, standard_access=excluded.standard_access,
        instagram_auth_mode=excluded.instagram_auth_mode
    ''';
    _batch(
      insertOnly ? insertTarget : insertTarget + updateTarget,
      run.targets.values.map(
        (t) => [
          '${run.id}:${t.platform.name}',
          run.id,
          t.platform.name,
          t.status.name,
          _redact(t.remotePostId),
          _redact(t.remoteUrl),
          t.commentStatus.name,
          _redact(t.errorCode),
          _redact(t.errorMessageSafe),
          t.attemptCount,
          _redact(t.detail),
          t.updatedAt.microsecondsSinceEpoch,
          _redact(t.destinationId),
          jsonEncode(t.remotePostIds.map(_redact).toList()),
          t.isSandbox,
          _checkedMetadata(t.accountId),
          _redact(t.destinationLabel),
          _redact(t.destinationAddress),
          _redact(t.boardId),
          t.standardAccess,
          t.instagramAuthMode?.name,
        ],
      ),
    );
  }

  @override
  Future<Map<String, String>> loadPublishSearchIndex() async {
    final index = <String, String>{};
    for (final row in _db.select(
      'SELECT run_id, group_title, targets_json FROM publish_snapshots',
    )) {
      final targets =
          jsonDecode(row['targets_json'] as String) as Map<String, dynamic>;
      targets.remove('stripGps');
      index[row['run_id'] as String] = <String?>[
        row['group_title'] as String,
        for (final t in targets.values.cast<Map<String, dynamic>>()) ...[
          t['title'] as String,
          t['caption'] as String,
          ...(t['hashtags'] as List<dynamic>).cast<String>(),
          t['boardName'] as String?,
          t['boardId'] as String?,
        ],
      ].whereType<String>().where((s) => s.isNotEmpty).join(' ').toLowerCase();
    }
    return index;
  }

  @override
  Future<PublishedPostSnapshot?> loadPublishSnapshot(String runId) async {
    final rows = _db.select('SELECT * FROM publish_snapshots WHERE run_id=?', [
      runId,
    ]);
    if (rows.isEmpty) return null;
    final row = rows.single;
    return _decodeSnapshot(
      runId: runId,
      groupTitle: row['group_title'] as String,
      paletteSeed: row['palette_seed'] as String?,
      capturedAt: _date(row['captured_at'])!,
      media: jsonDecode(row['media_json'] as String) as List<dynamic>,
      targets:
          jsonDecode(row['targets_json'] as String) as Map<String, dynamic>,
    );
  }

  PublishedPostSnapshot _decodeSnapshot({
    required String runId,
    required String groupTitle,
    required String? paletteSeed,
    required DateTime capturedAt,
    required List<dynamic> media,
    required Map<String, dynamic> targets,
  }) {
    final stripGps = targets.remove('stripGps') as bool? ?? true;
    return PublishedPostSnapshot(
      runId: runId,
      groupTitle: groupTitle,
      paletteSeed: paletteSeed,
      capturedAt: capturedAt,
      stripGps: stripGps,
      media: [
        for (final m in media.cast<Map<String, dynamic>>())
          PublishedMediaSnapshot(
            mediaId: m['mediaId'] as String,
            fileName: m['fileName'] as String,
            sourcePath: m['sourcePath'] as String,
            previewPath: m['previewPath'] as String?,
            artAssetPath: m['artAssetPath'] as String?,
            width: m['width'] as int,
            height: m['height'] as int,
            sha256: m['sha256'] as String?,
            position: m['position'] as int,
          ),
      ],
      targets: targets.cast<String, Map<String, dynamic>>().map((key, t) {
        final platform = PlatformKind.values.byName(key);
        return MapEntry(
          platform,
          PublishedTargetSnapshot(
            platform: platform,
            accountId: t['accountId'] as String?,
            destinationId: t['destinationId'] as String?,
            destinationLabel: t['destinationLabel'] as String?,
            destinationAddress: t['destinationAddress'] as String?,
            instagramAuthMode: _decodeAuthMode(t['instagramAuthMode']),
            caption: t['caption'] as String,
            title: t['title'] as String,
            hashtags: (t['hashtags'] as List<dynamic>).cast<String>(),
            boardId: t['boardId'] as String?,
            standardAccess: t['standardAccess'] as bool?,
            boardName: t['boardName'] as String?,
            pinterestAllPhotos: t['pinterestAllPhotos'] as bool,
            tgAttachOriginals: t['tgAttachOriginals'] as bool,
            igCropMode: InstagramCropMode.values.byName(
              t['igCropMode'] as String,
            ),
          ),
        );
      }),
    );
  }

  @override
  Future<void> savePublishSnapshot(
    PublishedPostSnapshot snapshot,
  ) async => _transaction(() {
    final rows = _db.select(
      'SELECT targets_json FROM publish_snapshots WHERE run_id=?',
      [snapshot.runId],
    );
    if (rows.isEmpty) return _insertSnapshot(snapshot);

    // Keep the first capture for each platform, including unknown JSON fields.
    final targets =
        jsonDecode(rows.single['targets_json'] as String)
            as Map<String, dynamic>;
    final count = targets.length;
    for (final entry in snapshot.targets.entries) {
      targets.putIfAbsent(entry.key.name, () => _encodeTarget(entry.value));
    }
    if (targets.length == count) return;
    _db.execute('UPDATE publish_snapshots SET targets_json=? WHERE run_id=?', [
      jsonEncode(targets),
      snapshot.runId,
    ]);
  });

  void _insertSnapshot(PublishedPostSnapshot snapshot) {
    _db.execute(
      '''
      INSERT INTO publish_snapshots (
        run_id, group_title, palette_seed, captured_at, media_json, targets_json, created_at
      ) VALUES (?,?,?,?,?,?,?)
      ''',
      [
        snapshot.runId,
        snapshot.groupTitle,
        snapshot.paletteSeed,
        snapshot.capturedAt.microsecondsSinceEpoch,
        jsonEncode(_encodeMedia(snapshot)),
        jsonEncode(_encodeTargets(snapshot)),
        DateTime.now().microsecondsSinceEpoch,
      ],
    );
  }

  List<Map<String, Object?>> _encodeMedia(
    PublishedPostSnapshot snapshot, {
    bool scheduled = false,
  }) {
    String? text(String? value) => scheduled ? _redact(value) : value;
    return [
      for (final m in snapshot.media)
        {
          'mediaId': scheduled ? SecretSanitizer.redact(m.mediaId) : m.mediaId,
          'fileName': text(m.fileName),
          'sourcePath': text(m.sourcePath),
          'previewPath': text(m.previewPath),
          'artAssetPath': text(m.artAssetPath),
          'width': m.width,
          'height': m.height,
          // A valid digest resembles a raw credential to _redact.
          'sha256': scheduled && m.sha256 != null
              ? SecretSanitizer.redact(m.sha256!)
              : m.sha256,
          'position': m.position,
        },
    ];
  }

  Map<String, Object> _encodeTargets(
    PublishedPostSnapshot snapshot, {
    bool scheduled = false,
  }) => {
    'stripGps': snapshot.stripGps,
    for (final entry in snapshot.targets.entries)
      entry.key.name: _encodeTarget(entry.value, scheduled: scheduled),
  };

  @override
  Future<void> saveMetricSnapshots(
    String runId,
    List<PlatformMetricsSnapshot> snapshots,
  ) async => _transaction(() {
    _batch(
      '''
      INSERT INTO publish_metric_snapshots (
        run_id, platform, availability, captured_at, metrics_json, note_safe, error_code
      ) VALUES (?,?,?,?,?,?,?)
      ''',
      snapshots.map(
        (m) => [
          runId,
          m.platform.name,
          m.availability.name,
          m.capturedAt.microsecondsSinceEpoch,
          jsonEncode({
            'batchId': _redact(m.batchId),
            'views': m.views,
            'reach': m.reach,
            'likes': m.likes,
            'comments': m.comments,
            'saves': m.saves,
            'shares': m.shares,
            'clicks': m.clicks,
            'outboundClicks': m.outboundClicks,
            'subscribers': m.subscribers,
          }),
          _metricText(m.noteSafe, 512),
          _metricText(m.errorCode, 128),
        ],
      ),
    );
  });

  @override
  Future<List<PlatformMetricsSnapshot>> loadMetricSnapshots(
    String runId,
  ) async => _db
      .select(
        'SELECT * FROM publish_metric_snapshots WHERE run_id=? ORDER BY captured_at ASC, id ASC',
        [runId],
      )
      .map(_decodeMetrics)
      .toList();

  @override
  Future<Map<String, List<PlatformMetricsSnapshot>>>
  loadLatestMetricsByRun() async {
    final latest = <String, List<PlatformMetricsSnapshot>>{};
    for (final row in _db.select('''
      SELECT * FROM publish_metric_snapshots WHERE id IN (
        SELECT id FROM (
          SELECT id, ROW_NUMBER() OVER (
            PARTITION BY run_id, platform ORDER BY captured_at DESC, id DESC
          ) AS rank FROM publish_metric_snapshots
        ) WHERE rank = 1
      ) ORDER BY run_id, platform
    ''')) {
      (latest[row['run_id'] as String] ??= []).add(_decodeMetrics(row));
    }
    return latest;
  }

  @override
  Future<List<PublishedHashRecord>> loadPublishedHashes() async =>
      _db.select('SELECT * FROM published_media_hashes ORDER BY id').map((r) {
        final platform = r['platform'] as String?;
        return PublishedHashRecord(
          sha256: r['sha256'] as String?,
          pHash: r['phash'] as String?,
          label: r['label'] as String,
          platform: platform == null
              ? null
              : PlatformKind.values.byName(platform),
          accountId: r['account_id'] as String?,
          destinationId: r['destination_id'] as String?,
          destinationLabel: r['destination_label'] as String?,
          publishedAt: _date(r['published_at']),
          remoteUrl: r['remote_url'] as String?,
        );
      }).toList();

  @override
  Future<void> savePublishedHashes(List<PublishedHashRecord> records) async =>
      _transaction(
        () => _batch(
          '''
        INSERT INTO published_media_hashes (
          sha256, phash, label, platform, published_at, remote_url,
          account_id, destination_id, destination_label
        ) VALUES (?,?,?,?,?,?,?,?,?)
        ON CONFLICT DO UPDATE SET
          destination_label=coalesce(excluded.destination_label, published_media_hashes.destination_label),
          published_at=excluded.published_at, remote_url=excluded.remote_url
      ''',
          records.map(
            (r) => [
              r.sha256,
              r.pHash,
              r.label,
              r.platform?.name,
              r.publishedAt?.microsecondsSinceEpoch,
              _redact(r.remoteUrl),
              _checkedMetadata(r.accountId),
              _redact(r.destinationId),
              _redact(r.destinationLabel),
            ],
          ),
        ),
      );

  @override
  Future<List<PinterestBoard>> loadCachedBoards({String? accountId}) async {
    final scope = accountId?.trim() ?? '';
    return _db
        .select(
          "SELECT * FROM cached_boards WHERE platform='pinterest' "
          "${accountId == null ? '' : 'AND account_id=?'} ORDER BY rowid",
          [if (accountId != null) scope],
        )
        .map(
          (r) => PinterestBoard(
            id: r['board_id'] as String,
            accountId: r['account_id'] == '' ? null : r['account_id'] as String,
            name: r['name'] as String,
            description: r['description'] as String,
            privacy: r['privacy'] as String,
          ),
        )
        .toList();
  }

  /// An explicit account replaces its cache. Without one, replace only legacy
  /// boards and upsert individually scoped boards, preserving their siblings.
  @override
  Future<void> saveCachedBoards(
    List<PinterestBoard> boards, {
    String? accountId,
  }) async => _transaction(() {
    final scope = accountId?.trim() ?? '';
    final now = DateTime.now().microsecondsSinceEpoch;
    _db.execute(
      "DELETE FROM cached_boards WHERE platform='pinterest' AND account_id=?",
      [scope],
    );
    _batch(
      '''
      INSERT INTO cached_boards (
        platform, account_id, board_id, name, description, privacy, synced_at
      ) VALUES ('pinterest',?,?,?,?,?,?)
      ON CONFLICT(platform, account_id, board_id) DO UPDATE SET
        name=excluded.name, description=excluded.description,
        privacy=excluded.privacy, synced_at=excluded.synced_at
    ''',
      boards.map(
        (b) => [
          _checkedMetadata(
            accountId == null ? b.accountId?.trim() ?? '' : scope,
          ),
          b.id,
          b.name,
          b.description,
          b.privacy,
          now,
        ],
      ),
    );
  });
}

// Fixed precision keeps TEXT ordering chronological even within a millisecond.
String _utcText(DateTime utc) {
  final iso = utc.toIso8601String();
  return utc.microsecond == 0 ? iso.replaceFirst('Z', '000Z') : iso;
}

InstagramAuthMode? _decodeAuthMode(Object? value) =>
    value == null ? null : InstagramAuthMode.values.byName(value as String);

Map<String, Object?> _encodeTarget(
  PublishedTargetSnapshot t, {
  bool scheduled = false,
}) {
  return {
    'accountId': ?(scheduled
        ? _redact(t.accountId)
        : _checkedMetadata(t.accountId)),
    'destinationId': ?_redact(t.destinationId),
    'destinationLabel': ?_redact(t.destinationLabel),
    'destinationAddress': ?_redact(t.destinationAddress),
    'instagramAuthMode': ?t.instagramAuthMode?.name,
    'caption': scheduled ? _redact(t.caption) : t.caption,
    'title': scheduled ? _redact(t.title) : t.title,
    'hashtags': scheduled ? t.hashtags.map(_redact).toList() : t.hashtags,
    'boardId': _redact(t.boardId),
    'standardAccess': ?t.standardAccess,
    'boardName': scheduled ? _redact(t.boardName) : t.boardName,
    'pinterestAllPhotos': t.pinterestAllPhotos,
    'tgAttachOriginals': t.tgAttachOriginals,
    'igCropMode': t.igCropMode.name,
  };
}

String? _metricText(String? value, int limit) {
  if (value == null) return null;
  final safe = SecretSanitizer.redact(
    value,
  ).replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ').trim();
  return safe.length > limit ? safe.substring(0, limit) : safe;
}

PlatformMetricsSnapshot _decodeMetrics(Row row) {
  final m = jsonDecode(row['metrics_json'] as String) as Map<String, dynamic>;
  return PlatformMetricsSnapshot(
    platform: PlatformKind.values.byName(row['platform'] as String),
    availability: MetricAvailability.values.byName(
      row['availability'] as String,
    ),
    capturedAt: _date(row['captured_at'])!,
    batchId: m['batchId'] as String?,
    views: m['views'] as int?,
    reach: m['reach'] as int?,
    likes: m['likes'] as int?,
    comments: m['comments'] as int?,
    saves: m['saves'] as int?,
    shares: m['shares'] as int?,
    clicks: m['clicks'] as int?,
    outboundClicks: m['outboundClicks'] as int?,
    subscribers: m['subscribers'] as int?,
    noteSafe: row['note_safe'] as String?,
    errorCode: row['error_code'] as String?,
  );
}

String? _redact(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  if (SecretKeys.isSecretKey(trimmed) || _rawCredential.hasMatch(trimmed)) {
    return '[REDACTED]';
  }
  return SecretSanitizer.redact(
    value,
    knownSecrets: _credential.allMatches(value).map((m) => m[1] ?? m[0]!),
  );
}

DateTime? _date(Object? micros) => micros == null
    ? null
    : DateTime.fromMicrosecondsSinceEpoch(micros as int, isUtc: true);

const _cropNames = {
  InstagramCropMode.original: 'original',
  InstagramCropMode.crop4x5: 'crop_4_5',
  InstagramCropMode.crop1x1: 'crop_1_1',
  InstagramCropMode.fitWhite: 'fit_white',
  InstagramCropMode.fitBlur: 'fit_blur',
};

Uint8List? _pack(List<double>? values) {
  if (values == null) return null;
  final bytes = ByteData(values.length * 4);
  for (var i = 0; i < values.length; i++) {
    bytes.setFloat32(i * 4, values[i], Endian.little);
  }
  return bytes.buffer.asUint8List();
}

Float32List? _unpack(Uint8List? bytes) {
  if (bytes == null) return null;
  if (bytes.length % 4 != 0) {
    throw const FormatException('Invalid embedding size.');
  }
  final data = ByteData.sublistView(bytes);
  final values = Float32List(bytes.length ~/ 4);
  for (var i = 0; i < values.length; i++) {
    values[i] = data.getFloat32(i * 4, Endian.little);
  }
  return values;
}
