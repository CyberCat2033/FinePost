# Настройка API-ключей и сервисов — FinePost

Пошаговая памятка, что именно понадобится подготовить для подключения **Telegram**, **Instagram**, **Cloudflare R2** (или `cloudflared`), **Pinterest** и локального ИИ (**Ollama**).

> **Безопасность**: все ключи и токены вводятся **только в настройках приложения FinePost** (сохраняются в системном Keyring / зашифрованном локальном хранилище). Никогда не добавляй их в Git, `.env` внутри репозитория или логи.

---

## 1. Telegram (канал + оригиналы фото в комментариях)

**Время настройки**: ~3 минуты.

1. **Создай бота**:
   - Открой `@BotFather` в Telegram → отправь `/newbot`.
   - Задай имя и `@username` бота → скопируй **Bot Token** (`123456789:AAH...`).
2. **Добавь бота в канал**:
   - Открой свой Telegram-канал → **Manage Channel → Administrators → Add Administrator**.
   - Выбери своего бота и выдай права: **Post Messages**, **Edit Messages**, **Delete Messages**.
   - Запиши `@username` канала (для публичного) или числовой ID вида `-100xxxxxxxxxx` (для приватного).
3. **Настрой привязанную группу обсуждений (нужно для оригиналов в комментариях)**:
   - В настройках канала открой **Discussion** и привяжи группу (или создай новую).
   - Добавь **того же самого бота** администратором в эту **группу обсуждений** (права на отправку сообщений; статус администратора автоматически даёт боту видеть авто-форварды из канала даже при стандартном privacy mode).
   - ID группы обсуждений искать вручную не обязательно: FinePost на этапе проверки соединения сам вызовет `getChat` для канала и автоматически подхватит `linked_chat_id`.
4. **Ограничение Telegram Bot API**:
   - Стандартный облачный Bot API ограничивает отправку документа до **50 МБ на один файл**. FinePost заранее проверит размеры исходников и предупредит до публикации, если какой-то RAW/PNG/JXL превышает 50 МБ.

**Что понадобится ввести в FinePost**:
- `Bot Token`
- `Channel @username` или `Channel ID`

---

## 2. Instagram

В обоих режимах нужен профессиональный аккаунт **Creator** или **Business**. Переключиться можно в Instagram через **Settings → Account type and tools → Switch to professional account**. В FinePost открой **Settings → Connected Platforms → Instagram** и выбери режим, соответствующий токену. FinePost не определяет его по префиксу. При смене режима сохрани токен для нового режима и проверь ID.

### 2.1 Instagram API (Unified Login · Facebook Login for Business · System-User Access Token)

1. В [Meta for Developers](https://developers.facebook.com/) выбери приложение с **Instagram API (Unified Login)** и **Facebook Login for Business**. В настройках бизнес-портфолио Meta проверь, что нужный профессиональный аккаунт Instagram и связанная с ним страница Facebook доступны в этом портфолио.
2. В **Business Settings → Users → System users** создай или выбери системного пользователя. Назначь ему приложение и доступ к нужным ресурсам, включая аккаунт Instagram. Нажми **Generate new token**, выбери приложение и **Expiration: Never**.
3. Выдай только `instagram_basic` для чтения профиля, `instagram_content_publish` для публикации и `instagram_manage_insights` для статистики. Права на рекламу, личные сообщения и управление комментариями не нужны.
4. В **Business Settings → Accounts → Instagram accounts** выбери профиль по имени и скопируй числовой **Instagram Professional Account ID**. Если ID не отображается, проверь поле `instagram_business_account.id` связанной страницы через `GET /{page-id}?fields=instagram_business_account{id,username}` с уже имеющимся доступом к странице. Не подставляй ID страницы или системного пользователя. На `graph.facebook.com` запрос `/me` с этим токеном возвращает системного пользователя.
5. В FinePost выбери **Unified Login (SUAT)**, введи **Instagram account ID**, сохрани **System-User Access Token** и нажми **Test connection**. FinePost запрашивает `GET https://graph.facebook.com/v22.0/{ig-user-id}?fields=id,username` и сверяет возвращённый ID с введённым. Убедись, что показан нужный `@username`. При несовпадении проверь выбранный ресурс и права пользователя.

**App Secret** в FinePost не требуется. Токен со сроком **Never** не истекает автоматически, и FinePost не вызывает `/refresh_access_token`. Токен можно отозвать. При отзыве выпусти новый токен, сохрани его и повтори проверку.

### 2.2 Legacy: Instagram API with Instagram Login

Этот режим остаётся выбранным по умолчанию для совместимости. Привязка Facebook Page не требуется.

1. В [Meta for Developers](https://developers.facebook.com/) выбери **Instagram API with Instagram Login**. Для тестирования добавь свой `@username` через **App Roles → Roles → Add People → Instagram Tester**.
2. В Instagram прими приглашение через **Settings → Website permissions → Apps and websites → Tester Invites**.
3. В **Instagram → API setup with Instagram login** получи долгосрочный токен для своего профиля с правами `instagram_business_basic` и `instagram_business_content_publish`. Для статистики нужен также `instagram_business_manage_insights`.
4. В FinePost выбери **Instagram Login**, сохрани **Long-lived access token** и нажми **Test connection**. FinePost получит ID профиля через `GET https://graph.instagram.com/v22.0/me?fields=id,username` и заполнит **Instagram user ID**. Токен действует 60 дней.

Когда до истечения срока остаётся 7 дней или меньше, FinePost автоматически обновляет токен через `/refresh_access_token` при публикации или обновлении статистики (**Refresh stats**). В простое и при проверке **Test connection** токен не обновляется. Если приложение простаивало все 60 дней и токен истёк, сгенерируй новый токен и сохрани его в настройках.

---

## 3. Временный хостинг фото для Instagram (`MediaStagingProvider`)

Instagram API не принимает бинарный файл напрямую — ему нужен временный публичный `https://` URL, с которого серверы Meta заберут картинку на ~5–15 секунд.

### Вариант 3.1 (Основной, рекомендуемый): Cloudflare R2
Бесплатный лимит Cloudflare R2 с запасом покрывает личный автопостинг (10 ГБ хранения, 1 млн операций записи, 10 млн чтения в месяц, бесплатный исходящий трафик).

1. Зарегистрируйся / войди на <https://dash.cloudflare.com/> → в меню слева выбери **R2 Object Storage**.
2. Нажми **Create bucket** → назови, например, `finepost-staging`.
3. Открой созданный бакет → вкладка **Settings**:
   - В разделе **Public Access** включи **R2.dev subdomain** (получишь публичный адрес вида `https://pub-xxxxxxxx.r2.dev`) либо привяжи свой поддомен.
   - В разделе **Object lifecycle rules** добавь правило безопасности: префикс `staging/` → **Delete objects after 1 day** (FinePost и так удаляет каждый файл сразу в `finally` после публикации, но правило гарантирует чистоту бакета даже при внезапном выключении ПК).
4. Вернись в обзор R2 → **Manage R2 API Tokens → Create API Token**:
   - Permissions: **Object Read & Write**.
   - Specify bucket(s): **Apply to specific buckets only → `finepost-staging`**.
   - Создай токен и скопируй (показывается один раз!):
     - `Account ID` (для S3 Endpoint `https://<ACCOUNT_ID>.r2.cloudflarestorage.com`)
     - `Access Key ID`
     - `Secret Access Key`
     - `Bucket Name` (`finepost-staging`)
     - `Public Base URL` (`https://pub-xxxxxxxx.r2.dev`)

### Вариант 3.2 (Опциональный фаллбек): `cloudflared` Quick Tunnel
Не требует аккаунта Cloudflare и вообще никаких облачных ключей — FinePost поднимает одноразовый локальный HTTP-сервер на время публикации и пробрасывает его через `cloudflared`.

- На Arch Linux: установить пакет `cloudflared` (позже сделаем через Polkit при желании или вручную).
- На Windows / macOS: скачать бинарник `cloudflared` с GitHub Releases и указать путь в Settings.
- Минусы по сравнению с R2: дольше старт на 2–4 секунды и зависимость от доступности TryCloudflare в текущей сети.

---

## 4. Pinterest API v5

**Время настройки**: ~10 минут + короткое видео для вывода пинов из песочницы (Trial → Standard).

1. **Бизнес-аккаунт (бесплатно)**:
   - Войди в Pinterest → **Settings → Account management → Convert to a business account** (можно вернуть обратно в любой момент).
2. **Создай приложение разработчика**:
   - Перейди на <https://developers.pinterest.com/> → **My Apps → Connect app**.
   - Заполни название (например, `FinePost Personal`), цель использования (персональная публикация собственных фотографий на свои доски).
   - В настройках приложения добавь Redirect URI:
     `http://127.0.0.1:48123/oauth/pinterest/callback`
   - Скопируй **App ID** и **App Secret**.
   - Нужные scopes (FinePost запросит их сам при OAuth-входе): `boards:read`, `pins:read`, `pins:write`.
3. **Важный нюанс: Trial Access → Standard Access**:
   - Сразу после создания приложение получает **Trial Access**: API полностью работает, но созданные пины видны **только тебе** (песочница).
   - Чтобы публиковать обычные публичные пины, на странице приложения нажми **Request Standard Access**. Pinterest попросит короткое видео экрана (30–60 секунд), где показан вход через OAuth и создание пина в приложении — мы легко запишем его сразу после реализации Стадии 5!

**Что понадобится ввести в FinePost**:
- `Pinterest App ID`
- `Pinterest App Secret`
- *(Токены и список досок загрузятся автоматически после нажатия «Connect Pinterest».)*

---

## 5. Локальный ИИ (Ollama — подписи, хештеги и подбор доски)

FinePost общается с локальным ИИ по стандартному OpenAI-совместимому API (`/v1/chat/completions`), поэтому по умолчанию используется **Ollama** (`http://127.0.0.1:11434/v1`), но можно указать и URL любого совместимого сервера (например, `llama-server` с Vulkan).

Рекомендуемые компактные VLM-модели:
- **Для Legion (RTX 3060 6 ГБ)** и комфортного баланса качества/скорости:
  - `ollama pull gemma4:e4b` *(или `qwen3-vl:4b`)*
- **Для AMD Cezanne ноутбука (iGPU / CPU)** — ещё быстрее и легче по памяти:
  - `ollama pull gemma4:e2b` *(или `qwen3-vl:2b`)*

> **Автогруппировка фото** не зависит от Ollama: для неё используется локальная квантованная модель **SigLIP ONNX (~90–150 МБ)** на CPU, которую FinePost скачает в локальный кэш один раз на Стадии 2.
