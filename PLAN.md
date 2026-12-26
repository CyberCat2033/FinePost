# План разработки — FinePost

Каждый этап завершается проверками, обновлением `STATUS.md`, `docs/PROJECT_MAP.md`, `CHANGELOG*.md` (где релевантно) и локальным Git-коммитом после согласования.

| Этап | Название | Статус |
|---|---|---|
| 0 | Инициализация, правила, архитектура, HTML-макет, памятка по API | `done` |
| 1 | Каркас Flutter Workspace, `domain`, `design_system` и UI-оболочка | `done` |
| 2 | Rust `media_core` (EXIF, миниатюры, кроп, хэши, SigLIP ONNX) + группировка и DnD | `done` |
| 3 | Локальное хранилище SQLite, зашифрованный Vault и экран Settings | `done` |
| 4 | Локальный ИИ-клиент (Ollama / OpenAI-совместимый VLM) и генерация подписей | `done` |
| 5 | Платформенные адаптеры (TG, IG + R2/`cloudflared`, Pinterest) и движок публикации | `done` |
| 6 | Кроссплатформенная полировка, доступность, клавиатурный аудит и сборки | `done` |
| 7.1 | История постов (Вариант B), иммутабельные снапшоты и статистика TG/IG/Pinterest | `done` |
| 7.2 | Мультиаккаунты (профили площадок) и отложенный постинг (календарная очередь) | `pending` |
| 7.3 | Автоотбор смазанных/похожих кадров, настраиваемые водяные знаки и мультиязычные подписи | `pending` |
| 7.4 | Видео и Reels (CPU-safe `ffmpeg`/`ffprobe` + опциональный HW-экспорт, TG/IG/Pinterest) | `pending` |

---

## Этап 0 — Инициализация, правила, архитектура, макет и API-гайд
- **Цель**: зафиксировать фундамент проекта до первой строчки прикладного кода.
- **Артефакты**:
  - Репозиторий `/home/cybercat/Projects/FinePost`, локальный Flutter-плагин `.agents/plugins/flutter`.
  - Документы истины: `AGENTS.md`, `CLAUDE.md`, `ARCHITECTURE.md`, `PLAN.md`, `DECISIONS.md`, `STATUS.md`, `docs/PROJECT_MAP.md`, `CHANGELOG.md`, `CHANGELOG.ru.md`.
  - Интерактивный HTML-макет `design/ui-options.html` с 6 вариантами (A–F), живым переключением Neutral Canvas ↔ Dynamic Material You, DnD-демо, превью площадок и клавиатурной навигацией. **Выбран Вариант F («Platform Lab» / «Примерка на площадке»)**.
  - Пошаговая инструкция по получению и настройке API-ключей: `docs/API_SETUP.md`.
- **Критерий выхода**: выполнен — Вариант F зафиксирован в `DECISIONS.md`, Стадия 0 закрыта коммитом, проект готов к старту Стадии 1 в новом диалоге.

## Этап 1 — Каркас Flutter Workspace, `domain`, `design_system` и UI-оболочка
- **Цель**: собираемый чистый Dart Pub Workspace с жёсткими границами и утверждённым интерфейсом на мок-данных.
- **Задачи**:
  - Настроить корневой `pubspec.yaml` (workspace), `apps/desktop`, `packages/domain`, `packages/design_system`, `packages/storage`, `packages/ai_client`, `packages/platforms`.
  - Реализовать `packages/domain`: сущности (`MediaItem`, `PostGroup`, `PlatformDraft`, `PublishRun`, `PublishTargetStatus`, `AppSettings`), контракты репозиториев и провайдеров.
  - Реализовать `packages/design_system`: `AppTheme.create` (Material 3, Dark/Light, переключатель Neutral Canvas ↔ Dynamic Material You), `AppMotion`, общие M3-виджеты и обрезку ink/selection.
  - Подключить l10n (`app_en.arb` + `app_ru.arb`) и написать `tool/check_workspace.py` (проверка чистоты `domain`, отсутствия хардкодных цветов/`fontSize`, совпадения ключей l10n).
  - Собрать главный экран `apps/desktop` строго по утверждённому **Варианту F («Platform Lab»)** из `design/ui-options.html` (левая лента групп, средняя колонка редактора, правая сцена живой примерки `Phone`/`Wide` с переключением площадок, клавиатурная навигация, единый курсор и оверлей `?`).
- **Критерий выхода**: выполнен — `dart format`, `flutter analyze --no-pub`, `python3 tool/check_workspace.py`, все 73 unit/widget-теста пройдены, Linux-сборка запущена и живой скриншот окна проверен на соответствие Варианту F.

## Этап 2 — Rust `native/media_core` + автогруппировка и Drag-and-Drop
- **Цель**: быстрый импорт реальных фото, CPU-обработка без пробуждения dGPU, мгновенная автогруппировка и ручная курация.
- **Задачи**:
  - Создать Rust crate `native/media_core` + FFI-мост в Dart (`dart:ffi` / `flutter_rust_bridge` — выбрать минимальный вариант без лишнего бойлерплейта).
  - Реализовать чтение метаданных EXIF (время съёмки, камера/объектив), очистку GPS при экспорте, SHA-256 и перцептивный хэш (dHash/pHash), быструю генерацию CPU-миниатюр (и при подтверждении — декодер `.jxl`).
  - Реализовать расчёт Instagram-кропа (1:1, 4:5, 1.91:1) и экспорт в режиме `fit-with-borders` / `fit-with-blur`.
  - Подключить локальный ONNX-инференс SigLIP (`ort`, CPU по умолчанию) + менеджер скачивания/кэширования квантованных весов модели по запросу пользователя.
  - Реализовать кластеризацию (косинусное сходство + EXIF-разрыв по времени) с мгновенным пересчётом в RAM при движении ползунка чувствительности.
  - Связать UI: импорт папок/файлов, ручной drag-and-drop фото между группами, перестановка порядка и выбор обложки, слияние/разделение групп, предупреждение о дубликатах.
- **Критерий выхода**: выполнен — `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test` (14/14), `tool/check_workspace.py` (11/11) и 100 Dart/Flutter-тестов пройдены; реальный CPU-бенчмарк на 40 фото (58.7 мс/фото, перегруппировка 0.4–4.1 мс в RAM, 0 GPU-библиотек в процессе) и живой скриншот Linux-окна с загруженным `libfinepost_media_core.so` проверены.

## Этап 3 — Хранилище SQLite, зашифрованный Vault и Settings
- **Цель**: сохранение черновиков, истории публикаций и безопасное хранение секретов.
- **Задачи**:
  - Реализовать `packages/storage`: SQLite-схему (`media_items`, `post_groups`, `platform_drafts`, `publish_runs`, `publish_targets`, `cached_boards`, `app_settings`) и миграции.
  - Реализовать `SecretVault`: системный keyring (`libsecret` на Linux, Credential Manager на Windows, Keychain на macOS) с зашифрованным локальным fallback-хранилищем (`0600`).
  - Реализовать экран Settings: переключение Neutral Canvas ↔ Dynamic Material You, выбор ИИ-сервера/модели и проверка соединения, настройка ключей Telegram / Instagram / Cloudflare R2 / `cloudflared` / Pinterest с кнопкой «Test connection», настройки EXIF и поведения Pinterest.
- **Критерий выхода**: выполнен — `dart format`, `flutter analyze --no-pub`, `python3 tool/check_workspace.py` (11/11), все 159 тестов по 7 пакетам workspace пройдены (включая перезапуск с файловым SQLite + AES-256-GCM `vault.enc` и проверку отсутствия plaintext-секретов в `.sqlite`/`.sqlite-wal`/`vault.enc` и логах); проверена сборка Linux, создание всех 9 таблиц SQLite, fallback Vault (`0600`) на Hyprland и скриншоты живого окна + расширенного экрана Settings.

## Этап 4 — Локальный ИИ-клиент (Ollama / OpenAI-compatible VLM)
- **Цель**: генерация качественных подписей, хештегов и рекомендаций досок Pinterest с локальной VLM.
- **Задачи**:
  - Реализовать `packages/ai_client`: клиент `/v1/chat/completions` (Ollama и `llama-server`), список доступных моделей (`/api/tags` + `/v1/models`), последовательную очередь (1 тяжёлая генерация за раз), отмену запроса.
  - Подготовка фото для VLM: in-memory ресайз выбранных кадров группы до ≤768 px (до N ключевых кадров из серии, чтобы не перегружать контекст).
  - Структурированный JSON-промпт с возвратом полей для каждой площадки (TG caption, IG caption + hashtags, Pinterest title + SEO description + hashtags + suggested board из кэша досок пользователя), поддержка пресетов стиля и ручной подсказки контекста, опциональная подстановка EXIF камеры/объектива.
  - UI-состояния генерации (прогресс, отмена, точечная перегенерация только для одной площадки или только хештегов).
- **Критерий выхода**: выполнен в части клиентского адаптера, UI, мок-HTTP тестов и FFI-подготовки кадров — `dart format`, `flutter analyze --no-pub`, `python3 tool/check_workspace.py` (11/11), 179/179 Dart/Flutter тестов (включая 14 мок-HTTP тестов `packages/ai_client` и 6 сквозных/widget-тестов `apps/desktop/test/ai_generation_test.dart` с живым Rust FFI ресайзом `≤768 px`), ревью `gpt-6.3-astra` (`--effort high`) и живой скриншот Linux-окна; живой тест с реальным сервером Ollama (`gemma4:e4b`/`e2b` или `qwen3-vl`) отложен до установки Ollama на хосте (зафиксировано в `STATUS.md`).

## Этап 5 — Платформенные адаптеры и движок публикации
- **Цель**: надёжная публикация в один клик на Telegram, Instagram и Pinterest с живым предпросмотром и частичным ретраем.
- **Задачи**:
  - **PublishEngine (`packages/domain` + `packages/platforms`)**: стейт-машина на каждую площадку (`queued` → `preparing` → `staging` → `publishing` → `post_actions` → `published` / `failed`), кнопка «Retry failed platforms only» без риска дубля.
  - **TelegramPublisher**: `sendMessage` / `sendPhoto` / `sendMediaGroup`, перехват `is_automatic_forward` в группе обсуждений по `sender_chat.id` + `forward_origin.message_id`, ответ `sendDocument`/`sendMediaGroup(document)` с оригиналами (контроль лимита 50 MB + понятный статус при превышении).
  - **InstagramPublisher + MediaStagingProvider**:
    - `CloudflareR2Staging` (S3-совместимый PUT + гарантированный DELETE в `finally`).
    - `CloudflaredTunnelStaging` (временный локальный HTTP-сервер с одноразовым токеном + `cloudflared tunnel --url`, автоостановка после публикации).
    - Instagram Graph API (`graph.instagram.com`): одиночное фото и карусель (2–10 фото), поллинг статуса контейнера, автообновление 60-дневного токена.
  - **PinterestPublisher**: OAuth2 токен + обновление, загрузка списка досок (`GET /v5/boards`), `POST /v5/pins` через `image_base64` (или R2 URL), явная индикация Trial/Sandbox vs Standard статуса.
  - **Живой предпросмотр**: точные карточки превью для Telegram (с превью комментария-оригинала), Instagram (кроп/рамки, обрезка подписи на «more», хештеги), Pinterest (вертикальный пин, заголовок, доска).
- **Критерий выхода**: выполнен в части адаптеров, `PublishEngine`, UI/превью, локальных mock-HTTP/process тестов (261/261 Dart/Flutter + 11/11 Python guards), ревью `gpt-6.3-astra` (`--effort high`) и живого скриншота Linux-сборки; контролируемый чек-лист живого теста против реальных API Telegram / Instagram / R2 / `cloudflared` / Pinterest зафиксирован в `STATUS.md` (реальные публикации без разрешения владельца не выполнялись).

## Этап 6 — Кроссплатформенная полировка, доступность и релизные сборки
- **Цель**: довести MVP до повседневного рабочего инструмента на Linux, Windows и macOS.
- **Задачи**:
  - Скрипты сборки (`tool/build_linux.sh`, CI-матрица Linux/Windows/macOS для проверки сборки и тестов).
  - Полный аудит клавиатурной навигации, фокуса, масштаба текста ×2, ширины окна 900/1280/1600/2560 и режима `disableAnimations`.
  - Проверка на обоих устройствах владельца (AMD Cezanne ноутбук + Lenovo Legion RTX 3060): энергопотребление в простое, отсутствие пробуждения dGPU, скорость Ollama и ONNX.
  - Заполнение пользовательского `README.md`.
- **Критерий выхода**: выполнен в части Linux x64 сборки/упаковки (`tool/build_linux.sh`, `tool/package_release.py`, `.github/workflows/{ci,release}.yml`), полного аудита иконки Afterglow (Linux `.desktop`/`hicolor`/GTK, Windows `.ico`, macOS `AppIcon.appiconset`, шапка и карточки превью), клавиатурной навигации (`Tab`/`Shift+Tab` + `1–3`/`[` `]`/`Ctrl+Tab`), WCAG AA контраста, 2.0×-масштаба и ширин `900`/`1280`/`1600`/`2560`, `disableAnimations`, ревью Codex (`gpt-6.3-astra --effort high`), двуязычного `README` (`README.md`/`README.en.md`) и живой проверки на Lenovo Legion (`0.00%` idle CPU, RTX 3060 осталась `suspended`); второй ПК (AMD Cezanne), живой Ollama и нативный запуск Windows/macOS зафиксированы в «Не проверено» в `STATUS.md`.

## Этап 7 — Пост-MVP (разбит на 4 подстадии)

### Подстадия 7.1 — История постов и статистика публикаций (`done`)
- **Цель**: просмотр ранее опубликованных постов с неизменяемым снапшотом контента и сбор статистики публикаций по площадкам.
- **Задачи**:
  - Утверждённый HTML-макет [`design/stage7-history-options.html`](design/stage7-history-options.html) — **Вариант B (Visual Archive Grid + Slide-Over Inspector Drawer)**.
  - SQLite миграция `user_version = 2` (замена `INSERT OR REPLACE` на `UPSERT` в `publish_runs`/`publish_targets`, строгий атомарный `createPublishRun`, таблица иммутабельных снапшотов `publish_snapshots`, таблица снимков метрик `publish_metric_snapshots`, долговечные приватные превью-миниатюры с проверкой `gpsStripped`, сохранение всех `remotePostIds`, `destinationId` и `isSandbox`).
  - Адаптеры `PlatformAnalyticsProvider` в `packages/platforms`: Telegram (`t.me/<channel>/<msgId>?embed=1` для публичных каналов + Bot API `getChatMemberCount`; честный статус `unsupported` для приватных каналов и legacy-записей), Instagram Login Insights (`views`, `reach`, `likes`, `comments`, `saved`, `shares` с деградацией по правам), Pinterest v5 Pin Analytics (`IMPRESSION`, `SAVE`, `PIN_CLICK`, `OUTBOUND_CLICK`, проверка полноты сумм многопиновых публикаций + сохранённый `isSandbox`), плюс общие координаторы refresh токенов.
  - Отдельный `HistoryController` и переработка `HistoryPage` по Варианту B (адаптивная сетка архива, поиск/фильтры, выезжающий справа инспектор со снапшотом поста, лайтбоксом, KPI-плитками `FpMetricTile`, интерактивным графиком `FpTrendChart` с разрывами, вкладками площадок `1–3`, `Refresh stats`, `Duplicate to Studio`, иммутабельным `Retry failed`, `Copy link`).
- **Критерий выхода**: выполнен — `dart format`, `flutter analyze --no-pub`, `python3 tool/check_workspace.py`, `20/20` Python-тестов, **380/380** Dart/Flutter-тестов по 7 пакетам, полное ревью `gpt-6.3-astra --effort high` (закрыты все 4 P0, 9 P1 и 8 P2), сборка и живой запуск Linux (`user_version = 2`, 11 таблиц, RTX 3060 осталась `suspended`) и инспекция скриншотов Варианта B; живые внешние API статистики, AMD Cezanne и Windows/macOS зафиксированы в «Не проверено» в `STATUS.md`.

### Подстадия 7.2 — Мультиаккаунты (профили площадок) и отложенный постинг (`pending`)
- Именованные профили площадок с изолированными ключами в `SecretVault` и привязкой досок/кэша к профилю.
- Встроенный кроссплатформенный календарь/очередь публикаций (один таймер до ближайшего поста, 0% CPU в простое, статус `Missed` с `Publish now` / `Reschedule` / `Cancel` при открытии).

### Подстадия 7.3 — Автоотбор смазанных/похожих кадров, водяные знаки и мультиязычные подписи (`pending`)
- Rust `media_core`: оценка резкости кадров на CPU и отбор похожих серийных дублей с выбором лучшего кадра.
- Настраиваемые водяные знаки (текст/PNG, позиция, масштаб, прозрачность) на этапе экспорта.
- Мультиязычная генерация подписей в `ai_client` и переключение языков на пост в Studio.

### Подстадия 7.4 — Видео и Reels (`pending`)
- Системный `ffmpeg`/`ffprobe` (настраиваемый путь, строго CPU `-hwaccel none` по умолчанию + опциональный тумблер аппаратного кодирования в Settings с рантайм-детектом).
- Импорт видео, выбор обложки-кадра, VLM-подписи по ключевым кадрам и публикация видео/Reels в Telegram, Instagram и Pinterest.
