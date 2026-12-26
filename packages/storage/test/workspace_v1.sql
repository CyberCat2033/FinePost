-- Frozen v1 schema and representative data, independent of production DDL.
PRAGMA user_version = 1;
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

INSERT INTO app_settings VALUES ('localeCode', '"ru"'), ('telegramChannelId', '"@snow"');
INSERT INTO media_items VALUES (
  'm', '/snow.jpg', 'snow.jpg', 1024, 'sha', '0011223344556677', 800, 600, 100,
  'Camera', NULL, '{"hasGps":false}', NULL, X'0000803F', 'SigLIP',
  NULL, 0, NULL, NULL, 101
);
INSERT INTO post_groups VALUES (
  'g', 'Зима', 1, 'm', 4, 100, 'Snow', 'minimal', 1, 'crop_4_5', 1, 0, '#111111', 102, 103
);
INSERT INTO post_group_items VALUES ('g', 'm', 0);
INSERT INTO platform_drafts VALUES (
  'g', 'pinterest', 1, 'Snow', 'Winter', '["#snow"]', 'b', 1, 104
);
INSERT INTO publish_runs VALUES ('run', 'g', 'Зима', 1, 1, 'published', 105, 107);
INSERT INTO publish_targets VALUES (
  'run:telegram', 'run', 'telegram', 'published', '42', 'https://example.org/42',
  'delivered', NULL, NULL, 2, 'Done', 106
);
INSERT INTO published_media_hashes VALUES (
  7, 'sha', '0011223344556677', 'Snow', 'telegram', 107, 'https://example.org/42'
);
INSERT INTO cached_boards VALUES ('pinterest', 'b', 'Snow', 'Cold', 'public', 108);
