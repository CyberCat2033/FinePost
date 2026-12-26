part of 'sqlite_workspace_repository.dart';

const _schema =
    '''
CREATE TABLE IF NOT EXISTS media_items (
  id TEXT PRIMARY KEY NOT NULL, source_path TEXT NOT NULL, file_name TEXT NOT NULL,
  file_size_bytes INTEGER NOT NULL, sha256 TEXT, phash TEXT,
  width INTEGER NOT NULL, height INTEGER NOT NULL, captured_at INTEGER,
  camera_model TEXT, lens_model TEXT, exif_summary_json TEXT NOT NULL,
  thumbnail_path TEXT, embedding_blob BLOB, embedding_model TEXT,
  dominant_color_hex TEXT, is_duplicate INTEGER NOT NULL, duplicate_note TEXT,
  art_asset_path TEXT, imported_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS post_groups (
  id TEXT PRIMARY KEY NOT NULL, title TEXT NOT NULL, is_manual_locked INTEGER NOT NULL,
  cover_media_id TEXT, sort_order INTEGER NOT NULL, captured_at INTEGER,
  context_hint TEXT NOT NULL, style_preset TEXT NOT NULL,
  tg_attach_originals INTEGER NOT NULL, ig_aspect_mode TEXT NOT NULL,
  strip_gps INTEGER NOT NULL, include_exif_in_ai INTEGER NOT NULL,
  palette_seed TEXT, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS post_group_items (
  group_id TEXT NOT NULL REFERENCES post_groups(id) ON DELETE CASCADE,
  media_id TEXT NOT NULL, position INTEGER NOT NULL,
  PRIMARY KEY (group_id, media_id)
);
CREATE TABLE IF NOT EXISTS platform_drafts (
  group_id TEXT NOT NULL REFERENCES post_groups(id) ON DELETE CASCADE,
  platform TEXT NOT NULL, enabled INTEGER NOT NULL, caption TEXT NOT NULL,
  title TEXT NOT NULL, hashtags_json TEXT NOT NULL, board_id TEXT,
  pinterest_all_photos INTEGER NOT NULL, updated_at INTEGER NOT NULL,
  account_id TEXT, telegram_channel_id TEXT,
  PRIMARY KEY (group_id, platform)
);
CREATE TABLE IF NOT EXISTS publish_runs (
  id TEXT PRIMARY KEY NOT NULL, group_id TEXT NOT NULL, group_title TEXT NOT NULL,
  photo_count INTEGER NOT NULL, tg_attach_originals INTEGER NOT NULL,
  status TEXT NOT NULL, created_at INTEGER NOT NULL, completed_at INTEGER,
  cover_preview_path TEXT, cover_art_asset_path TEXT, palette_seed TEXT,
  profile_id TEXT, schedule_id TEXT
);
CREATE TABLE IF NOT EXISTS publish_targets (
  id TEXT PRIMARY KEY NOT NULL,
  run_id TEXT NOT NULL REFERENCES publish_runs(id) ON DELETE CASCADE,
  platform TEXT NOT NULL, status TEXT NOT NULL, remote_post_id TEXT,
  remote_url TEXT, comment_status TEXT NOT NULL, error_code TEXT,
  error_message_safe TEXT, attempt_count INTEGER NOT NULL, detail TEXT,
  updated_at INTEGER NOT NULL, destination_id TEXT, is_sandbox INTEGER,
  remote_post_ids_json TEXT NOT NULL DEFAULT '[]', profile_id TEXT,
  account_id TEXT, destination_label TEXT, destination_address TEXT,
  board_id TEXT, standard_access INTEGER, instagram_auth_mode TEXT
);
CREATE INDEX IF NOT EXISTS targets_by_run ON publish_targets(run_id);
CREATE TABLE IF NOT EXISTS published_media_hashes (
  id INTEGER PRIMARY KEY AUTOINCREMENT, sha256 TEXT, phash TEXT,
  label TEXT NOT NULL, platform TEXT, published_at INTEGER, remote_url TEXT,
  account_id TEXT, destination_id TEXT, destination_label TEXT
);
CREATE TABLE IF NOT EXISTS app_settings (key TEXT PRIMARY KEY NOT NULL, value_json TEXT NOT NULL);
$_historySchema
$_accountTables
$_publishedIdentity
$_cachedBoards
''';

bool _columnExists(Database db, String table, String column) =>
    db.select('PRAGMA table_info($table)').any((row) => row['name'] == column);

// Early development builds already wrote v3 without the frozen login mode.
void _ensureTargetAuthMode(Database db) {
  if (!_columnExists(db, 'publish_targets', 'instagram_auth_mode')) {
    db.execute(
      'ALTER TABLE publish_targets ADD COLUMN instagram_auth_mode TEXT',
    );
  }
}

void _addColumn(
  Database db,
  String table,
  String column, [
  String type = 'TEXT',
]) {
  if (!_columnExists(db, table, column)) {
    db.execute('ALTER TABLE $table ADD COLUMN $column $type');
  }
}

// History and multi-account builds both used v2, with different columns.
void _upgradeToV3(Database db) {
  void addColumn(String table, String column, [String type = 'TEXT']) =>
      _addColumn(db, table, column, type);

  db.execute(_historySchema);
  db.execute(_accountTables);
  addColumn('platform_accounts', 'instagram_auth_mode', _instagramAuthMode);
  addColumn('platform_drafts', 'account_id');
  addColumn('platform_drafts', 'telegram_channel_id');
  addColumn('publish_runs', 'cover_preview_path');
  addColumn('publish_runs', 'cover_art_asset_path');
  addColumn('publish_runs', 'palette_seed');
  addColumn('publish_runs', 'profile_id');
  addColumn('publish_targets', 'destination_id');
  addColumn('publish_targets', 'is_sandbox', 'INTEGER');
  addColumn(
    'publish_targets',
    'remote_post_ids_json',
    "TEXT NOT NULL DEFAULT '[]'",
  );
  addColumn('publish_targets', 'profile_id');
  addColumn('publish_targets', 'account_id');
  addColumn('publish_targets', 'destination_label');
  addColumn('publish_targets', 'destination_address');
  addColumn('publish_targets', 'board_id');
  addColumn('publish_targets', 'standard_access', 'INTEGER');
  addColumn('published_media_hashes', 'account_id');
  addColumn('published_media_hashes', 'destination_id');
  addColumn('published_media_hashes', 'destination_label');
  db.execute('DROP INDEX IF EXISTS published_identity');
  db.execute(_publishedIdentity);

  if (!_columnExists(db, 'cached_boards', 'account_id')) {
    db.execute('''
ALTER TABLE cached_boards RENAME TO cached_boards_v1;
$_cachedBoards
INSERT INTO cached_boards (platform, account_id, board_id, name, description, privacy, synced_at)
SELECT platform, '', board_id, name, description, privacy, synced_at FROM cached_boards_v1;
DROP TABLE cached_boards_v1;
    ''');
  }
  // IF NOT EXISTS must not silently accept an incompatible snapshot table.
  db.select(
    'SELECT run_id, group_title, palette_seed, captured_at, media_json, '
    'targets_json, created_at FROM publish_snapshots LIMIT 0',
  );
}

void _upgradeToV4(Database db) {
  _ensureTargetAuthMode(db);
  if (!_columnExists(db, 'publish_runs', 'schedule_id')) {
    db.execute('ALTER TABLE publish_runs ADD COLUMN schedule_id TEXT');
  }
  db.execute('''
CREATE TABLE IF NOT EXISTS scheduled_posts (
  id TEXT PRIMARY KEY NOT NULL, group_id TEXT NOT NULL, title TEXT NOT NULL,
  scheduled_at_utc TEXT NOT NULL, timezone_name TEXT NOT NULL, status TEXT NOT NULL,
  snapshot_json TEXT NOT NULL, last_run_id TEXT, claimed_by TEXT,
  claimed_at_utc TEXT, error_message_safe TEXT, created_at_utc TEXT NOT NULL,
  updated_at_utc TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_scheduled_posts_status_time
  ON scheduled_posts(status, scheduled_at_utc);
  ''');
  db.select('''
    SELECT id, group_id, title, scheduled_at_utc, timezone_name, status,
           snapshot_json, last_run_id, claimed_by, claimed_at_utc,
           error_message_safe, created_at_utc, updated_at_utc
    FROM scheduled_posts LIMIT 0
  ''');
}

// Fresh and upgraded workspaces use the same column definitions.
void _upgradeToV5(Database db) {
  _addColumn(db, 'media_items', 'sharpness_score', 'REAL');
  _addColumn(db, 'media_items', 'is_culled', 'INTEGER NOT NULL DEFAULT 0');
  _addColumn(db, 'media_items', 'cull_reason');
  _addColumn(db, 'media_items', 'burst_group_id');
  _addColumn(db, 'post_groups', 'watermark_json');
  _addColumn(db, 'platform_drafts', 'language_config_json');
  _addColumn(db, 'platform_drafts', 'language_variants_json');
}

void _upgradeToV6(Database db) {
  _addColumn(db, 'media_items', 'media_kind', "TEXT NOT NULL DEFAULT 'photo'");
  _addColumn(db, 'media_items', 'video_metadata_json');
  _addColumn(db, 'publish_targets', 'intermediate_upload_id');
}

const _historySchema = '''
CREATE TABLE IF NOT EXISTS publish_snapshots (
  run_id TEXT PRIMARY KEY NOT NULL REFERENCES publish_runs(id) ON DELETE CASCADE,
  group_title TEXT NOT NULL, palette_seed TEXT, captured_at INTEGER NOT NULL,
  media_json TEXT NOT NULL, targets_json TEXT NOT NULL, created_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS publish_metric_snapshots (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  run_id TEXT NOT NULL REFERENCES publish_runs(id) ON DELETE CASCADE,
  platform TEXT NOT NULL, availability TEXT NOT NULL, captured_at INTEGER NOT NULL,
  metrics_json TEXT NOT NULL, note_safe TEXT, error_code TEXT
);
CREATE INDEX IF NOT EXISTS runs_by_created ON publish_runs(created_at DESC);
CREATE INDEX IF NOT EXISTS metrics_by_run_time
  ON publish_metric_snapshots(run_id, platform, captured_at DESC);
''';

const _instagramAuthMode = '''
TEXT NOT NULL DEFAULT 'instagramLogin'
  CHECK (instagram_auth_mode IN ('instagramLogin', 'facebookBusinessSystemUser'))
  CHECK (platform != 'instagram' OR instagram_auth_mode != 'facebookBusinessSystemUser'
         OR (external_id != '' AND external_id NOT GLOB '*[^0-9]*'))
''';

const _accountTables =
    '''
CREATE TABLE IF NOT EXISTS platform_accounts (
  id TEXT PRIMARY KEY NOT NULL, platform TEXT NOT NULL, label TEXT NOT NULL,
  handle TEXT NOT NULL, external_id TEXT NOT NULL, app_id TEXT NOT NULL,
  standard_access INTEGER NOT NULL, session_expires_at TEXT NOT NULL,
  is_default INTEGER NOT NULL, sort_order INTEGER NOT NULL,
  instagram_auth_mode $_instagramAuthMode
);
CREATE INDEX IF NOT EXISTS accounts_by_platform ON platform_accounts(platform, sort_order);
CREATE UNIQUE INDEX IF NOT EXISTS default_account_by_platform
  ON platform_accounts(platform) WHERE is_default=1;
CREATE TABLE IF NOT EXISTS telegram_channels (
  id TEXT PRIMARY KEY NOT NULL,
  account_id TEXT NOT NULL REFERENCES platform_accounts(id) ON DELETE CASCADE,
  channel_id TEXT NOT NULL, label TEXT NOT NULL, discussion_group_id TEXT NOT NULL,
  is_default INTEGER NOT NULL, sort_order INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS telegram_channels_by_account ON telegram_channels(account_id, sort_order);
CREATE TABLE IF NOT EXISTS account_presets (
  id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL, telegram_channel_id TEXT,
  instagram_account_id TEXT, pinterest_account_id TEXT, sort_order INTEGER NOT NULL
);
''';

const _publishedIdentity = '''
CREATE UNIQUE INDEX published_identity ON published_media_hashes (
  coalesce(sha256,''), coalesce(phash,''), coalesce(platform,''),
  coalesce(account_id,''), coalesce(destination_id,''), label
);
''';

const _cachedBoards = '''
CREATE TABLE IF NOT EXISTS cached_boards (
  platform TEXT NOT NULL, account_id TEXT NOT NULL DEFAULT '',
  board_id TEXT NOT NULL, name TEXT NOT NULL,
  description TEXT NOT NULL, privacy TEXT NOT NULL, synced_at INTEGER NOT NULL,
  PRIMARY KEY (platform, account_id, board_id)
);
''';
