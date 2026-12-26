# Changelog

All notable user-facing changes to **FinePost** will be documented in this file.

## [Unreleased]

### Added
- Initial project setup, architecture specification, platform API setup guide, and interactive Material 3 / Photo Canvas UI design mockup (approved: Variant F — Platform Lab).
- Stage 1 desktop shell & core workspace: Dart Pub Workspace (`apps/desktop`, pure Dart `packages/domain`, Material 3 `packages/design_system` with Neutral Canvas ↔ Dynamic Material You and Dark/Light modes, adapter package skeletons, `tool/check_workspace.py`), full EN/RU localization, keyboard-first navigation (`?` shortcuts modal, drag-and-drop photo regrouping, live RAM sensitivity clustering, Telegram/Instagram/Pinterest device preview stage, and idempotent partial-retry demo workflow).
- Stage 2 native CPU media core & real photo workflow: CPU-only Rust `native/media_core` crate + Dart FFI bridge (`packages/media_core`) with EXIF parsing and default GPS stripping, SHA-256 + 64-bit dHash duplicate detection, fast SIMD CPU thumbnails, Instagram crop/fit-white/fit-blur export, in-memory VLM JPEG preparation, CPU-only ONNX SigLIP inference with on-demand weight download in Settings and fast visual fallback, real JPEG/PNG/WebP file & folder import, Dynamic Material You color seeding from imported photos, filmstrip drag-and-drop/button reordering, and group split/merge/unlock controls.
- Stage 3 local SQLite persistence, encrypted SecretVault & expanded Settings: local SQLite workspace database (`packages/storage`, 9 tables with WAL and schema migrations) preserving drafts, photo groups, embeddings, publish history, duplicate-guard hashes, cached boards, and settings across restarts; encrypted `SecretVault` (OS keyring on Linux/macOS/Windows with automatic AES-256-GCM `0600` local file fallback); and expanded Settings with language switcher, EXIF/Pinterest defaults, masked credential inputs, and read-only "Test connection" diagnostics for AI, Telegram, Instagram, Cloudflare R2, `cloudflared`, and Pinterest.
