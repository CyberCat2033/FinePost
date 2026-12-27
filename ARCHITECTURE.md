# Архитектура — FinePost

Техническое описание модулей, потоков данных, контрактов и ограничений **FinePost**.
Все ключевые продуктовые решения зафиксированы в [`DECISIONS.md`](DECISIONS.md), правила разработки — в [`AGENTS.md`](AGENTS.md).

---

## 1. Структура монорепозитория (Dart Pub Workspace + Rust FFI)

```text
FinePost/
├── pubspec.yaml                  # Корневой Dart Pub Workspace (со Стадии 1)
├── apps/
│   └── desktop/                  # Flutter Desktop (Linux, Windows, macOS): экраны, ViewModels, l10n
├── packages/
│   ├── domain/                   # ЧИСТЫЙ Dart: модели, стейт-машина публикаций, кластеризация, контракты
│   ├── design_system/            # Material 3 тема, Neutral/Dynamic Canvas, AppMotion, общие виджеты
│   ├── storage/                  # SQLite (черновики, история, кэш досок) + SecretVault (keyring/enc)
│   ├── ai_client/                # OpenAI-совместимый VLM-клиент (Ollama / llama-server)
│   └── platforms/                # Адаптеры Telegram, Instagram (+ R2/cloudflared), Pinterest
├── native/
│   └── media_core/               # Rust FFI crate: EXIF/GPS-strip, CPU-thumbnails, crop/fit, hashes, SigLIP ONNX
├── design/                       # Интерактивные HTML-макеты UI до реализации на Flutter
├── docs/                         # PROJECT_MAP.md, API_SETUP.md и доп. справочники
└── tool/                         # check_workspace.py, скрипты сборки и проверок
```

### Границы зависимостей

```mermaid
flowchart TD
    UI["apps/desktop (Flutter UI + ViewModels + l10n)"]
    DS["packages/design_system (M3 Theme, Neutral/Dynamic, Widgets)"]
    DOM["packages/domain (Pure Dart: Entities, UseCases, Contracts)"]
    ST["packages/storage (SQLite + SecretVault)"]
    AI["packages/ai_client (Ollama / OpenAI-compatible VLM)"]
    PL["packages/platforms (Telegram, Instagram, Pinterest, Staging)"]
    RS["native/media_core (Rust FFI: EXIF, Crop, Hashes, SigLIP ONNX)"]

    UI --> DS
    UI --> DOM
    UI --> ST
    UI --> AI
    UI --> PL
    UI --> RS
    ST --> DOM
    AI --> DOM
    PL --> DOM
    PL --> RS
```

**Инвариант**: `packages/domain` не импортирует `dart:io`, `dart:ui`, `package:flutter`, HTTP-клиенты, SQLite или FFI. Контролируется автоматически через `tool/check_workspace.py`.

---

## 2. Поток обработки поста

```mermaid
flowchart LR
    IMP["1. Import Photos / Text"]
    MC["2. media_core (CPU)\nEXIF + SHA256/pHash +\nThumbnail + SigLIP Vec"]
    CL["3. Auto-Grouping (RAM)\nCosine + EXIF Time Gap\n+ Sensitivity Slider"]
    CUR["4. Manual Curation\nDrag & Drop, Cover,\nMerge/Split, Crop Mode"]
    VLM["5. Local VLM (Ollama)\n<=768px copies -> JSON:\nTG / IG / Pinterest Drafts"]
    PRV["6. Live Per-Platform Preview\nTG + Comment Original,\nIG Crop, Pinterest Pin"]
    PUB["7. Publish Engine\nPer-Platform State Machine\n+ Partial Retry"]

    IMP --> MC --> CL --> CUR --> VLM --> PRV --> PUB
```

---

## 3. Нативное ядро `native/media_core` (Rust FFI)

Выполняется на **CPU** (с многопоточностью `rayon`), чтобы на ноутбуке Lenovo Legion с RTX 3060 не пробуждать dGPU при импорте, скролле и кластеризации, и работать одинаково быстро на AMD Cezanne.

| Функция | Назначение | Детали |
|---|---|---|
| `probe_and_hash` | Импорт кадра | Читает размеры, ориентацию EXIF, дату съёмки (`DateTimeOriginal`), камеру/объектив, считает SHA-256 и 64-bit dHash/pHash для поиска дубликатов. |
| `generate_thumbnail` | Кэш превью | Быстрый ресайз на CPU (Lanczos/CatmullRom) с учётом EXIF Orientation в локальный кэш (JPEG/WebP 480 px). |
| `compute_embedding` | Автогруппировка | Квантованная **SigLIP / CLIP ONNX** (`ort`, ~90–150 МБ, CPU EP по умолчанию). Возвращает L2-нормированный вектор (512/768 float32), кэшируемый в SQLite. |
| `prepare_vlm_image` | Вход для ИИ | Ресайз копии в памяти до **≤768 px** по длинной стороне (JPEG Q82), без записи на диск. |
| `export_for_platform` | Подготовка к выкладке | Применяет EXIF Orientation, **удаляет GPS-теги по умолчанию** (опционально оставляя/читая камеру), подгоняет формат и лимиты под площадку (Instagram: 1:1 / 4:5 / 1.91:1 кроп или `fit-with-borders` / `fit-with-blur`; конвертация `.jxl`/HEIF в JPEG/PNG при необходимости). |

### Алгоритм автогруппировки (`packages/domain`)
- Исходные данные: L2-нормированные векторы `embedding` + `capturedAt` из EXIF (fallback — `fileModifiedAt`).
- Комбинированная метрика близости пары фото $(i, j)$:
  - визуальное сходство `cos(v_i, v_j) ∈ [-1, 1]`;
  - временной штраф/бонус по `|t_i - t_j|` (серии, снятые в пределах минут, получают буст; разрыв в часы/дни разделяет группы).
- Кластеризация (агломеративная / connected components по порогу `sensitivity ∈ [0.0, 1.0]`) работает **полностью в RAM за <10 мс** на 200 фото: движение ползунка в UI мгновенно перестраивает группы (при этом группы, помеченные пользователем как «закреплённые / правленные вручную», не ломаются без явного сброса).

---

## 4. ИИ-слой: локальный VLM, унифицированный BYOK и Cloud (`packages/ai_client`)

- **Протокол**: стандартный OpenAI-совместимый `POST /v1/chat/completions` с `image_url` (`data:image/jpeg;base64,...`) и `response_format` / JSON-схемой за единым контрактом `VlmClient` из `packages/domain`.
- **Текущие локальные бэкенды**:
  - **Ollama** (по умолчанию `http://127.0.0.1:11434/v1`) — автодетект CUDA на Legion и Vulkan/CPU на AMD.
  - Любой совместимый сервер (например, `llama-server` с Vulkan) подключается сменой Base URL в Settings.
- **Рекомендуемые локальные модели**:
  - `gemma4:e4b` / `gemma4:e2b` (нативное переменное соотношение сторон, компактный размер).
  - `qwen3-vl:4b` / `qwen3.5:4b` / `qwen3-vl:2b`.
- **Политика ресурсов**:
  - Очередь генерации строго **concurrency = 1** (одна тяжёлая VLM-задача за раз).
  - Для серии из >4 фото в промпт отправляются до 4 репрезентативных кадров (обложка + равномерная выборка), каждый ≤768 px.
- **Контракт ответа VLM (JSON)**:
  ```json
  {
    "telegram_caption": "...",
    "instagram_caption": "...",
    "instagram_hashtags": ["#..."],
    "pinterest_title": "...",
    "pinterest_description": "...",
    "pinterest_hashtags": ["#..."],
    "suggested_board_id": "board_id_or_null"
  }
  ```
- В промпт передаются: выбранный стиль-пресет (`Minimal`, `Editorial`, `Storytelling`, `Photojournalism`, `Custom`), короткая подсказка пользователя (контекст/место), язык генерации (включая поплощадочные языки и `EN+RU` из 7.3), опциональная сводка EXIF (камера/объектив/фокусное) и список названий досок Pinterest из локального кэша.
- **Планируемое расширение (Подстадия 7.5 — Унифицированный BYOK и Этап 9 — Cloud AI Proxy, утверждён Вариант B)**:
  - **4 провайдера (без отдельного `DeepSeek Direct`)**: `Local (Ollama / llama-server)`, **`OpenRouter`** (единый ключ для VLM `Gemini Flash` / `Qwen-VL` / `GPT-4o-mini` и текстовых моделей `DeepSeek`), `Custom OpenAI-compatible`, а на Этапе 9 — управляемый `FinePost Cloud AI Proxy` (без клиентских API-ключей провайдеров).
  - **Разделение Vision vs Text-only и 2-шаговый гибрид**: флаг `supportsVision` предотвращает отправку `image_url` в text-only модели (например, `deepseek/deepseek-chat-v3` через OpenRouter или текстовые Custom-модели). Для text-only моделей поддерживаются честный текстовый режим (текстовые посты / рерайт / перевод по контексту и EXIF) и опциональный **2-шаговый гибридный пайплайн**: `Шаг 1` — лёгкая локальная VLM (например `gemma4:e2b`) офлайн формирует визуальное описание кадра (фото не покидают ПК) → `Шаг 2` — текстовая модель в OpenRouter / Custom генерирует итоговый JSON по площадкам.
  - **Язык генерации в настройках**: выбор языка генерации подписей по умолчанию (и поплощадочные переопределения TG/IG/Pinterest, включая `EN+RU`, независимые от языка интерфейса) доступен прямо в секции `AI Engine` в Settings и в `AI & Cloud Inspector`.
  - **Облачная гигиена**: однократное явное уведомление приватности перед отправкой кадров `≤768 px` (без GPS) на внешний хост, пропуск Ollama-специфичного `/api/tags` на не-локальных URL, учёт токенов (`usage`), обработка `429` (`Retry-After`) и `402` (исчерпан баланс/квота).

---

## 5. Платформенные адаптеры (`packages/platforms`)

Общий интерфейс в `packages/domain`:
```dart
abstract interface class PlatformPublisher {
  PlatformKind get kind;
  Future<ConnectionCheckResult> testConnection();
  Future<PlatformPublishResult> publish(PublishJob job, CancelToken cancelToken);
}
```

### 5.1 Telegram (`TelegramPublisher`)
- **API**: Telegram Bot API (`https://api.telegram.org/bot<TOKEN>/...`), бот — администратор канала **и** привязанной группы обсуждений.
- **Публикация**:
  - Текстовый пост → `sendMessage`.
  - 1 фото → `sendPhoto`.
  - 2–10 фото → `sendMediaGroup` (`InputMediaPhoto`, подпись на первом элементе).
- **Оригиналы в комментарии** (если включён тумблер `attachOriginalsInComments` и есть фото):
  1. Перед публикацией проверяется размер каждого исходного файла (**лимит стандартного Bot API: 50 MB**). Превышение подсвечивается предупреждением до отправки (с возможностью пропустить слишком крупные оригиналы или отключить опцию).
  2. После отправки поста в канал бот сохраняет `channel_message_id` (или список ID для альбома — берётся первый `message_id`).
  3. Запускает короткий управляемый опрос `getUpdates` (таймаут ~25–30 с, с очисткой `offset`, только во время публикации — в простое поллинг **выключен**) и ждёт сервисный форвард в `discussion_group_id`, где `is_automatic_forward == true` и `forward_origin.chat.id == channel_id` и `forward_origin.message_id == channel_message_id`.
  4. Отвечает (`reply_parameters.message_id = forwarded_msg_id`) через `sendDocument` (1 файл) или `sendMediaGroup` (`InputMediaDocument`, батчами до 10 файлов) с оригинальными файлами без пережатия (с удалённым GPS, если включён режим приватности; либо сырой оригинал, если пользователь явно разрешил сохранение EXIF).
  5. Если форвард не пришёл за таймаут — основной пост остаётся `published`, а шаг `comment_originals` помечается `partial_failed` с кнопкой ретрая только комментария.

### 5.2 Instagram (`InstagramPublisher` + `MediaStagingProvider`)
- **Режимы API (явный выбор `InstagramAuthMode`, без определения типа токена по префиксу)**:
  - **`instagramLogin` (legacy / совместимость)**: **Instagram API with Instagram Login** (`https://graph.instagram.com/v22.0/...`), профессиональный аккаунт (Creator/Business) без обязательной Facebook Page; 60-дневный токен с обновлением через `/refresh_access_token`.
  - **`facebookBusinessSystemUser` (Unified Login / Facebook Login for Business, Подстадия 7.2a+)**: `https://graph.facebook.com/{version}/...`, System-User Access Token (SUAT); `/me` представляет системного пользователя, а не профиль Instagram — аккаунт проверяется по `GET /{ig-user-id}?fields=id,username` (либо discovery через `/me/assigned_instagram_accounts` / Page-связку). Авто-refresh через `ig_refresh_token` и синтетический срок 55–60 дней отключены; отзыв токена (`401`/Graph `190`) переводит профиль в `needsReconnect`. Минимальные права: `instagram_basic`, `instagram_content_publish`, `instagram_manage_insights` (без рекламы, DM и комментариев).
- **Ручное подключение (BYOK)**. В личных и публичных сборках каждый пользователь сохраняет собственный токен в Vault отдельно для аккаунта и режима. При проверке подключения и перед стейджингом или продолжением Reels адаптер сверяет ID. Для Instagram Login используется `GET /me`, для SUAT — явный ID. Пустой ID в Instagram Login заполняется при успешном Test connection. Несовпадение блокирует операцию с `ig_account_mismatch`. Уже подтверждённая цель с ID публикации не отправляется повторно.
- **Стейджинг временных публичных URL (`MediaStagingProvider`)**:
  - **Primary — `CloudflareR2Staging`**: загрузка подготовленного JPEG в R2 bucket по S3-совместимому API под случайным ключом `staging/<uuid>.jpg`, передача публичного HTTPS URL в Instagram, **гарантированное удаление объекта в `finally`** сразу после завершения `media_publish` (или ошибки) + рекомендация Lifecycle Rule 24h в бакете как страховка от падения приложения.
  - **Fallback — `CloudflaredTunnelStaging`**: локальный одноразовый HTTP-сервер на `127.0.0.1:0` с криптослучайным путём `/s/<token>/<id>.jpg` (ограниченный временный доступ до 3 GET для ретраев краулера Meta) + процесс `cloudflared tunnel --url http://127.0.0.1:<port>`, автозавершение процесса и сервера в `finally`.
  - **Планируется на Стадии 8 — `HostedR2Staging`**: отдельный от OAuth сервис выдачи короткоживущих single-object presigned PUT/DELETE URL в приватный R2-бакет с карантинной валидацией и квотами (без раздачи общего ключа R2).
- **Сценарий публикации**:
  - 1 фото: `POST /{ig-user-id}/media` (`image_url`, `caption`) → опрос статуса контейнера (`FINISHED`) → `POST /{ig-user-id}/media_publish`.
  - 2–10 фото (карусель): создание child-контейнеров (`is_carousel_item=true`, единый выбранный аспект кропа/рамок) → создание parent-контейнера (`media_type=CAROUSEL`, `children`, `caption`) → опрос статуса → `media_publish`.
  - Текстовый пост без фото: Instagram недоступен (UI явно деактивирует чекбокс IG с пояснением «Photo required»).

### 5.3 Pinterest (`PinterestPublisher`)
- **API**: Pinterest API v5 (`https://api.pinterest.com/v5/...`), OAuth 2.0 (`user_accounts:read`, `boards:read`, `pins:write`, `pins:read`), стабильный идентификатор аккаунта `id` из `GET /v5/user_account`, поддержка Continuous Refresh Tokens с ротацией на каждый refresh.
- **Загрузка медиа**: прямая отправка через `media_source: { source_type: "image_base64", content_type: "image/jpeg", data: "..." }` (без внешнего хостинга; опционально URL через R2 для очень крупных изображений).
- **Доски**: список досок загружается через `GET /v5/boards` и кэшируется локально в SQLite (с привязкой к `(profile_id, is_sandbox)` начиная с Подстадии 7.2); используется и в UI-селекторе, и в VLM-промпте для автоподбора подходящей доски.
- **Trial vs Standard Access**: в Settings и карточке статуса отображается пометка режима доступа, чтобы пользователь знал, создаются ли приватные sandbox-пины (Trial) или публичные (Standard).

### 5.4 Профили площадок (7.2) и будущий публичный OAuth (Стадия 8)
- **Идентичность и изоляция (Подстадия 7.2)**:
  - Каждый аккаунт представлен чистой моделью `PlatformProfile` со стабильным локальным `profileId`, проверенным `externalAccountId` (не `@username`), `authMode` (`manual` / `oauth`), `grantedScopes`, nullable `tokenExpiresAt`, `ConnectionStatus` и `credentialGeneration`.
  - Адаптеры (`PlatformPublisher`, `PlatformAnalyticsProvider`, `PinterestBoardCatalog`, `ServiceConnectionTester`) получают учётные данные через profile-aware резолвер; ручной ввод и будущий OAuth работают по одному контракту без пересоздания истории.
  - Цели публикаций и расписания замораживают `profileId`, `destinationId` и `isSandbox`; `Reconnect` сверяет `externalAccountId`; refresh-координаторы индексируются по `(profileId, generation, env)`, а поллинг Telegram `getUpdates` — по verified `botId`.
- **Публичный OAuth (Стадия 8, отдельный этап, Instagram отложен)**:
  - Системный браузер → площадка → серверный OAuth-брокер (**Cloudflare Workers + Durable Objects** или **собственный HTTPS-сервер**; `App Secret` строго на сервере, атомарная одноразовая сессия с TTL ~5 мин, pairing + `client_verifier`, без токенов в URL/логах и без опроса в простое) → Desktop.
  - Для Meta Unified Login SUAT — серверное шифрованное хранение SUAT + узкий API FinePost с короткоживущими device-токенами; для Pinterest — серверный exchange/refresh + прямая публикация с Desktop; локальные фото, VLM и черновики остаются 100% офлайн.

---

## 6. Стейт-машина публикации и частичный ретрай

Каждая публикация группы создаёт `PublishRun` с независимыми записями `PublishTarget` для каждой выбранной платформы:

```text
draft -> queued -> preparing_media -> staging -> publishing -> post_actions -> published
                                                                     \-> partial_failed (напр. TG коммент не ушёл)
       (любой шаг при ошибке) -------------------------------------> failed (код, безопасное описание, retryable)
```

- Кнопка **«Publish»** запускает выбранные площадки параллельно (после общего этапа подготовки медиа).
- Если, например, Telegram и Pinterest завершились `published`, а Instagram упал (`failed`) — `PublishRun` получает статус `partially_published`.
- Кнопка **«Retry failed»** повторно запускает **только** `failed` / `partial_failed` цели (сохраняя уже полученные `remote_post_id` успешных площадок), гарантируя отсутствие дублей.

---

## 7. Схема локального хранилища (`packages/storage`)

### SQLite (`finepost.sqlite`, локально в XDG data dir / AppData)
- `media_items` — `id`, `source_path`, `sha256`, `phash`, `width`, `height`, `captured_at`, `camera_model`, `lens_model`, `exif_summary_json`, `thumbnail_path`, `embedding_blob`, `embedding_model`, `imported_at`.
- `post_groups` — `id`, `title`, `is_manual_locked`, `cover_media_id`, `sort_order`, `context_hint`, `style_preset`, `tg_attach_originals`, `ig_aspect_mode` (`crop_4_5`/`crop_1_1`/`fit_white`/`fit_blur`), `strip_gps`, `include_exif_in_ai`, `created_at`, `updated_at`.
- `post_group_items` — `group_id`, `media_id`, `position`.
- `platform_drafts` — `group_id`, `platform` (`telegram`/`instagram`/`pinterest`), `enabled`, `caption`, `title` (Pinterest), `hashtags_json`, `board_id` (Pinterest), `pinterest_all_photos`, `updated_at`.
- `publish_runs` — `id`, `group_id`, `status`, `created_at`, `completed_at`.
- `publish_targets` — `id`, `run_id`, `platform`, `status`, `remote_post_id`, `remote_url`, `comment_status`, `error_code`, `error_message_safe`, `attempt_count`, `updated_at`.
- `published_media_hashes` — `sha256`, `phash`, `platform`, `published_at`, `remote_url` (для мгновенного предупреждения о дубликатах).
- `cached_boards` — `platform`, `board_id`, `name`, `description`, `privacy`, `synced_at`.
- `app_settings` — `key`, `value_json` (только несекретные настройки: тема Neutral/Dynamic, Dark/Light, URL Ollama, выбранная VLM-модель, порог группировки, дефолты EXIF).

### Подписанные обновления Desktop

`SqliteWorkspaceRepository` реализует отдельный контракт `AppUpdateRepository`. Ключи `autoCheckUpdates`, `notifyUpdates` и `appUpdateState` в `app_settings` исключены из загрузки и перезаписи снимков `AppSettings`. Запись `AppUpdateRecord` хранит время проверки, скрытую сборку, максимальную известную сборку и состояние подтверждения установки. SQLite проверяет монотонность `maxSeenBuild` в транзакции. Повреждённая запись сбрасывается, нижнюю границу при проверке задаёт запущенная сборка.

В `main.dart` включена однократная проверка при запуске с интервалом более суток. `AppUpdateController` использует `AppUpdateService` для проверки подписанного манифеста и загрузки. Установка выполняется по команде пользователя. Перед заменой файлов `AppUpdateGuard` повторно проверяет занятость, блокирует новые задачи, приостанавливает очередь, дожидается сохранения данных и закрывает SQLite. При сбое запуска установщика база открывается повторно до очистки `pendingBuild`. После успешной передачи управления следующий запуск подтверждает сборку или сообщает об откате.

Клиент проверяет Ed25519 над префиксом `finepost-app-update-v1`, нулевым байтом и исходными байтами payload до разбора JSON. Ссылка на описание должна вести на страницу тега этой версии в GitHub Releases. Для распаковки используется проверенная копия архива в каталоге подготовки. Для Linux и Windows Portable упаковщик добавляет `install-files.json`. Перед заменой каталога и удалением резервной копии проверяется состав файлов. Если список отсутствует или обнаружены посторонние файлы, автоматическая замена отключается. Установщик Inno Setup использует собственный маркер и заменяет файлы пакета без предварительной очистки по маске. На macOS заменяется только пакет приложения при наличии прав на запись.

### Хранилище секретов (`SecretVault`)
- Основное хранилище: OS Keyring (`libsecret` / Secret Service на Linux, Credential Manager на Windows, Keychain на macOS).
- Fallback (если keyring недоступен): локальный зашифрованный файл `vault.enc` (`0600`, AEAD AES-256-GCM).
- Профильное пространство ключей (Подстадия 7.2): `v3.<provider>.<profileId>.<field>` (строго `[a-z0-9._-]+`, совместимо со всеми тремя OS Keyring, с контролем лимита Windows Credential Manager 2 560 байт / 1 280 UTF-16). Безопасная повторяемая миграция прежних глобальных ключей удаляет старый ключ только после read-back верификации и коммита в SQLite.
- Расширение SQLite до `user_version = 3` (Подстадия 7.2): таблицы `platform_profiles`, `scheduled_posts`, `schedule_targets`; привязка `profile_id` в `platform_drafts`, `publish_targets`, `publish_snapshots`, `published_media_hashes` и пересборка `cached_boards` с `PK(platform, profile_id, is_sandbox, board_id)`.
- Ни один токен не попадает в SQLite, историю, снапшоты, ошибки и логи.

---

## 8. Тема Material 3 / Neutral Canvas vs Dynamic Material You

В `packages/design_system`:
- `ThemeCanvasMode.neutral` — нейтральная ахроматическая шкала `surface` / `surfaceContainer*` (chroma ≈ 0) для точной оценки цвета, экспозиции и баланса белого фотографий; акцентные кнопки и индикаторы используют сдержанный M3 `primary`.
- `ThemeCanvasMode.dynamic` — M3 `ColorScheme.fromImageProvider` / `ColorScheme.fromSeed` от доминантного цвета активной фотогруппы (с плавным анимированным переходом через `AppMotion`, с соблюдением `disableAnimations`).
- Переключатель доступен в Settings (и быстрым тумблером в шапке/настройках по итогу выбора HTML-макета).

---

## 9. Подписочная система, квоты и `FinePost Cloud` (планируется на Этапе 9)

- **Граница Local-first / BYOK vs Paid Cloud**:
  - Всё, что выполняется локально на устройстве пользователя или со своими API-ключами (**BYOK**: локальный Ollama, OpenRouter, Custom OpenAI-compatible, личные ключи Telegram/Meta/Pinterest/R2/`cloudflared`), не зависит от подписки и работает полностью офлайн/автономно.
  - Монетизируется исключительно серверная инфраструктура (`FinePost Cloud`), разделяющая общий бэкенд со Стадией 8: **FinePost Cloud AI Proxy** (кредиты + top-up пакеты), **повышенные квоты Hosted OAuth + Hosted R2 Staging** (включая тяжёлые Видео/Reels), **расширенные лимиты Hosted OAuth-аккаунтов** и **Cloud Scheduler 24/7** поверх контракта `ScheduledPostRunner`.
- **Идемпотентный учёт квот и безопасность**:
  - Все лимиты проверяются и списываются строго на сервере (клиентские проверки служат только для подсказок UI).
  - Каждый запрос на генерацию ИИ или Hosted-публикацию несёт детерминированный `idempotency_key` (привязанный к `publish_run` / `target` или `generation_id`), поэтому повторная отправка `Retry failed` после сетевого сбоя **никогда не списывает квоту повторно**.
  - Секреты провайдеров (ключи OpenRouter/VLM, App Secret, R2 credentials, ключи биллинг-вебхуков) хранятся строго на сервере; desktop-клиент использует только короткоживущий device/account токен в `SecretVault`.
- **Ресурсы и UX**:
  - Клиент кэширует подписанный снимок прав и остатков квот (`SubscriptionEntitlement` / `QuotaSnapshot`) локально и обновляет его только по событиям (запуск приложения, публикация, генерация, ручное обновление) — **0% idle CPU**, без фонового поллинга.
  - Для пользователей в режиме Local / BYOK интерфейс не показывает навязчивых баннеров и пейволлов; при исчерпании облачной квоты (`402`) предлагается либо докупить кредиты/обновить план, либо в один клик переключиться на Local/BYOK.
