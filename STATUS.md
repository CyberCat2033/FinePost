# Статус проекта — FinePost

Хронологический журнал завершения стадий (новые записи сверху).

---

## Стадия 4 — Локальный ИИ-клиент (Ollama / OpenAI-compatible VLM) (`done`)

**Дата**: 2026-12-26

### Сделано
- Расширен чистый Dart-слой `packages/domain` (`contracts.dart`):
  - добавлены `VlmGenerationTarget` (`allPlatforms`, `singlePlatform`, `hashtagsOnly`), `VlmErrorCode`, безопасное исключение `VlmException`, поля `target`/`targetPlatform`/`totalMediaCount` в `VlmGenerationRequest`, опциональное поле `modelUsed` в `VlmGenerationResult` и детерминированный отборщик кадров `VlmFrameSelector.select` (обложка первой + равномерная выборка до 4 репрезентативных кадров из серии).
- Реализован пакет `packages/ai_client` (`finepost_ai_client`, чистый Dart `dart:io` без сторонних HTTP-зависимостей):
  - `SerialGenerationQueue` (`serial_queue.dart`): строгая очередь `concurrency = 1` с мгновенной отменой ожидающих задач и освобождением при `dispose()` без нарушения сериализации предшествующей задачи;
  - `VlmPromptBuilder` (`prompt_builder.dart`): мультимодальные запросы `/v1/chat/completions` (`image_url` перед текстовыми инструкциями для устойчивости к усечению контекста в Ollama), строгая JSON-схема под каждую область генерации (`allPlatforms`, `singlePlatform`, `hashtagsOnly`, текстовый пост только для Telegram), поддержка пресетов стиля, подсказки контекста, локали, опционального EXIF без GPS и бюджетированного списка досок Pinterest (≤30 досок, обрезка длинных описаний);
  - `VlmResponseParser` (`response_parser.dart`): линейный парсер без backtracking-регулярок, проверка `finish_reason == 'length'`, очистка рассуждений `<think>...</think>` и Gemma 4 `<|channel>thought...<channel|>` с отклонением незакрытых блоков, снятие code fences, строгая валидация типов полей, нормализация/дедупликация хештегов и валидация `suggested_board_id` строго по списку кэшированных досок;
  - `OpenAiCompatibleVlmClient` (`openai_compatible_vlm_client.dart`): статическая и динамическая конфигурация (`VlmEndpointConfig`), обнаружение моделей (`/models`, `/v1/models`, `/api/tags`), каскад совместимости `response_format` (`json_schema` → `json_object` → без поля при HTTP 400/422), принудительное прямое соединение (`DIRECT`) для loopback-хостов (исключает утечку фото/ключей в `HTTP_PROXY`), запрет редиректов, лимит тела 4 МБ, немедленный обрыв сокета по `CancelToken` / `dispose()`, таймаут на чтение конфигурации и редактирование секретов через `SecretSanitizer`.
- Интегрировано в `apps/desktop`:
  - `LiveServiceConnectionTester.testAi` делегирован в `OpenAiCompatibleVlmClient.testConnection()` (устранено дублирование HTTP-пробы моделей);
  - `FinePostApp` подключает `OpenAiCompatibleVlmClient.dynamic` с проверкой неизменности origin при чтении `ai.api_key` из `SecretVault`;
  - `StudioViewModel` выполняет реальный VLM-пайплайн: отбор до 4 кадров, in-memory ресайз `≤768 px` через `MediaCoreClient.prepareVlmImage` (включая демо-ассеты `800×600` при доступном FFI), передачу только реальных кэшированных досок в реальном workspace, сохранение ручных правок при позднем ответе ИИ (сравнение со снапшотом старта и отбрасывание при изменении состава `mediaIds`), отмену активной генерации при смене URL/модели/ключа ИИ и точечные методы `regeneratePlatformDraft` / `regenerateHashtags` / `cancelAiGeneration`;
  - в `PlatformLabView`, `PlatformPreviewStage` и `DesktopShell` добавлены: полоса прогресса подготовки фото/генерации (с указанием исходной группы при переключении, `semanticsLabel` и кнопкой `Cancel` + отмена по `Esc`), встроенный баннер безопасной ошибки ИИ с кнопкой `Dismiss`, кнопки точечной перегенерации площадки (`Regenerate Telegram/Instagram/Pinterest`) и хештегов (`Regenerate hashtags`), поле и превью хештегов Pinterest, честный статус AI-пилюли в шапке и +11 пар ключей EN/RU в `l10n`.
- Проведено ревью всего диффа Стадии 4 через Codex (`gpt-6.3-astra`, `--effort high`), исправлены все 11 выявленных замечаний (прокси на loopback, гонка смены endpoint/ключа, защита ручных правок, теги рассуждений Gemma 4 и `finish_reason`, отмена/dispose при зависшем `configProvider`, строгая валидация полей, порядок изображений в промпте Ollama, линейный парсер, ресайз демо-PNG ≤768 px, прогресс с привязкой к группе и фильтрация демо-досок).

### Проверено
- `dart format --output=none --set-exit-if-changed apps packages` — 0 расхождений (77 файлов).
- `flutter analyze --no-pub` по всему workspace — 0 замечаний.
- `python3 tool/check_workspace.py` — 0 нарушений; `python3 -m unittest -v tool/test_check_workspace.py` — 11/11 passed.
- Единый полный прогон всех Dart/Flutter тестов workspace (лог в scratch) + точечный перезапуск после фикса расширения демо-PNG — **179/179 passed**:
  - `packages/domain`: 47/47 passed;
  - `packages/design_system`: 9/9 passed;
  - `packages/media_core`: 18/18 passed;
  - `packages/storage`: 18/18 passed;
  - `packages/ai_client`: 14/14 passed (мок-HTTP `/v1/chat/completions`, `/models`, `/v1/models`, `/api/tags`, мультимодальный порядок, каскад `json_schema` → `json_object` → plain, `<think>` и Gemma 4 `<|channel>thought`, `finish_reason: length`, отклонение битых типов, строгая очередь `concurrency = 1`, отмена ожидающих и активных запросов, отмена/dispose `configProvider`, редактирование секретов);
  - `packages/platforms`: 1/1 passed;
  - `apps/desktop`: 72/72 passed (66 прежних + 6 новых в `ai_generation_test.dart`: отбор 4 из 6 кадров `≤768 px`, сохранение в SQLite, точечная перегенерация площадки/хештегов, смена группы в полёте, защита ручных правок, отмена при смене endpoint, отсутствие демо-досок в реальном workspace, живой Rust FFI `prepareVlmImage` для реального фото и 800×600 демо-PNG с проверкой JPEG `≤768 px`, и widget-тесты прогресса/отмены/`Esc`/ошибки/Pinterest-хештегов включая RU 1.5x на `960×700`).
- Сборка `flutter build linux --debug`, живой запуск на Linux/Hyprland (`libfinepost_media_core.so` и `libsqlite3.so` подтверждены в `/proc/<pid>/maps`) и визуальная проверка скриншота `stage4_live_window.png` (`940×1002`) — чистая вёрстка без переполнений.

### Не проверено
- Живой тест против реального запущенного локального сервера **Ollama** (`gemma4:e4b`/`e2b` или `qwen3-vl`) или **`llama-server`** — на текущем хосте `ollama` и `llama-server` не установлены; проверка выполнялась против локального mock HTTP-сервера с реальными JPEG-кадрами от Rust `media_core`.
- Второй ПК (AMD Cezanne ноутбук) и сборки под Windows/macOS.

### Риски
- После установки реальной Ollama / `llama-server` стоит выполнить короткую живую проверку промпта на `gemma4:e4b` и `qwen3-vl:4b`, чтобы при необходимости подстроить `temperature` или формулировки пресетов под реальное качество подписей.
- В `DesktopShell` глобальный хоткей `Tab` по утверждённой таблице из `DECISIONS.md` переключает канал предпросмотра (когда фокус вне поля ввода), что ограничивает прямой обход кнопок перегенерации вперёд по `Tab` (доступны через `Shift+Tab` от полей ввода и мышью); общий клавиатурный аудит и возможное уточнение раскладки запланированы на Стадию 6.

### Следующий шаг
- **Стадия 5**: реализовать `packages/platforms` (движок публикации поверх `PublishStateMachine`, `TelegramPublisher` с оригиналами в комментариях и контролем лимита 50 MB, `InstagramPublisher` + `CloudflareR2Staging` / `CloudflaredTunnelStaging`, `PinterestPublisher` с загрузкой досок в `cached_boards` и индикацией Trial/Standard) и подключить к `StudioViewModel` и живым карточкам предпросмотра.

---

## Стадия 3 — Локальное хранилище SQLite, зашифрованный Vault и Settings (`done`)

**Дата**: 2026-12-26

### Сделано
- Расширен чистый Dart-слой `packages/domain`:
  - добавлены несекретные поля настроек площадок и стейджинга в `AppSettings` (`telegramChannelId`, `telegramDiscussionGroupId`, `instagramUserId`, `instagramAppId`, `r2AccountId`, `r2BucketName`, `r2PublicBaseUrl`, `cloudflaredBinaryPath`, `pinterestAppId`, `pinterestStandardAccess`), снапшот-поля в `PublishRun` (`groupTitle`, `photoCount`, `tgAttachOriginals`) и метаданные в `PublishedHashRecord`;
  - добавлены `SecretKeys` (канонические ключи секретов), `SecretSanitizer.redact` (редактирование известных секретов, URL-encoded форм, Telegram bot token, Bearer/Basic, AWS/R2 ключей, PEM и query-параметров), `ServiceConnectionTester` и расширенный контракт `WorkspaceRepository`.
- Реализован адаптер `packages/storage` (`finepost_storage`, чистый Dart на `sqlite3: ^2.9.4` + `cryptography: ^2.9.0`):
  - `SqliteWorkspaceRepository` (`storage_paths.dart`, `schema.dart`, `settings.dart`, `sqlite_workspace_repository.dart`): WAL-режим, `PRAGMA foreign_keys = ON`, миграция `PRAGMA user_version = 1` со всеми 9 таблицами из `ARCHITECTURE.md` (`media_items`, `post_groups`, `post_group_items`, `platform_drafts`, `publish_runs`, `publish_targets`, `published_media_hashes`, `cached_boards`, `app_settings`), компактная упаковка эмбеддингов в `Float32` little-endian `BLOB`, транзакционный `replaceWorkspace` и жёсткий allowlist + проверка на утечку секретов в `app_settings`;
  - `SecretVault` (`secret_vault.dart`, `keyring.dart`, `windows_credentials.dart`, `private_files.dart`): `CompositeSecretVault` с приоритетом системного keyring (`LinuxLibsecretBackend` через `secret-tool` с передачей секрета строго через `stdin`, `MacOsKeychainBackend` через `/usr/bin/security -i`, `WindowsCredentialBackend` через нативный FFI `advapi32.dll`) и автоматическим fallback на `EncryptedFileSecretVault` (AES-256-GCM со свежим 96-битным nonce на каждую запись, атомарной записью и правами `0600` на `vault.enc`/`vault.key` до записи ключа, `0700` на каталог).
- Реализована read-only диагностика подключений в `apps/desktop/lib/src/services/service_connection_tester.dart` (`LiveServiceConnectionTester`): проверка AI (`/models` + `/api/tags` с автосбором списка моделей), Telegram (`getMe` + `getChat` с автоопределением `linked_chat_id`), Instagram (`GET /me?fields=id,username` по Bearer), Cloudflare R2 (read-only AWS SigV4 `HEAD` по бакету без загрузки файлов), `cloudflared --version` и Pinterest (`GET /v5/user_account` с учётом Trial/Standard) — все ошибки прогоняются через `SecretSanitizer`.
- Связаны `StudioViewModel`, `FinePostApp` и расширенный экран `SettingsPage` (+57 новых ключей EN/RU в `l10n`):
  - гидратация из SQLite и `CompositeSecretVault` на старте, сериализованная очередь сохранения (`flushPersistence`), запись хэшей опубликованных фото в индекс дублей, переключение языка EN/RU;
  - в `Settings`: переключатель языка, статус SQLite и бэкенда Vault, карточка дефолтов EXIF/публикации (`defaultStripGps`, `defaultIncludeExifInAi`, `defaultTgAttachOriginals`, `pinterestDefaultAllPhotos`), выбор/ручной ввод VLM-модели + опциональный API key, раскрывающиеся секции Telegram/Instagram/Pinterest и R2/`cloudflared` с маскируемыми полями Vault (`Save`/`Clear`/показ) и кнопками «Test connection».

### Проверено
- `dart format --output=none --set-exit-if-changed apps packages` — 0 расхождений (72 файла).
- `flutter analyze --no-pub` по всему workspace — 0 замечаний.
- `python3 tool/check_workspace.py` — 0 нарушений; `python3 -m unittest -v tool/test_check_workspace.py` — 11/11 passed.
- Единый полный прогон всех Dart/Flutter тестов workspace (лог в scratch) — **159/159 passed**:
  - `packages/domain`: 46/46 passed (включая `secret_sanitizer_test.dart`);
  - `packages/design_system`: 9/9 passed;
  - `packages/media_core`: 18/18 passed;
  - `packages/storage`: 18/18 passed (файловый перезапуск SQLite, миграции, AES-256-GCM, права `0600`, детекция подмены шифротекста, проверка отсутствия plaintext-секретов в `.sqlite`/`.sqlite-wal`/`vault.enc`, fallback `CompositeSecretVault`, а также проверка Linux-адаптера с подменным `secret-tool` на передачу секрета через `stdin`);
  - `packages/ai_client`, `packages/platforms`: 2/2 passed;
  - `apps/desktop`: 66/66 passed (33 прежних + 23 локальных mock-HTTP/process теста `LiveServiceConnectionTester` + 10 сквозных тестов перезапуска SQLite/Vault, отсутствия секретов в БД и UI-тестов `SettingsPage` на `960×700`/`1280×800`/`1600×900` в EN/RU и масштабе 1.5x).
- Живая сборка и запуск на Linux/Hyprland (`flutter build linux --debug` с изолированным `XDG_DATA_HOME`):
  - подтверждено создание каталога `0700` и БД `finepost.sqlite` (WAL, `user_version = 1`, все 9 таблиц) и одновременная загрузка `libfinepost_media_core.so` и `libsqlite3.so` в `/proc/<pid>/maps`;
  - подтверждён автоматический fallback `CompositeSecretVault` на `Encrypted File Vault (AES-256-GCM · 0600)` при отсутствии активного `org.freedesktop.secrets` (`vault.enc` и `vault.key` созданы с правами `0600`);
  - визуально проверены скриншоты живого окна (`stage3_live_window.png`) и расширенного экрана настроек (`stage3_settings_render.png`, 1280×1020) — чистая вёрстка, без переполнений и артефактов.

### Не проверено
- Живые внешние API (Telegram, Instagram, Cloudflare R2, Pinterest, Ollama) — проверки проводились строго на локальных mock-HTTP серверах и без реальной отправки постов/файлов.
- Живой системный `org.freedesktop.secrets` (на текущей сессии Hyprland сервис не запущен; Linux-адаптер `secret-tool` проверен на подменном бинарнике), а также нативные keyring/сборки на Windows (Credential Manager FFI) и macOS (Keychain).
- Второй ПК (AMD Cezanne ноутбук).

### Риски
- На Windows при сборке релиза (Стадия 6) понадобится упаковать `sqlite3.dll` рядом с исполняемым файлом (аналогично `finepost_media_core.dll`), так как `packages/storage` использует легковесный `sqlite3: ^2.9.4` без сетевой загрузки C-исходников в CMake.
- Если пользователь включает/выключает системный `gnome-keyring` между запусками на Linux, секреты, сохранённые в `vault.enc`, не мигрируются автоматически в keyring (хранилища независимы — осознанно для простоты без двойного хранения).

### Следующий шаг
- **Стадия 4**: реализовать `packages/ai_client` (OpenAI-совместимый VLM-клиент `/v1/chat/completions` для Ollama / `llama-server`, последовательная очередь concurrency = 1, отмена, in-memory ресайз ≤768 px, структурированный JSON-ответ для TG/IG/Pinterest с пресетами, контекстом, опциональным EXIF и подбором доски) и подключить к кнопке генерации и точечной перегенерации в Studio.

---

## Стадия 2 — Rust `native/media_core`, FFI-мост, реальный импорт, DnD и SigLIP ONNX (`done`)

**Дата**: 2026-12-26

### Сделано
- Зафиксированы решения владельца в `DECISIONS.md`: `.jxl` исключён из MVP (импорт JPEG/PNG/WebP), дефолт Pinterest — обложка + тумблер «All photos as separate pins», базовая таблица хоткеев `?` сохранена.
- Создан CPU-only Rust-крейт `native/media_core` (`Cargo.toml`, `src/{lib,exif,hash,image_ops,export,embedding,ffi}.rs` + `tests/{ffi,media,onnx}.rs`):
  - чтение EXIF (`kamadak-exif`: ориентация 1..8, `DateTimeOriginal`/fallback mtime, камера/объектив/фокусное/диафрагма/ISO, детекция GPS);
  - SHA-256 + 64-bit dHash (16 hex) + извлечение доминантного цвета `#RRGGBB` для Dynamic Material You;
  - быстрые CPU-миниатюры (`fast_image_resize` + `rayon`, атомарная запись и кэш), in-memory JPEG ≤768 px для VLM (`fp_prepare_vlm_image`, без записи на диск);
  - расчёт кропа и экспорт под Instagram (`original`, `crop_4_5`, `crop_1_1`, `crop_1_91_1`, `fit_white`, `fit_blur`) с удалением GPS по умолчанию;
  - локальный CPU-инференс ONNX через `ort` 2.0-rc.15 (статически слинкованный CPU EP без CUDA/NVIDIA/Vulkan) с кэшированием сессий и быстрым 64D визуальным фоллбэком (`visual_hist_v1`), когда опциональные веса SigLIP ещё не скачаны;
  - безопасный C ABI (`fp_version`, `fp_free_string`, `fp_free_bytes`, `fp_probe_and_import_batch`, `fp_compute_embedding`, `fp_prepare_vlm_image`, `fp_export_for_platform`, `fp_compute_crop_rect`) с `catch_unwind`.
- Создан Dart FFI-пакет `packages/media_core` (`finepost_media_core`): `NativeMediaCoreClient` (`Isolate.run`, импорт батчами по 8 с прогрессом и отменой `CancelToken`), рекурсивный сканер `scanSupportedImagePaths` (JPEG/PNG/WebP, пропуск `.jxl`), и `SiglipModelManager` (потоковое скачивание по запросу, `.part` + атомарный rename, проверка SHA-256, отмена).
- Расширен `packages/domain`: контракты `MediaCoreClient` / `MediaImportRequest` / `MediaProbeResult` / `MediaExportRequest` / `SiglipModelStatus`, `DuplicateDetector` (SHA-256 + 64-bit dHash Hamming), калибровка `PhotoClusterer` под высокоразмерные SigLIP-векторы и защита от смешивания моделей эмбеддингов.
- Расширен `packages/design_system` (`FpPaletteSeeds.resolve` для `#RRGGBB` из реальных фото) и `tool/check_workspace.py` (границы `finepost_media_core`).
- Подключён реальный пайплайн в `apps/desktop`:
  - `Import Photos` (меню `Import Files...` / `Import Folder...` через `file_selector`), прогресс-баннер с отменой, пропуск `.jxl` с уведомлением;
  - общий виджет `MediaThumbnailImage` для рендера реальных файлов с диска + фоллбэк на демо-ассеты;
  - перестановка кадров в киноленте через drag-and-drop и кнопки `<`/`>`, кросс-групповой DnD, `Split` / `Merge...` / `Unlock & re-cluster`, компактная строка EXIF + бейдж `GPS stripped`, подсветка дубликатов;
  - карточка `Local Visual Grouping (SigLIP ONNX CPU)` в `Settings` (статус, загрузка с прогрессом/отменой, `Re-embed workspace`);
  - автоматическая упаковка `libfinepost_media_core.so` в `bundle/lib/` в `apps/desktop/linux/CMakeLists.txt`.

### Проверено
- `dart format --output=none --set-exit-if-changed apps packages` — 0 расхождений (57 файлов).
- `flutter analyze --no-pub` по всем 7 пакетам workspace — 0 замечаний.
- `python3 tool/check_workspace.py` — 0 нарушений; `python3 -m unittest -v tool/test_check_workspace.py` — 11/11 passed.
- Rust `native/media_core`: `cargo fmt --check`, `cargo clippy --offline --all-targets -- -D warnings`, `cargo test --offline` (14/14 passed, включая реальный CPU-инференс ONNX), `cargo build --release --offline`; `ldd` подтвердил отсутствие `libcuda`/`libnvidia`/`libvulkan`.
- Все Dart/Flutter тесты (единый прогон, лог в scratch):
  - `packages/domain`: 37/37 passed;
  - `packages/design_system`: 9/9 passed;
  - `packages/media_core`: 18/18 passed (включая реальный FFI и локальный HTTP-сервер для `SiglipModelManager`);
  - `packages/storage`, `packages/ai_client`, `packages/platforms`: 3/3 passed;
  - `apps/desktop`: 33/33 passed (25 Stage 1 + 8 новых Stage 2).
- **Живой CPU-бенчмарк на 40 реальных фото** (включая фото из `~/FinePost/test/` и 2 `.jxl`, пропущенных сканером): импорт 40/40 за **2347 мс** (**58.7 мс/фото**, 0 ошибок), перегруппировка `PhotoClusterer` в RAM за **0.42–4.06 мс**, `prepareVlmImage` — **18 мс**, `exportForPlatform(crop4x5, stripGps: true)` — **28 мс**, `/proc/self/maps` подтвердил **0 GPU/CUDA/Vulkan библиотек** в процессе.
- Сборка `flutter build linux --debug`, проверка `bundle/lib/libfinepost_media_core.so` (`0755`), живой запуск на Linux/Hyprland (подтверждена загрузка `libfinepost_media_core.so` в `/proc/<pid>/maps`) и визуальная проверка скриншота окна (чистая вёрстка без переполнений даже при `940×495`).

### Не проверено
- Загрузка реальных весов SigLIP (~95 МБ с HuggingFace) и качество семантической группировки на реальной фотосессии с весами SigLIP (в тестах проверен реальный CPU-инференс `ort` на синтетических ONNX-моделях со статической и динамической формой входа, а в 40-фото бенчмарке — фоллбэк `visual_hist_v1`).
- Физическое энергосостояние dGPU RTX 3060 в режиме `suspended` на Lenovo Legion (подтверждено отсутствие линковки/загрузки CUDA/NVIDIA/Vulkan библиотек через `ldd` и `/proc/self/maps`; на момент запуска на Legion dGPU была в состоянии `active` от хост-сессии).
- Второй ПК (AMD Cezanne ноутбук) и сборки/диалоги `file_selector` под Windows и macOS.

### Риски
- Пороги `PhotoClusterer` для 768-мерных векторов SigLIP заданы аналитически (`0.42 + 0.44 * sensitivity`) и могут потребовать мелкой подстройки после первого реального прогона с весами `siglip-base-patch16-224-q8`.
- На Windows и macOS потребуется добавить аналогичное правило копирования `finepost_media_core.dll` / `libfinepost_media_core.dylib` в CMake/Xcode (запланировано на Стадию 6).

### Следующий шаг
- **Стадия 3**: реализовать `packages/storage` (SQLite-схема с миграциями для фото, групп, черновиков, истории публикаций, кэша досок и настроек + `SecretVault` через системный keyring / зашифрованный `vault.enc` `0600`) и связать с экраном `Settings`.

---

## Стадия 1 — Каркас Flutter Workspace, `domain`, `design_system` и UI-оболочка (`done`)

**Дата**: 2026-12-26

### Сделано
- Поднят корневой Dart Pub Workspace (`pubspec.yaml`, `analysis_options.yaml`) с 6 пакетами: `apps/desktop` (`finepost_desktop`, Linux/Windows/macOS runners), `packages/domain` (`finepost_domain`), `packages/design_system` (`finepost_design_system`) и каркасами адаптеров `packages/storage`, `packages/ai_client`, `packages/platforms`.
- Реализован чистый Dart-слой `packages/domain`: иммутабельные сущности (`MediaItem`, `PostGroup`, `PlatformDraft`, `PublishRun`, `PublishTargetState`, `AppSettings`, `PinterestBoard`, `ExifSummary`), `PlatformRules` (правила доступности платформ для текстовых постов и лимит 50 MB для оригиналов Telegram), `PublishStateMachine` (идемпотентный `planRetryFailed` без дублей на успешных площадках), `PhotoClusterer` (RAM-кластеризация по косинусному сходству + EXIF-времени с сохранением `isManualLocked`), а также контракты адаптеров (`PlatformPublisher`, `MediaStagingProvider`, `VlmClient`, `SecretVault`, `WorkspaceRepository`, `CancelToken`).
- Реализован `packages/design_system`: `AppTheme.create` (Material 3, Dark/Light, **Neutral Canvas** с нейтральными серыми поверхностями ↔ **Dynamic Material You** через `ColorScheme.fromSeed`, расширение `AppSemanticColors`, `FpPaletteSeeds`), `AppMotion` (`package:animations` с соблюдением `MediaQuery.disableAnimationsOf`) и общие M3-виджеты (`FpSurfaceCard`, `FpStatusBadge`, `FpSelectableTile`, `FpSegmentedPill`, `FpFilterChip`, `FpStudioBackdrop`, `FpKbdBadge`, `FpEmptyState`).
- Реализован скрипт контроля инвариантов `tool/check_workspace.py` (+ 9 юнит-тестов в `tool/test_check_workspace.py`): проверка чистоты `domain`, границ зависимостей workspace, отсутствия хардкодных цветов/`fontSize`/`ThemeData(` в экранах, 100% паритета ключей и плейсхолдеров EN/RU в `l10n` и базовой защиты от утечки секретов.
- Собрана UI-оболочка `apps/desktop` строго по утверждённому **Варианту F («Platform Lab»)**: шапка с поиском и быстрым переключением Neutral/Dynamic, `NavigationRail` (`Studio` / `History` / `Settings` + `Keys`), 3-зонный Studio (левая лента групп с `DragTarget`, центральный редактор с ползунком `PhotoClusterer`, кинолентой `Draggable`, IG-кропом `Original`/`4:5`/`1:1`/`Fit White`/`Fit Blur`/`Grid`, блоком локального ИИ и панелью `Publish`/`Retry Failed Only`, правая сцена живой примерки `Phone`/`Wide` с переключением TG/IG/Pinterest), экраны `History` и `Settings`, модалка хоткеев `?` (без постоянной нижней полосы подсказок), полная локализация EN/RU (`app_en.arb`, `app_ru.arb`) и 7 демо-артов PNG в `apps/desktop/assets/demo/`.

### Проверено
- `dart format --output=none --set-exit-if-changed` по всем пакетам — 0 расхождений.
- `flutter analyze --no-pub` по всему workspace — 0 замечаний.
- `python3 tool/check_workspace.py` — 0 нарушений; `python3 -m unittest -v tool/test_check_workspace.py` — 9/9 passed.
- Unit/widget-тесты (единый прогон, лог сохранён в scratch):
  - `packages/domain`: 27/27 passed;
  - `packages/design_system`: 9/9 passed;
  - `packages/storage`, `packages/ai_client`, `packages/platforms`: 3/3 passed (каркасы);
  - `apps/desktop`: 25/25 passed (12 комбинаций `960×700`/`1280×800`/`1600×900` × EN/RU × масштаб текста 1.5x + `disableAnimations`, клавиатурные хоткеи и изоляция при фокусе в полях ввода, перегруппировка ползунком, текстовые посты, перенос фото, ИИ-генерация, частичный ретрай без дублей, `History`, `Settings`).
- Сборка `flutter build linux --debug` и живой запуск `finepost_desktop` на Linux/Hyprland: визуально проверены 2 скриншота окна (по первому скриншоту исправлены перенос метки `Settings` в `NavigationRail` и плотность шрифта полей редактора; второй скриншот подтвердил чистоту вёрстки).

### Не проверено
- Сборка и запуск под Windows и macOS (созданы стандартные раннеры Flutter, но сборка проверялась только на Linux x64).
- Проверка на втором ПК (AMD Cezanne / Lenovo Legion с RTX 3060) — актуально начиная со Стадии 2 (Rust CPU + ONNX) и Стадии 4 (Ollama).
- Пороги `PhotoClusterer` сейчас эвристические на синтетических 4D-эмбеддингах и будут откалиброваны на реальных векторах SigLIP на Стадии 2.
- Публикация и ИИ-генерация на Стадии 1 работают в демо-режиме (реальные сетевые API не вызывались).

### Риски
- Нет критичных блокеров для Стадии 2; перед стартом Стадии 2 нужно зафиксировать два мелких открытых вопроса из `DECISIONS.md` (импорт `.jxl` в MVP и дефолт Pinterest для мультифото-групп), а также подтвердить базовую раскладку хоткеев из `?`.

### Следующий шаг
- **Стадия 2**: создать Rust-крейт `native/media_core` + FFI-мост (чтение EXIF, чистка GPS, SHA-256/pHash, CPU-миниатюры, расчёт/экспорт IG-кропа и рамок, ONNX SigLIP на CPU) и подключить реальный импорт файлов/папок, drag-and-drop и перегруппировку в `apps/desktop`.

---

## Стадия 0 — Инициализация, правила, архитектура, HTML-макет и API-гайд (`done`)

**Дата**: 2026-12-26

### Сделано
- Создан репозиторий `/home/cybercat/Projects/FinePost` (`git init -b main`), подключён локальный проектный Flutter-плагин `.agents/plugins/flutter` (исключён в `.git/info/exclude` и `.gitignore`).
- Оформлены проектные документы истины: `AGENTS.md` (включая матрицу `--effort` для `codex exec -m gpt-6.3-astra`), `CLAUDE.md`, `ARCHITECTURE.md`, `PLAN.md`, `DECISIONS.md`, `STATUS.md`, `docs/PROJECT_MAP.md`, `CHANGELOG.md`, `CHANGELOG.ru.md`.
- Подготовлен интерактивный HTML-макет [`design/ui-options.html`](design/ui-options.html) (6 вариантов A–F, включая варианты D/E/F от `gpt-6.3-astra`). Владельцем зафиксирован **Вариант F («Platform Lab» / «Примерка на площадке»)** — см. `DECISIONS.md`.
- Написана пошаговая памятка по получению и настройке ключей платформ: [`docs/API_SETUP.md`](docs/API_SETUP.md).

### Проверено
- Структура каталогов, Git-инициализация, проектный Flutter-плагин и исключение `.agents/` из Git.
- Синтаксис JS в `design/ui-options.html` проверен через `node --check` (0 ошибок); макет проверен владельцем в Firefox.
- *(Код Flutter/Rust на Стадии 0 ещё не создавался — сборка и тесты появятся на Стадии 1.)*

### Следующий шаг (в отдельном диалоге)
- **Стадия 1**: создать Dart Pub Workspace (`apps/desktop`, `packages/domain`, `packages/design_system`, каркасы адаптеров), скрипт `tool/check_workspace.py`, l10n (`app_en.arb`/`app_ru.arb`) и реализовать UI-оболочку строго по **Варианту F** из `design/ui-options.html`.
- Перед стартом Стадии 2 уточнить 2 мелких открытых пункта из `DECISIONS.md` (импорт `.jxl` в MVP и дефолт Pinterest для мультифото-групп).
