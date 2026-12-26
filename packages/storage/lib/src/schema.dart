part of 'sqlite_workspace_repository.dart';

const _schema = '''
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
