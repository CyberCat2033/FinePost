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
  static const schemaVersion = 1;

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
        if (_db.userVersion == 0) {
          _db.execute(_schema);
          _db.userVersion = schemaVersion;
        } else if (_db.userVersion != schemaVersion) {
          throw StateError('Unsupported FinePost database version.');
        }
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
        pinterest_all_photos, updated_at
      ) VALUES (?,?,?,?,?,?,?,?,?)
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
  Future<List<PublishRun>> loadPublishHistory() async => _transaction(() {
    final targets = <String, Map<PlatformKind, PublishTargetState>>{};
    for (final r in _db.select('SELECT * FROM publish_targets')) {
      final platform = PlatformKind.values.byName(r['platform'] as String);
      (targets[r['run_id'] as String] ??= {})[platform] = PublishTargetState(
        platform: platform,
        status: PublishTargetStatus.values.byName(r['status'] as String),
        remotePostId: r['remote_post_id'] as String?,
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
            groupId: r['group_id'] as String,
            groupTitle: r['group_title'] as String,
            photoCount: r['photo_count'] as int,
            tgAttachOriginals: r['tg_attach_originals'] == 1,
            targets: targets[id] ?? const {},
            createdAt: _date(r['created_at'])!,
            completedAt: _date(r['completed_at']),
          );
        })
        .toList();
  }, readOnly: true);

  @override
  Future<void> savePublishRun(PublishRun run) async => _transaction(() {
    _db.execute(
      '''
      INSERT OR REPLACE INTO publish_runs (
        id, group_id, group_title, photo_count, tg_attach_originals, status,
        created_at, completed_at
      ) VALUES (?,?,?,?,?,?,?,?)
    ''',
      [
        run.id,
        run.groupId,
        run.groupTitle,
        run.photoCount,
        run.tgAttachOriginals,
        run.overallStatus.name,
        run.createdAt.microsecondsSinceEpoch,
        run.completedAt?.microsecondsSinceEpoch,
      ],
    );
    _batch(
      '''
      INSERT INTO publish_targets (
        id, run_id, platform, status, remote_post_id, remote_url, comment_status,
        error_code, error_message_safe, attempt_count, detail, updated_at
      ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)
    ''',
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
        ],
      ),
    );
  });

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
          sha256, phash, label, platform, published_at, remote_url
        ) VALUES (?,?,?,?,?,?)
        ON CONFLICT DO UPDATE SET published_at=excluded.published_at, remote_url=excluded.remote_url
      ''',
          records.map(
            (r) => [
              r.sha256,
              r.pHash,
              r.label,
              r.platform?.name,
              r.publishedAt?.microsecondsSinceEpoch,
              _redact(r.remoteUrl),
            ],
          ),
        ),
      );

  @override
  Future<List<PinterestBoard>> loadCachedBoards() async => _db
      .select(
        "SELECT * FROM cached_boards WHERE platform='pinterest' ORDER BY rowid",
      )
      .map(
        (r) => PinterestBoard(
          id: r['board_id'] as String,
          name: r['name'] as String,
          description: r['description'] as String,
          privacy: r['privacy'] as String,
        ),
      )
      .toList();

  @override
  Future<void> saveCachedBoards(List<PinterestBoard> boards) async =>
      _transaction(() {
        final now = DateTime.now().microsecondsSinceEpoch;
        _db.execute("DELETE FROM cached_boards WHERE platform='pinterest'");
        _batch('''
      INSERT INTO cached_boards (platform, board_id, name, description, privacy, synced_at)
      VALUES ('pinterest',?,?,?,?,?)
    ''', boards.map((b) => [b.id, b.name, b.description, b.privacy, now]));
      });
}

String? _redact(String? value) =>
    value == null ? null : SecretSanitizer.redact(value);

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
