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

## 2. Instagram (Instagram API with Instagram Login — без Facebook Page)

**Время настройки**: ~10–15 минут. Для личного использования **App Review не требуется** (работает в режиме Development с ролью Tester).

1. **Переведи аккаунт Instagram в профессиональный (бесплатно)**:
   - В приложении Instagram: **Settings → Account type and tools → Switch to professional account** (выбери **Creator** или **Business**). Привязывать Facebook Page **не нужно**.
2. **Создай приложение в Meta for Developers**:
   - Перейди на <https://developers.facebook.com/> → **My Apps → Create App**.
   - Выбери тип/сценарий с **Instagram** (**Instagram API with Instagram Login**).
3. **Добавь свой аккаунт как Tester**:
   - В панели приложения открой **App Roles → Roles → Add People → Instagram Tester**, введи свой `@username` в Instagram.
   - Открой Instagram в браузере или приложении: **Settings → Website permissions → Apps and websites → Tester Invites** → нажми **Accept**.
4. **Настрой права и получи токен**:
   - В меню продукта **Instagram → API setup with Instagram login** сгенерируй токен для добавленного аккаунта (права: `instagram_business_basic`, `instagram_business_content_publish`).
   - Также скопируй **Instagram App ID** и **Instagram App Secret** (если захочешь авторизацию напрямую через OAuth в FinePost).
   - Токен живёт **60 дней**, FinePost автоматически обновляет его через `/refresh_access_token` до истечения срока.

**Что понадобится ввести в FinePost**:
- `Instagram User ID` (подхватывается автоматически по токену)
- `Long-Lived Access Token` (или OAuth App ID + Secret)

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
