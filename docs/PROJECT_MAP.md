# Карта проекта — FinePost

Быстрая навигация по файлам, модулям и командам. Поддерживается актуальной после каждой значимой стадии.

## 1. Документы истины и справочники
- [`AGENTS.md`](../AGENTS.md) — правила разработки, архитектура, M3/Neutral-Dynamic UI, безопасность, железо AMD/Legion, роутинг Codex `gpt-6.3-astra`.
- [`CLAUDE.md`](../CLAUDE.md) — команды сборки/тестов, обход песочницы Flutter и краткий список запретов.
- [`DECISIONS.md`](../DECISIONS.md) — зафиксированные решения владельца и открытые вопросы.
- [`ARCHITECTURE.md`](../ARCHITECTURE.md) — слои, потоки данных, Rust `media_core`, локальный ИИ, платформенные адаптеры, схема SQLite.
- [`PLAN.md`](../PLAN.md) — этапы 0–7 и критерии готовности.
- [`STATUS.md`](../STATUS.md) — итоги этапов, проверки, риски и открытые чек-листы.
- [`docs/API_SETUP.md`](API_SETUP.md) — пошаговое получение ключей Telegram, Instagram Login API, Cloudflare R2, `cloudflared` и Pinterest API v5.
- [`CHANGELOG.md`](../CHANGELOG.md) / [`CHANGELOG.ru.md`](../CHANGELOG.ru.md) — пользовательская история изменений (EN / RU).

## 2. Дизайн-макеты (`design/`)
- [`design/ui-options.html`](../design/ui-options.html) — интерактивный HTML-макет главного окна (Варианты A–F, переключатель Neutral Canvas ↔ Dynamic Material You, Dark/Light, DnD, превью TG/IG/Pinterest, клавиатура + `?`). **Утверждён Вариант F («Platform Lab» / «Примерка на площадке»).**

## 3. Структура кода (актуально после Стадии 4)
- `pubspec.yaml` / `analysis_options.yaml` — корневой Dart Pub Workspace (7 пакетов) и строгие правила анализа (`strict-casts`, `strict-inference`, `strict-raw-types`).
- `apps/desktop/` (`finepost_desktop`) — Flutter Desktop приложение (Linux, Windows, macOS):
  - `lib/main.dart`, `lib/src/app.dart` — точка входа и `FinePostApp` с `AnimatedTheme` поверх `AppTheme.create`, подключением `NativeMediaCoreClient.open()`, `SqliteWorkspaceRepository.open()`, `CompositeSecretVault.open()`, `OpenAiCompatibleVlmClient.dynamic(...)`, `LiveServiceConnectionTester()` и локалью из настроек.
  - `lib/src/services/service_connection_tester.dart` — read-only диагностика подключений (AI делегирован в `OpenAiCompatibleVlmClient.testConnection()`, Telegram `getMe`/`getChat`, Instagram `/me`, R2 AWS SigV4 `HEAD`, `cloudflared --version`, Pinterest `/v5/user_account`) с таймаутами и санитизацией секретов.
  - `lib/src/state/studio_view_model.dart` — `StudioViewModel` (`ChangeNotifier`) с гидратацией и сериализованной записью в SQLite, `SecretVault`, проверкой соединений, реальным импортом (`MediaCoreClient`), `PhotoClusterer`, `DuplicateDetector`, реальным VLM-пайплайном (`generateAiCaptions`, `regeneratePlatformDraft`, `regenerateHashtags`, `cancelAiGeneration`, in-memory ресайз ≤768 px, защита ручных правок), `PublishStateMachine`, перестановкой кадров, слиянием/разделением/разблокировкой групп, управлением SigLIP, поиском, DnD и историей.
  - `lib/src/ui/shell/desktop_shell.dart` — верхняя панель (меню `Import Files...` / `Import Folder...`, баннер прогресса импорта, честный статус-бейдж AI), `NavigationRail`, глобальные хоткеи (включая `Esc` для отмены генерации ИИ) и изоляция ввода.
  - `lib/src/ui/studio/platform_lab_view.dart`, `platform_preview_stage.dart`, `media_thumbnail_image.dart` — главный экран Варианта F (лента групп, редактор с DnD/кнопками перестановки, Split/Merge/Unlock, строкой EXIF+GPS, полосой прогресса/отмены и баннером ошибок ИИ, кнопками точечной перегенерации площадки и хештегов, полем и превью хештегов Pinterest, живой примеркой реальных и демо-фото).
  - `lib/src/ui/pages/history_page.dart`, `settings_page.dart`, `lib/src/ui/dialogs/shortcuts_dialog.dart` — история, настройки (язык, SQLite/Vault, дефолты EXIF/публикации, поля секретов и «Test connection», карточка SigLIP ONNX), оверлей `?`.
  - `lib/l10n/app_en.arb`, `app_ru.arb` (+ сгенерированные `app_localizations*.dart`) и `assets/demo/*.png`.
  - `linux/CMakeLists.txt` — автоупаковка `libfinepost_media_core.so` в `bundle/lib/`.
  - `test/studio_shell_test.dart`, `test/studio_view_model_test.dart`, `test/service_connection_tester_test.dart`, `test/persistence_and_settings_test.dart`, `test/ai_generation_test.dart` — 72 теста.
- `packages/domain/` (`finepost_domain`) — чистый Dart: `lib/src/models.dart`, `publishing.dart` (`PlatformRules`, `PublishStateMachine`), `photo_clusterer.dart` (`PhotoClusterer` с калибровкой SigLIP), `duplicate_detector.dart` (`DuplicateDetector` SHA-256 + 64-bit dHash), `secret_sanitizer.dart` (`SecretSanitizer`), `contracts.dart` (`VlmClient`, `VlmGenerationTarget`, `VlmFrameSelector`, `VlmException`, `SecretKeys`, `SecretVault`, `WorkspaceRepository`, `ServiceConnectionTester`, `MediaCoreClient`, др.) + 47 unit-тестов.
- `packages/design_system/` (`finepost_design_system`) — `AppTheme.create` (M3 Dark/Light + Neutral Canvas / Dynamic Material You), `AppSemanticColors`, `FpPaletteSeeds` (включая `resolve('#RRGGBB')`), `AppRadii`, `AppMotion`, `FpSurfaceCard`, `FpStatusBadge`, `FpSelectableTile`, `FpSegmentedPill`, `FpFilterChip`, `FpStudioBackdrop`, `FpKbdBadge`, `FpEmptyState` + 9 widget-тестов.
- `packages/media_core/` (`finepost_media_core`) — Dart FFI-мост к `native/media_core` (`NativeMediaCoreClient` на `Isolate.run`, сканер JPEG/PNG/WebP `scanSupportedImagePaths`, потоковый загрузчик весов `SiglipModelManager` с SHA-256 и отменой) + 18 тестов (включая живой FFI).
- `native/media_core/` (`finepost_media_core` Rust crate) — CPU-only `cdylib`/`rlib`: `src/{lib,exif,hash,image_ops,export,embedding,ffi}.rs` (EXIF/GPS-strip, SHA-256/dHash, доминантный цвет, SIMD CPU-миниатюры, IG crop/fit-white/fit-blur, in-memory VLM JPEG, CPU-only ONNX `ort` + фоллбэк `visual_hist_v1`) + 14 Rust-тестов.
- `packages/storage/` (`finepost_storage`) — SQLite-репозиторий (`sqlite3: ^2.9.4`, 9 таблиц, WAL, миграция v1, `Float32` эмбеддинги, защита `app_settings` от секретов) и `SecretVault` (OS Keyring для Linux `secret-tool` / macOS `security` / Windows `advapi32.dll` + автоматический fallback на AES-256-GCM `vault.enc` `0600`) + 18 тестов.
- `packages/ai_client/` (`finepost_ai_client`) — OpenAI-совместимый локальный VLM-клиент (`OpenAiCompatibleVlmClient`, `SerialGenerationQueue` `concurrency = 1`, `VlmPromptBuilder`, `VlmResponseParser`: `/v1/chat/completions`, `/models` + `/v1/models` + `/api/tags`, каскад `response_format`, очистка `<think>` и Gemma 4 `<|channel>thought`, прямой `DIRECT` loopback, мгновенная отмена и редактирование секретов) + 14 тестов.
- `packages/platforms/` (`finepost_platforms`) — каркас адаптеров публикаций (реализация на Стадии 5).
- `tool/check_workspace.py` (+ `tool/test_check_workspace.py`, 11 тестов) — проверка чистоты `domain`, границ зависимостей (включая `finepost_media_core`), запрета хардкодных цветов/`fontSize`/`ThemeData`, паритета EN/RU в `l10n` и утечек секретов.
