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
| 7.2a | Совместимость Instagram Unified Login / Facebook Login for Business (SUAT, dual-mode) | `done` |
| 7.2b | Мультиаккаунты, каналы Telegram и Quick Presets (Вариант A, `feat/multi-accounts` → `main`) | `done` |
| Обновления, фаза 2 | Подписанные обновления в Desktop, Вариант A, защита активной работы и сохранение состояния в SQLite | `done` — аудит и локальные тесты пройдены, установка и перезапуск на трёх ОС требуют проверки |
| 7.2c | Отложенный постинг (Вариант B, Calendar Queue и баннер `Missed`) | `done` (ожидает коммита после синхронизации с `app_update`) |
| 7.3 | Автоотбор смазанных/похожих кадров, настраиваемые водяные знаки и мультиязычные подписи | `done` (проверено, коммит вместе с desktop-файлами 7.2c после согласования правок `app_update`) |
| 7.4 | Видео и Reels (CPU-safe `ffmpeg`/`ffprobe` + опциональный HW-экспорт, TG/IG/Pinterest) | `done` (проверено) |
| 7.5 | Унифицированный BYOK ИИ-клиент (Local, OpenRouter + DeepSeek Hybrid, Custom OpenAI-compat; Вариант B) | `done` (проверено) |
| v0.1.0 | Подготовка первого тега с двуязычными заметками | Подпись настроена для первого выпуска, ожидается проверка пакетов в Actions |
| CI после v0.1.0 | Параллельный импорт, отмена запуска туннеля и тест повторной публикации Instagram | Исправлены также контраст подсказок и тест отмены импорта. Ожидается повторная проверка Windows |
| До этапа 8 | Подключение Instagram по собственному токену, сверка профиля до загрузки | `done` (локальные тесты) |
| До этапа 8 | Страница FinePost и политика для Pinterest | Документы готовы, замена URL в кабинете ожидает проверки |
| 8 | Публичный OAuth и Hosted R2 Staging | `pending` — Instagram OAuth отложен, Pinterest и Hosted R2 ожидают решения по инфраструктуре |
| 9 | Подписочная система и монетизация (`FinePost Cloud` AI Proxy, квоты публикаций/Reels, Cloud Scheduler 24/7, биллинг; Вариант B) | `pending` (утверждён Вариант B, ожидает выбора биллинг-контура) |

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

## Этап 7 — Пост-MVP (7.1–7.5 `done`)

Завершены все подстадии 7.1, 7.2a, 7.2b, 7.2c, 7.3, 7.4 и 7.5 (унифицированный BYOK ИИ-клиент Local / OpenRouter + 2-Step Hybrid / Custom по утверждённому Варианту B).

### Подстадия 7.1 — История постов и статистика публикаций (`done`)
- **Цель**: просмотр ранее опубликованных постов с неизменяемым снапшотом контента и сбор статистики публикаций по площадкам.
- **Задачи**:
  - Утверждённый HTML-макет [`design/stage7-history-options.html`](design/stage7-history-options.html) — **Вариант B (Visual Archive Grid + Slide-Over Inspector Drawer)**.
  - SQLite миграция `user_version = 2` (замена `INSERT OR REPLACE` на `UPSERT` в `publish_runs`/`publish_targets`, строгий атомарный `createPublishRun`, таблица иммутабельных снапшотов `publish_snapshots`, таблица снимков метрик `publish_metric_snapshots`, долговечные приватные превью-миниатюры с проверкой `gpsStripped`, сохранение всех `remotePostIds`, `destinationId` и `isSandbox`).
  - Адаптеры `PlatformAnalyticsProvider` в `packages/platforms`: Telegram (`t.me/<channel>/<msgId>?embed=1` для публичных каналов + Bot API `getChatMemberCount`; честный статус `unsupported` для приватных каналов и legacy-записей), Instagram Login Insights (`views`, `reach`, `likes`, `comments`, `saved`, `shares` с деградацией по правам), Pinterest v5 Pin Analytics (`IMPRESSION`, `SAVE`, `PIN_CLICK`, `OUTBOUND_CLICK`, проверка полноты сумм многопиновых публикаций + сохранённый `isSandbox`), плюс общие координаторы refresh токенов.
  - Отдельный `HistoryController` и переработка `HistoryPage` по Варианту B (адаптивная сетка архива, поиск/фильтры, выезжающий справа инспектор со снапшотом поста, лайтбоксом, KPI-плитками `FpMetricTile`, интерактивным графиком `FpTrendChart` с разрывами, вкладками площадок `1–3`, `Refresh stats`, `Duplicate to Studio`, иммутабельным `Retry failed`, `Copy link`).
- **Критерий выхода**: выполнен — `dart format`, `flutter analyze --no-pub`, `python3 tool/check_workspace.py`, `20/20` Python-тестов, **380/380** Dart/Flutter-тестов по 7 пакетам, полное ревью `gpt-6.3-astra --effort high` (закрыты все 4 P0, 9 P1 и 8 P2), сборка и живой запуск Linux (`user_version = 2`, 11 таблиц, RTX 3060 осталась `suspended`) и инспекция скриншотов Варианта B; живые внешние API статистики, AMD Cezanne и Windows/macOS зафиксированы в «Не проверено» в `STATUS.md`.

### Подстадия 7.2a — Совместимость Instagram Unified Login / Facebook Login for Business (`done`)
- **Цель**: поддержать реальный режим приложения FinePost в Meta (**Instagram API (unified login)** через Facebook Login for Business с System-User Access Token) для личного использования, не ломая прежний `Instagram Login`.
- **Задачи**:
  - Явный `InstagramAuthMode` (`instagramLogin` по умолчанию для существующих установок vs `facebookBusinessSystemUser`), без определения типа токена по префиксу, с раздельными слотами Vault (`SecretKeys.instagramTokenFor(mode)`).
  - Раздельное исправление 3 путей: `ServiceConnectionTester` + `InstagramPublisher.testConnection` (`graph.facebook.com/v22.0`, проверка `GET /{ig-user-id}?fields=id,username` вместо `/me` со сверкой ID), `InstagramPublisher.publish` (верификация аккаунта до медиаподготовки/стейджинга, отключение `ig_refresh_token`), `InstagramAnalyticsProvider` + `analyticsBase` (доверенный origin `graph.facebook.com`, нормализация числовых/строковых Graph-кодов, классификация ошибок Insights/отзыва, отсутствие синтетического `+55 дней` в `StudioViewModel`, инвалидация статуса `Connected` при `ig_token_revoked`).
  - UI выбора режима в Settings (по утверждённому Варианту B из `design/stage72-profiles-schedule-options.html`), обновление EN/RU l10n и `docs/API_SETUP.md`.
- **Критерий выхода**: выполнен в части кода, UI, документации и mock-HTTP/widget тестов — `dart format`, `flutter analyze --no-pub`, `tool/check_workspace.py`, `20/20` Python-тестов, **442/442** Dart/Flutter-тестов, ревью `gpt-6.3-astra --effort high` (закрыты все 4 P1 и 7 P2), сборка и живой запуск Linux (RTX 3060 осталась `suspended`); живая проверка с реальным SUAT-токеном владельца зафиксирована в «Не проверено» в `STATUS.md`.

### Подстадия 7.2b — Мультиаккаунты, каналы Telegram и Quick Presets (`done` после проверки слияния)
- В `main` перенесён **Вариант A** из [макета аккаунтов](design/stage7-accounts-options.html) — Top-Bar Preset Pill, Compact Routing Strip, переключение в шапке превью и `SettingsAccountsCard`. Новые посты наследуют пресет или выбор по умолчанию.
- `PlatformAccount`, вложенные в бота `TelegramChannel` с автоопределением `linked_chat_id`, `AccountPreset` и `PublishTargetBinding` фиксируют выбор для каждого поста. Для каждого аккаунта Instagram доступен `InstagramAuthMode` из 7.2a (Instagram Login или Unified Login SUAT), для Pinterest изолированы доски и тариф Trial/Standard.
- `DuplicateDetector` различает цели. Ретрай и аналитика используют сохранённые аккаунт и адресат. Секреты мигрируют в отдельные ключи Vault. После SQLite v2 из 7.1 схема v3 (`user_version = 3`, 14 таблиц) добавляет `platform_accounts`, `telegram_channels`, `account_presets` и изолирует `cached_boards` по аккаунту.
- В исходной ветке прошли 360/360 Dart/Flutter и 20/20 Python тестов, ревью Codex `gpt-6.3-astra --effort high` и визуальная проверка Linux. Итоговый прогон объединённой версии ожидается.

### Подстадия 7.2c — Отложенный постинг (Calendar Queue, `pending`, следующий этап)
- Для расписания утверждён **Вариант B** из [макета](design/stage72-profiles-schedule-options.html) с мини-календарём и лентой Agenda Timeline.
- При постановке в очередь фиксировать аккаунт каждой площадки, канал Telegram, доску и тариф Pinterest. Смена активного пресета не меняет цели очереди. Для `scheduled_posts`, `schedule_targets` и связи с `publish_runs.schedule_id` потребуется отдельная миграция после v3.
- Один таймер до ближайшей публикации, 0% CPU в простое. При пропуске срока показать баннер `Missed` с действиями `Publish now` / `Reschedule` / `Cancel`.

#### Исходные требования к профилям и проверки 7.2
Изначально профиль назывался `PlatformProfile` (`profileId`, таблица `platform_profiles`). В 7.2b используются `PlatformAccount`, `accountId` и `platform_accounts`. Ниже сохранены требования к совместимости с будущим OAuth и к проверке всей 7.2.

  - Чистый Dart `PlatformProfile` в `packages/domain` (`profileId`, `provider`, `externalAccountId` включая Pinterest `id`, `authMode`, `instagramAuthMode`, `grantedScopes`, `capabilities`, nullable `tokenExpiresAt`, `ConnectionStatus`, `credentialGeneration`) + привязка `profileId` к `PlatformDraft`, `PublishTargetState`, `PublishedTargetSnapshot`, `schedule_targets` и `PinterestBoardCatalog`.
  - Изолированные ключи `SecretVault` (`v3.<provider>.<profileId>.<field>`, совместимые с macOS/Linux/Windows, контроль лимита Windows `2560` B, атомарная ротация пары токенов Pinterest) + безопасная повторяемая миграция прежних глобальных ключей (удаление старых только после read-back и коммита; запрет авторетрая для legacy `profile_id IS NULL`).
  - Изоляция адаптеров: refresh-координаторы по `(profileId, generation, env)` с отвязанной отменой, состояние `getUpdates` Telegram по verified `botId`, `Reconnect` с проверкой совпадения `externalAccountId`, остановка при отзыве только затронутой цели.
- **Критерий выхода**: полная матрица тестов (миграция v1/v2→v3 и прерывания Vault, 2 профиля одной сети, смена активного профиля при отложенном/идущем посте, отзыв доступа, параллельный refresh, отсутствие утечек секретов, ретрай только упавшей цели), `check_workspace.py`, живой скриншот и проверка `0.00%` idle CPU / dGPU `suspended`.

### Подстадия 7.3 — Автоотбор смазанных/похожих кадров, водяные знаки и мультиязычные подписи (`done`)
- Реализован утверждённый [Вариант B](design/stage7-3-media-multilang-options.html) — Curation Ribbon, Review Culls, Watermark Studio и выбор языка для каждой площадки.
- Rust `media_core`: оценка резкости кадров на CPU. В `domain` отбор кадров серии выполняет `BurstCuller`.
- Настраиваемые водяные знаки (текст/PNG, позиция, масштаб, прозрачность) на этапе экспорта.
- Мультиязычная генерация подписей в `ai_client` и выбор одного языка или EN+RU независимо от языка интерфейса.

### Подстадия 7.4 — Видео и Reels (`done`, утверждён Вариант B)
- Проверено — 986/986 тестов, сборка и запуск на Linux. Ограничения проверок перечислены в [STATUS.md](STATUS.md).
- Системный `ffmpeg`/`ffprobe` (настраиваемый путь, строго CPU `-hwaccel none` по умолчанию + опциональный тумблер аппаратного кодирования в Settings с рантайм-детектом).
- Импорт видео, выбор обложки-кадра, VLM-подписи по ключевым кадрам и публикация видео/Reels в Telegram, Instagram и Pinterest.

### Подстадия 7.5 — Унифицированный BYOK ИИ-клиент (`done`, утверждён Вариант B)
- **Цель**: дать продвинутым пользователям удобную работу со своими облачными и локальными ИИ (в первую очередь **OpenRouter** — включая VLM и DeepSeek — а также `Local Ollama / llama-server` и `Custom OpenAI-compatible`) без отдельной плитки DeepSeek Direct, без ломки приватности и без обязательной подписки.
- **Задачи**:
  - Реализовать утверждённый **Вариант B** из [`design/stage7-5-ai-stage9-subscription-options.html`](design/stage7-5-ai-stage9-subscription-options.html) (пилюля маршрута ИИ в шапке Studio + выезжающий `AI & Cloud Inspector` + компактная карточка `AI Engine` в Settings, включая **выбор языка генерации подписей** по умолчанию и по площадкам, независимый от языка интерфейса).
  - Расширить `packages/domain` (`AiProviderPreset { local, openRouter, custom, finePostCloud }`, `AiEndpointCapability.supportsVision`, опциональная конфигурация 2-шагового гибрида `Local Vision → OpenRouter/Custom text-only LLM`, структура `AiUsageMetrics`) и `packages/storage` (несекретные настройки провайдера в `app_settings` + изолированные ключи API в `SecretVault`).
  - Расширить `packages/ai_client` за существующим `VlmClient`: пресеты (`Local`, `OpenRouter`, `Custom`), заголовки OpenRouter, пропуск `/api/tags` для облачных URL, обработка `429` (`Retry-After`) и `402` (баланс), чтение `usage`, защита от отправки `image_url` в text-only модели (такие как `deepseek/deepseek-chat-v3` в OpenRouter) и опциональный 2-шаговый пайплайн `Local VLM (офлайн-описание кадра) → OpenRouter/Custom LLM (копирайт)`.
  - Добавить однократное предупреждение приватности перед отправкой сжатых кадров `≤768 px` (без GPS) на внешний хост, выбор модели/пресета в UI и полную EN/RU локализацию.
- **Критерий выхода**: выполнен — `dart format`, `flutter analyze --no-pub`, `tool/check_workspace.py`, `26/26` Python-тестов, **1032/1032** Dart/Flutter-тестов, независимое ревью `gpt-6.3-astra --effort high` (закрыты все 2 P0, 9 P1 и 10 P2), Linux debug-сборка/запуск (dGPU осталась `suspended`) и инспекция скриншотов Inspector + Settings. Живые внешние API, AMD Cezanne и Windows/macOS зафиксированы в «Не проверено» в [`STATUS.md`](STATUS.md).

---

## До этапа 8 — Instagram BYOK (`done` локально)
- Личные и публичные сборки работают с собственными токенами пользователей. Поддержаны Unified Login (SUAT) и Instagram Login, личный R2 или `cloudflared`.
- Проверка подключения сохраняет привязку к профилю. Несовпадение ID останавливает отправку до стейджинга или продолжения Reels. Живой тест по [инструкции](docs/API_SETUP.md) остаётся открытым.

## Этап 8 — Публичный OAuth и Hosted R2 Staging (`pending`)
- Вход Instagram через общее приложение FinePost отложен до подтверждения доступности для оператора и согласований с Meta. Это условие относится только к Instagram.
- **Цель**: подключение Instagram и Pinterest в один клик через системный браузер для обычного пользователя без собственного приложения разработчика, клиентского App Secret и личного R2-бакета, при сохранении `Advanced` (свои ключи), личного Telegram-бота и 100% офлайн-работы с локальными фото/черновиками.
- **Задачи**:
  - Согласовать хостинг серверного OAuth-брокера (**Cloudflare Workers + Durable Objects** или **собственный HTTPS-сервер**) и политику конфиденциальности / обновления `README*`.
  - Серверный OAuth-брокер: хранение App Secret только на сервере, точные HTTPS redirect URI, `state`, PKCE S256 (где поддерживается), привязка desktop-экземпляра (pairing + `client_verifier`), строго атомарная одноразовая сессия с TTL ~5 мин, 0% idle polling, лимиты запросов, без логирования OAuth-параметров и токенов в URL.
  - Meta Unified Login SUAT: серверное шифрованное хранилище SUAT + узкий API FinePost с короткоживущими device-токенами; Pinterest: серверный exchange/refresh с Continuous Refresh Token + прямая публикация с Desktop.
  - Отдельный сервис **Hosted R2 Staging** (`StagingProviderKind.hostedR2` за `MediaStagingProvider`): короткоживущие presigned single-object URL, карантинная валидация размера/MIME/checksum, локальная чистка EXIF/GPS, удаление в `finally` + 24h lifecycle (фото не идут через OAuth-обработчик).
  - Архитектурный задел под Этап 9: единая идентификация пользователя/устройства и хуки квот в бэкенде `FinePost Cloud`, чтобы подписки, Cloud AI Proxy и лимиты публикаций подключались без переписывания OAuth и Hosted R2.
  - Внешние проверки: Meta Business Verification + App Review (Advanced Access), Pinterest Standard Access (видеодемо), безопасность OAuth (подмена `state`, неверный verifier, истёкший и повторный callback, подмена `externalAccountId` при Reconnect).

---

## Этап 9 — Подписочная система и монетизация (`pending`, утверждён Вариант B)
- **Цель**: дать обычным пользователям готовый режим «всё включено без API-ключей» (`FinePost Cloud` AI + повышенные квоты Hosted-публикаций и Reels + Cloud Scheduler 24/7) при гарантированном сохранении бесплатного и неограниченного Local-first + BYOK режима.
- **Задачи**:
  - Согласовать финальную сетку тарифов (`Free Starter Cloud` / `Pro` / `Studio` + разовые пакеты AI Top-up) и платёжный контур (Global MoR Paddle / Lemon Squeezy и/или РФ/СНГ); UI строится по утверждённому **Варианту B** из [`design/stage7-5-ai-stage9-subscription-options.html`](design/stage7-5-ai-stage9-subscription-options.html).
  - **Серверный контур `FinePost Cloud` (расширение бэкенда Этапа 8)**:
    - **Cloud AI Proxy**: единый эндпоинт `/v1/ai/generate` поверх OpenRouter / мульти-провайдера с автороутингом моделей (`Standard` / `Pro`), подсчётом токенов и списанием AI-кредитов.
    - **Entitlements & Idempotent Quotas**: серверный учёт квот на Hosted-публикации (фото и видео/Reels), Hosted OAuth-аккаунты и AI-кредиты с обязательным `idempotency_key` (чтобы `Retry failed` никогда не списывал квоту повторно).
    - **Billing & Webhooks**: подписки (месяц/год), top-up пакеты кредитов, grace-период при неуспешном продлении, идемпотентная обработка вебхуков и клиентский портал управления подпиской.
    - **Cloud Scheduler 24/7**: серверный раннер отложенных публикаций поверх контракта `ScheduledPostRunner` (клиент готовит медиа/кроп/водяной знак/чистку GPS и отправляет пакет в Hosted R2, сервер публикует точно по расписанию при выключенном ПК).
  - **Десктопный клиент (`packages/domain`, `packages/ai_client`, `packages/storage`, `apps/desktop`)**:
    - Чистые контракты `CloudAccountState`, `SubscriptionEntitlement`, `QuotaSnapshot` и провайдер `FinePostCloudVlmClient` за тем же `VlmClient`.
    - Локальный подписанный кэш entitlement/квот с обновлением только при запуске или действии пользователя (**0% idle CPU**, без фонового поллинга).
    - Спокойный UI управления тарифом и квотами без навязчивых пейволлов для пользователей Local/BYOK + честная обработка `402` / исчерпания квоты с мгновенным предложением переключиться на Local/BYOK или докупить кредиты.
- **Критерий выхода**: сквозные тесты идемпотентности квот (`Retry failed = 0` списаний), обработка вебхуков и истечения подписки, проверка отсутствия деградации офлайн/BYOK-режима, `check_workspace.py`, полный прогон тестов, `0.00%` idle CPU и живой скриншот UI.
