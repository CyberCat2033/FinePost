# Статус проекта — FinePost

Хронологический журнал завершения стадий (новые записи сверху).

---

## 2026-12-27 — Упаковка в каталоге с альтернативным именем

**Сделано.** Перед созданием дерева пакета путь временного каталога приводится к полному физическому пути. Сравнение границ каталога и запрет ссылок в portable-сборках сохранены.

**Проверено.** В Actions на b62a897 пройдены тесты приложения на трёх ОС и сборки Windows и macOS до одинаковой ошибки проверки пути при упаковке. Локально воспроизведена ошибка `Unsafe install-kind path` через альтернативный путь к временной папке. После исправления все 15 тестов упаковщика прошли, включая проверку неизменности файла за пределами сборки.

**Не проверено.** Выпуск с новой версией упаковщика и установка на реальные машины.

**Риски.** Для Windows и macOS локальная проверка использует тестовые файлы. Нативные проверки выполняют раннеры GitHub Actions.

**Следующий шаг.** Проверить архивы, установщик и подписанный манифест по тегу v0.1.0.

---

## 2026-12-27 — Проверки Windows после успешной сборки Rust

**Сделано.** Тест отмены дожидается вызова importBatch после сканирования файлов. Для мелких подсказок Settings выбрано начертание Medium с прежней ролью цвета. Порог контраста остался прежним.

**Проверено.** В Actions пройдены Rust и тесты пакетов Windows, сборка Linux. На Linux локально прошли тесты studio_view_model и 15 тестов доступности, форматирование, Flutter analyze и проверка workspace.

**Не проверено.** Итоговая матрица после изменения начертания, установка пакетов и публикация в соцсети.

**Риски.** Растрирование шрифта зависит от платформы. Предварительный запуск Release остановлен до подписания.

**Следующий шаг.** Проверить матрицу исправленного тега v0.1.0 и опубликованные файлы.

---

## 2026-12-27 — Подпись первого выпуска v0.1.0

**Сделано.** Перед первой публикацией пакетов заменены оба открытых ключа обновлений. Основной ключ подписи настроен в окружении GitHub Actions `release` для тегов `v*.*.*`. Резервный ключ хранится отдельно от репозитория и GitHub. Исправление для Windows включено в заметки v0.1.0.

**Проверено.** Обе пары Ed25519 соответствуют доверенным ключам клиента. Пройдены 13 тестов манифеста, форматирование, Flutter analyze, проверки workspace и контракта обновлений. Старый тег указывает на 4e8f35c, GitHub Release ещё не создавался. Ссылки на основную политику доступны без авторизации.

**Не проверено.** Публикация подписанных пакетов и обновление реальных установок.

**Риски.** Ранние самостоятельные сборки с прежними ключами потребуют ручного перехода. Резервный ключ следует перенести в защищённое автономное хранилище.

**Следующий шаг.** Сверить перенесённый тег, результаты Actions, подпись манифеста и контрольные суммы четырёх пакетов.

---

## 2026-12-27 — Страница проекта и политика для Pinterest

**Сделано.** Обновлены политика FinePost Desktop и обе версии README. В API-гайде описаны ручное подключение Pinterest по токену, выбор среды и передача списка досок при генерации текста.

**Проверено.** Сведения о хранении, удалении аккаунта, временных ссылках и запросах к ИИ сверены с реализацией. Основной репозиторий открыт для чтения.

**Не проверено.** Настройки приложения и статус заявки в Pinterest Developers. Реальные публикации не выполнялись.

**Риски.** В заявке могут остаться ссылки на FinePost-public. Старые адреса должны оставаться доступными.

**Следующий шаг.** Сверить Website и Privacy Policy в Pinterest Developers со ссылками из раздела 4 руководства и только после сохранения проверить возможность архивирования прежнего репозитория.

---

## 2026-12-27 — Исправления после первого запуска CI

**Сделано.** Параллельные импорты одного фото используют первую готовую миниатюру без перезаписи открытого JPEG. Добавлен тест на восемь потоков. Тест туннеля дожидается регистрации обоих запросов до отмены одного. Desktop-тест проверяет запрос профиля Instagram при первой отправке и повторе.

**Проверено.** Локально на Linux прошли 32 теста Flutter (staging и stage5_publishing), форматирование, анализ Flutter, проверка workspace и контракта обновлений, Rust fmt, Clippy с запретом предупреждений и все 25 тестов Rust.

**Не проверено.** Повторная сборка на GitHub, подпись, установка и реальные публикации.

**Риски.** Ошибку замены файла на Windows нужно подтвердить на Windows runner. Первый тег v0.1.0 не содержит исправлений.

**Следующий шаг.** Проверить матрицу CI и пробную упаковку Release на main.

---

## 2026-12-27 — Подготовка v0.1.0

**Сделано.** Объединены истории Flutter/Rust и прототипа Go из `CyberCat2033/FinePost`. В старом коммите заменён адрес автора и коммитера на GitHub noreply. Сохранены исходники прототипа и его `PRIVACY.md`. В текущей версии прототипа убран вывод токена и реквизитов чата в лог. В обоих журналах изменений выделена версия 0.1.0.

**Проверено.** Версия и тег, извлечение английских и двуязычных заметок, генератор контракта обновлений, границы workspace, форматирование 183 Dart-файлов, 28 тестов Python. Gitleaks проверил обе истории, дополнительно проверены адреса авторов и метаданные изображений. Для прототипа прошли `go vet` и компиляция через `go test` (тестовых файлов нет). Изменения README и SVG в рабочем дереве оставлены за пределами релизного коммита.

**Не проверено.** Выпуск подписанных пакетов в GitHub Actions и обновление установленных приложений.

**Риски.** В списке секретов репозитория не найден `FINEPOST_UPDATE_SIGNING_KEY`, запрос к секретам окружения `release` вернул HTTP 404. Без настроенной подписи workflow не опубликует сборки. Политика прототипа описывает Go и требует пересмотра перед публичным распространением Desktop.

**Следующий шаг.** Проверить результат CI и подпись манифеста в окружении `release`.

---

## 2026-12-27 — Instagram BYOK до этапа 8 (`done` локально)

**Сделано.** Для личных и публичных сборок сохранён ручной ввод токена пользователя. Публичный Instagram OAuth отложен. Instagram Login сверяет ID из `/me` с сохранённым при Test connection и перед стейджингом или продолжением Reels. При несовпадении `ig_account_mismatch` блокирует отправку. StudioViewModel отклоняет несовпадающий ID до записи данных профиля. Unified Login продолжает проверять явный числовой ID без refresh. В [API-гайде](docs/API_SETUP.md) описаны оба способа подключения и проверка без публикации.

**Проверено.** Linux, `dart format`, `flutter analyze --no-pub` без замечаний, `python3 tool/check_workspace.py`. Точечно прошли **234/234** теста с локальными HTTP-серверами и имитацией внешних сервисов. В `packages/platforms` прошли 103 теста Instagram/Pinterest и один сквозной тест с частичным ретраем. В `apps/desktop` прошли 130 тестов настроек, подключения, мультиаккаунтов и истории.

**Не проверено.** Реальные токены и доступ к Meta, публикация, R2 и туннель, сборки Windows/macOS и второй ПК. Полный прогон workspace не выполнялся.

**Риски.** Для Instagram Login с сохранённым ID добавился один запрос чтения профиля при отправке. При недоступности Graph отправка останавливается до загрузки. Ошибочно сохранённый токен нужно заменить вручную. Test connection не проверяет разрешения на публикацию и статистику.

**Следующий шаг.** Проверить собственный профиль в Settings → Accounts & Channels → Instagram через Test connection. Для Pinterest OAuth и Hosted R2 остаётся выбрать инфраструктуру и согласовать политику конфиденциальности.

---

## 2026-12-27 — 7.5 — Унифицированный BYOK ИИ-клиент, Вариант B (`done`)

**Сделано.** Реализована клиентская подстадия **7.5** по [утверждённому Варианту B](design/stage7-5-ai-stage9-subscription-options.html) — унифицированная маршрутизация ИИ (`Local`, `OpenRouter` включая модели DeepSeek, `Custom OpenAI-compatible` и спокойная информационная вкладка `FinePost Cloud · Stage 9` без пейволлов и без отдельной плитки DeepSeek Direct).

- **`packages/domain` (`lib/src/ai_routing.dart`, `models.dart`, `contracts.dart`, `secret_sanitizer.dart`)**: добавлены `AiProviderPreset`, каталог `curatedOpenRouterModels`, `AiUsageMetrics`, `AiRoute` / `resolveAiRoute`, `normalizeAiOrigin`, `isLoopbackAiUrl`, `isCloudBackedLocalModel`, поля маршрутизации в `AppSettings`, коды `VlmErrorCode.{rateLimited, insufficientCredits, visionNotSupported}` и `VlmException.retryAfter`, `VlmGenerationResult.{usage, hybridSceneBrief}`, изолированные ключи `SecretKeys.{openRouterApiKey, customAiApiKey}` (`aiApiKeyFor`), `AiProviderConnectionTester` и санитизация ключей `sk-or-v1-*` / `sk-*`.
- **`packages/storage` (`lib/src/settings.dart`)**: обратно совместимое сохранение и валидация настроек ИИ в `app_settings` (обязательный HTTPS для не-loopback URL, привязка origin для Local/Custom, отклонение секретов и API-ключей в несекретных полях; схема SQLite остаётся `user_version = 6`, 15 таблиц).
- **`packages/ai_client`**: расширен `OpenAiCompatibleVlmClient` за прежним `VlmClient` и последовательной очередью `concurrency = 1` — заголовки OpenRouter (`HTTP-Referer`, `X-Title`), пропуск `/api/tags` на не-локальных пресетах, чтение `architecture.input_modalities` при discovery (безопасный дефолт text-only для неизвестных моделей), учёт `usage`, обработка `429` (`Retry-After`) и `402`, запрет plaintext HTTP на внешних адресах, явная проверка `allowExternalImages` и `supportsVision`, передача существующих черновиков в режиме Text / Rewrite, 2-шаговый гибридный пайплайн (`Local Vision` строго на loopback с запретом cloud-backed `:cloud`/`-cloud` моделей → text-only OpenRouter/Custom с 0 `image_url`), post-await проверка отмены до записи HTTP-тела и сохранение точного `model` ID без порчи санитайзером.
- **`apps/desktop`**: кликабельная пилюля маршрута ИИ в шапке Studio (`ai_route_pill`), выезжающий справа `AiInspectorDrawer` (`ui/studio/ai_inspector_drawer.dart`), общие контролы `ui/ai_engine_controls.dart`, привязка Vault-ключей Local/Custom к нормализованному origin (`state/studio_ai_credentials.dart`), отмена активной генерации при отключении EXIF, однократный диалог согласия перед отправкой сжатых `≤768 px` кадров без GPS на внешний хост, общий и поплощадочный выбор языков генерации (`This post` в Inspector и `Default for new posts` в Settings → `AI Engine`), информационная карточка Stage 9 Cloud без перезаписи рабочего провайдера, структурированные коды ошибок `Test connection` и полная EN/RU локализация.
- Независимое read-only ревью Codex (`gpt-6.3-astra --effort high`) выявило **2 P0, 9 P1 и 10 P2** (21 замечание). Все **21/21** замечание устранены с помощью `gpt-6.3-astra --effort xhigh` и покрыты регрессионными тестами.

**Проверено.** Автоматические проверки и тесты прошли **1058/1058**.

- `dart format --output=none --set-exit-if-changed apps packages` — 182 файла, 0 изменений.
- `flutter analyze --no-pub` — 0 замечаний.
- `python3 tool/check_workspace.py` — OK; `python3 -m unittest tool/test_check_workspace.py tool/test_package_release.py` — **26/26**.
- Полный прогон всех 8 Dart/Flutter-пакетов workspace — **1032/1032** (`domain` 165, `design_system` 25, `media_core` 35, `storage` 77, `ai_client` 59, `platforms` 244, `app_update` 67, `apps/desktop` 360).
- Linux — debug-сборка (`flutter build linux --debug --no-pub`) и запуск в изолированном `XDG_DATA_HOME`: 0 ошибок Dart/Flutter, `finepost.sqlite` (`user_version = 6`, 15 таблиц), **dGPU NVIDIA RTX 3060 (`0000:01:00.0`)**: `suspended → suspended → suspended` (0 пробуждений). Визуально проинспектированы отрендеренные скриншоты `AI & Cloud Inspector` и `Settings → AI Engine` (экран ноутбука был в DPMS sleep, поэтому снимки сняты headless-рендером Flutter без пробуждения дисплея).

**Не проверено.** Живые запросы к реальному OpenRouter API и сторонним Custom OpenAI-совместимым серверам, живой Ollama с реальными VLM-весами, системный keyring Linux/Windows/macOS в живой сессии, второй ПК (**AMD Cezanne** iGPU) и нативные сборки **Windows** / **macOS**.

**Риски.** Прежние незакреплённые за origin ключи Custom потребуют однократного повторного ввода при смене URL/origin (legacy Local ключ продолжает работать только для стандартного origin `http://127.0.0.1:11434`). В рабочем дереве также оставлены нетронутыми несвязанные правки `README*.md` и `docs/assets/*`, присутствовавшие до старта подстадии.

**Следующий шаг.** Согласовать открытые решения в [`DECISIONS.md`](DECISIONS.md) перед стартом **Этапа 8** (Публичный OAuth и Hosted R2 Staging) и **Этапа 9** (`FinePost Cloud` подписки).

---

## 2026-12-27 — 7.4 — Видео и Reels, Вариант B (`done`) — этап 7 завершён

**Сделано.** Все подстадии (7.1, 7.2a, 7.2b, 7.2c, 7.3 и 7.4) имеют статус `done`.

- По [утверждённому макету B](design/stage7-4-video-reels-options.html) реализованы `UnifiedVideoCard`, `VideoInspectorDrawer` (выбор кадра обложки по шкале времени с привязкой к `mediaId`, лента ключевых кадров VLM до 768 px с извлечением на CPU, безопасная зона Reels 9:16, предупреждение Telegram «50 MB» и переключатель перекодирования) и предпросмотр видео/Reels в `PlatformPreviewStage`. В Studio добавили клавишу `V`, подогнали ширину `NavigationRail` под Schedule и добавили 61+ ключ EN/RU.
- В Settings → Video & FFmpeg настраиваются пути к `ffmpeg` и `ffprobe`. Удаление метаданных видео включено независимо от настроек фото. Аппаратное кодирование по умолчанию выключено, поиск кодировщиков запускается кнопкой `Detect hardware encoders`.
- Добавлены импорт видео, проверка метаданных, подписи по ключевым кадрам, публикация в Telegram, Instagram Reels и Pinterest, миграции SQLite до v6 и восстановление после сбоя. См. [карту модулей](docs/PROJECT_MAP.md#3-структура-кода).
- Независимое ревью Codex без правок (`gpt-6.3-astra --effort high`) выявило 0 P0, 7 P1 и 7 P2. Все 14 замечаний устранены с помощью `gpt-6.3-astra --effort xhigh`, добавлены регрессионные тесты.

**Проверено.** Автоматические тесты прошли **986/986**.

- Rust (`native/media_core`) — `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, **24/24** теста.
- `dart format --output=none --set-exit-if-changed` — 173 файла, 0 изменений. `flutter analyze --no-pub` — 0 замечаний. `python3 tool/check_workspace.py` прошёл, тесты Python — **28/28**.
- Полный прогон Dart/Flutter — **934/934** (`domain` 151, `design_system` 25, `media_core` 35 с реальными локальными `/usr/bin/ffmpeg` и `/usr/bin/ffprobe`, `storage` 70, `ai_client` 23, `platforms` 244, `app_update` 67, `apps/desktop` 319). Проверено удаление метаданных при смене контейнера и перекодировании.
- Linux — debug-сборка и запуск приложения. Подтверждены `user_version = 6`, 15 таблиц и новые столбцы. Ошибок Dart/Flutter при запуске нет, скриншот окна просмотрен.

**Не проверено.** Реальные публикации в Telegram, Instagram и Pinterest, загрузка в R2, аппаратное кодирование NVENC/VAAPI на физическом оборудовании, работа на AMD Cezanne с iGPU, сборки Windows/macOS и сохранение спящего состояния dGPU при холодном запуске.

**Риски.** Локальный коммит desktop-изменений 7.2c/7.3/7.4 отложен до решения владельца о параллельных незакоммиченных правках `app_update` в общих файлах.

**Следующий шаг.** Согласовать коммит вместе с `app_update` или после него, затем перейти к планированию этапа 8 (Public OAuth & Hosted Staging). Ожидаются решения владельца в [DECISIONS.md](DECISIONS.md).

---

## 2026-12-27 — Подстадия 7.3 — Автоотбор, водяные знаки и мультиязычные подписи (`done`)

**Сделано.** Реализован утверждённый [Вариант B](design/stage7-3-media-multilang-options.html).

- В Studio добавлены `CurationRibbon`, `MediaToolsDrawer` с Review Culls (`R`) и Watermark Studio (`W`), живой `WatermarkOverlay` на `PlatformPreviewStage` и `CaptionLanguagePills`. В Settings появилась карточка Media Tools & Caption Languages. Добавлено 60+ ключей EN/RU.
- Rust `native/media_core` оценивает резкость по лапласиану на CPU (0–100) без новых Cargo-зависимостей и GPU-библиотек. После кропа и ресайза, до кодирования JPEG, наносится PNG или текст (ASCII и кириллица). Бюджет RGBA для логотипа — 64 МиБ. Без подтверждения `watermark_applied` экспорт со знаком отклоняется, в том числе со старой нативной библиотекой.
- В `domain` добавлены `WatermarkConfig`, `PlatformLanguageConfig`, `CaptionVariant` и `PublishJob.hadMediaBeforeCulling`. Отдельный от исторического `DuplicateDetector` отборщик `BurstCuller` сохраняет хотя бы один лучший кадр серии и не удаляет файлы с диска.
- В `PublishedPostSnapshot` добавлены `watermark`, `watermarkLogoSha256`, `coverMediaId`, `hasCorruptWatermark`. В `storage` реализованы идемпотентная миграция SQLite с v1–v4 на v5 и карантин повреждённых записей расписания.
- `ai_client` формирует запросы к VLM и разбирает ответы последовательно (`concurrency = 1`). Для каждой площадки независимо от языка интерфейса можно выбрать один язык или EN+RU с проверкой обеих частей ответа. `platforms` контролирует нанесение знака. Оригиналы Telegram по умолчанию остаются без него (`applyToTelegramOriginals = false`). Для расписания и повторных отправок из History используются приватные копии логотипов с проверкой SHA-256.
- Независимое ревью Codex в режиме только чтения (`gpt-6.3-astra --effort high`) выявило 0 P0, 5 P1 и 10 P2. Все 15 замечаний исправлены и покрыты регрессионными тестами.

**Проверено.**
- Rust — `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test` (24/24), `cargo build --release`.
- `dart format --output=none --set-exit-if-changed` (163 файла, 0 изменений), `flutter analyze --no-pub` (0 замечаний), `python3 tool/check_workspace.py`, тесты Python (28/28).
- Полный прогон Dart/Flutter — **824/824** (`domain` 133, `design_system` 25, `media_core` 23, `storage` 64, `ai_client` 20, `platforms` 195, `app_update` 67, `apps/desktop` 297).
- Linux — debug-сборка и живой запуск. Подтверждены `user_version = 5`, 15 таблиц и 7 новых столбцов. Ошибок Dart/Flutter при запуске нет, скриншот окна просмотрен.

**Не проверено.** Реальные публикации в Telegram, Instagram и Pinterest, загрузка в R2, AMD Cezanne с iGPU, сборки Windows/macOS и сохранение спящего состояния dGPU (при запуске наблюдалось `active → active`).

**Риски.** Локальный коммит 7.3 вместе с desktop-файлами 7.2c отложен до согласования параллельных правок `app_update` в общих файлах рабочего дерева.

**Следующий шаг.** 7.4 — Видео и Reels (утверждён Вариант B).

---

## 2026-12-27 — Аудит подписанных обновлений Desktop

**Сделано.** Ограничены ссылки на страницы релизов, изолирована запись докачки и проверена копия архива перед распаковкой. Добавлены ограничения ZIP32, проверка родительских каталогов и учёт неявно созданных каталогов. В Linux и Windows Portable список файлов пакета защищает посторонние файлы при замене и очистке `.old`. Убрано удаление по маске в Inno Setup. Исправлены откат при отказе запуска и завершение операций после закрытия контроллера.

**Проверено.** На Linux прошли генератор с `--check`, проверка workspace, проверка версии, 28 тестов Python, форматирование 18 Dart-файлов и `flutter analyze --no-pub`. В полном наборе domain прошло 128 тестов, app_update — 67, storage — 63, в `app_update_ui_test.dart` — 31. Flutter запущен напрямую из-за ограничений `unshare`. Проверены YAML двух workflows и синтаксис 25 блоков Bash. Цепочка `keygen → build → sign → verify → release-notes` прошла с временным ключом, четырьмя тестовыми файлами и датированными разделами EN/RU. Временный каталог удалён. Существующая сборка Linux упакована и проверена с `ldd`, `fp_version`, распаковкой Dart и проверкой режима установки с реальным UID.

**Не проверено.** Публикация и загрузка через живой GitHub, запуск GitHub Actions, компиляция Inno Setup, исполнение PowerShell, замена установленной программы, реальный перезапуск и системный браузер на трёх ОС, второй компьютер и измерение CPU. Тесты сети используют транспорт в памяти, запуск процессов установки подменён.

**Риски.** Результат запуска процесса не гарантирует готовность приложения. Удаление резервной копии требует совпадения сборки с журналом. Права и песочница macOS могут ограничить установку. Для реального релиза пока отсутствуют датированные разделы в обоих журналах изменений.

**Следующий шаг.** Проверить обновление и аварийный откат в изолированных установках всех четырёх форматов.

---

## 2026-12-27 — Подписанные обновления Desktop, фаза 2

**Сделано.** Вариант A подключён к `AppUpdateService`. В Settings доступны проверка, переключатели и диалог изменений EN/RU. В остальных разделах баннер можно скрыть для конкретной сборки. Обновления используют существующую таблицу `app_settings` без изменения версии схемы. Сохранение обычных настроек не затрагивает три ключа обновлений. Перед установкой проверяются импорт, генерация, все группы публикаций и очередь расписания. На сохранение и закрытие выделено 10 секунд. При неудачной передаче управления установщику восстанавливаются SQLite и очередь.

**Проверено.** На Linux прошли `flutter gen-l10n`, `flutter pub get --offline`, проверка форматирования 20 Dart-файлов, `flutter analyze --no-pub` без замечаний, `python3 tool/check_workspace.py`, `python3 tool/generate_app_update.py --check` и `git diff --check`. В целевых наборах прошло 327 тестов без повторного подсчёта перезапусков.

- Desktop — 86/86 в `app_update_ui_test.dart`, `persistence_and_settings_test.dart`, `studio_shell_test.dart`. Ещё 139/139 в наборах 7.2c, History, трёх наборах мультиаккаунтов, StudioViewModel и доступности.
- Domain — 27/27 для обновлений и планирования. Storage — 46/46 для ключей обновлений и SQLite. App update — 29/29 для установщиков и загрузок через транспорт в памяти.
- Визуально проверены снимки Flutter widget-тестов. При 900×700, масштабе 2× и отключённых анимациях проверены обе темы и оба режима холста. Прямой запуск Flutter использовался после отказа в записи кэша SDK при запуске через `unshare`. Клиенты обновлений в тестах подменены.

**Не проверено.** Живой GitHub, системный браузер, установка поверх реальной сборки и фактический перезапуск Linux, Windows и macOS, второе устройство и измерение CPU в простое. Полный прогон workspace не выполнялся.

**Риски.** Повреждение JSON состояния приводит к потере истории проверок. Минимальной допустимой сборкой остаётся установленная. Возможность замены файлов зависит от прав, маркера пакета и расположения пользовательских данных.

**Следующий шаг.** Проверить подписанные пакеты на изолированных установках всех четырёх форматов, включая неудачный запуск и подтверждение новой сборки.

---

## Подстадия 7.2c — Отложенный постинг (Вариант B, Calendar Queue и баннер `Missed`) (`done`, ожидает финального коммита)

**Дата**: 2026-12-26

### Сделано
- **`packages/domain`, `packages/storage` (SQLite `v4`, 15 таблиц) и `packages/design_system`** (базовый коммит `7558212` + фиксы ревью в рабочем дереве):
  - добавлены `ScheduledPostStatus`, `ScheduledPost` (с нормализацией UTC, frozen `PublishedPostSnapshot`, `boardId`, `standardAccess`, `skipOversizedTelegramOriginals`), расширяемый контракт `ScheduledPostRunner`, `SchedulePlanner` (`reconcileOnStartup` со сверкой `linkedRunsByScheduleId`, `nextDuePost`, `delayUntilNext`, `forLocalDay`, `validate`) и `PublishRun.scheduleId`;
  - реализована SQLite-схема `user_version = 4` (таблица `scheduled_posts` с индексом `(status, scheduled_at_utc)`, полная валидация всех 13 колонок при миграции `v1/v2/v3 -> v4`, атомарный `claimScheduledPost` с дедлайн- и grace-проверкой, условный `updateScheduledPostIfUnchanged`, `findLatestPublishRunByScheduleId`, изоляция битых строк очереди без поломки остальных); сужены регулярные выражения `SecretSanitizer` (исключены ложные срабатывания на `/botanical/` и `Basic photography`);
  - добавлен переиспользуемый M3-виджет `FpMiniCalendar` (клавиатура + мышь, бейджи запланированных/пропущенных, `2.0×`, `disableAnimations`).
- **`apps/desktop` (Вариант B из `design/stage72-profiles-schedule-options.html`)**:
  - выделен `ScheduleController` (`schedule_controller.dart`) + `LocalTimerScheduledPostRunner` (строго 1 одноразовый `Timer` до ближайшего дедлайна с 24ч-ограничением и полной отменой при пустой очереди = 0% idle CPU, внутрипроцессная + файловая блокировка владения, wake-проверка просроченного таймера в `missed`, сверка крашей с `publish_runs.schedule_id`, приватная копия файлов `0700`/`0600` с проверкой SHA-256 перед отправкой и очисткой в `finally`, заморозка `stripGps` и `skipOversizedTelegramOriginals`, ретрай частичных сбоев запланированных постов из History);
  - добавлены `SchedulePage` (приоритетный баннер `Missed` с `Publish now` / `Reschedule` / `Cancel`, `FpMiniCalendar`, фильтры, хронологическая Agenda Timeline с замороженными чипами аккаунтов/каналов и `Open in History`), `SchedulePostDialog` (быстрые слоты, календарь/время, предпросмотр замороженных целей), кнопка `Schedule` в Studio, пункт `Schedule` в `NavigationRail` с бейджем, хоткеи и полная EN/RU локализация.
- Проведено независимое read-only ревью `gpt-6.3-astra --effort high`: устранены и покрыты регрессионными тестами все **5 P1 и 6 P2** замечаний (0 P0).
- Подготовлены автономные интерактивные HTML-макеты для следующих подстадий: [`design/stage7-3-media-multilang-options.html`](design/stage7-3-media-multilang-options.html) (7.3) и [`design/stage7-4-video-reels-options.html`](design/stage7-4-video-reels-options.html) (7.4).

### Проверено
- `dart format --output=none --set-exit-if-changed apps packages` — 0 расхождений.
- `flutter analyze --no-pub` по всему workspace — 0 замечаний.
- `python3 tool/check_workspace.py` — 0 нарушений; `python3 -m unittest tool/test_check_workspace.py tool/test_package_release.py` — **20/20 passed**.
- Единый полный прогон 7 пакетов (`stage72c_full_suite.log` + повторный прогон `studio_view_model_test.dart`, где 1 тест словил микротаск-флейк `Duration.zero` под нагрузкой и прошёл 9/9) — **664/664 passed** (`domain` 108, `design_system` 25, `media_core` 18, `storage` 57, `ai_client` 14, `platforms` 170, `apps/desktop` 272, включая 25 тестов расписания).
- Сборка `flutter build linux --debug --no-pub` и живой запуск в изолированном `XDG_DATA_HOME`: 0 runtime-ошибок, создана БД `finepost.sqlite` (`user_version = 4`, **15 таблиц**). (dGPU была `active -> active`.)

### Не проверено
- Живые внешние API (Telegram, Instagram SUAT/Login, R2, `cloudflared`, Pinterest), реальное измерение idle CPU вне детерминированных таймер-тестов, второй ПК (AMD Cezanne) и нативные сборки Windows/macOS.

### Следующий шаг
- Синхронизировать финальный коммит **7.2c** с параллельными правками `app_update` в общем рабочем дереве, зафиксировать выбранные владельцем варианты по HTML-макетам **7.3** и **7.4** в `DECISIONS.md` и запустить их реализацию на `gpt-6.3-astra`.

---

## Подстадия 7.2b — Мультиаккаунты, каналы Telegram и быстрые пресеты (`feat/multi-accounts` → `main`, `done`)

**Дата**: 2026-12-26

### Сделано в исходной ветке
- **Интерактивный HTML-макет и фиксация решений**:
  - создан автономный интерактивный макет [`design/stage7-accounts-options.html`](design/stage7-accounts-options.html) (Варианты A, B, C; Dark/Light, Neutral/Dynamic Canvas, демонстрация переключения пресетов, TG-каналов, досок Pinterest, дубликатов по каналу и Settings);
  - владельцем утверждён **Вариант A (`Compact Routing Strip + Top-Bar Preset Pill`)** и зафиксирован в [`DECISIONS.md`](DECISIONS.md) (независимые аккаунты на площадку без дублирования токенов + вложенные TG-каналы под ботом + быстрые пресеты + per-post привязка + общий R2/`cloudflared` + дубликаты с учётом канала/аккаунта).
- **Чистый Dart-слой (`packages/domain`)**:
  - добавлены сущности `PlatformAccount`, `TelegramChannel`, `AccountPreset` и `PublishTargetBinding`;
  - расширены `PlatformDraft` (`accountId`, `telegramChannelId`), `PinterestBoard` (`accountId`), `AppSettings` (`activePresetId`), `PublishTargetState` (`accountId`, `destinationId`, `destinationLabel`, иммутабельные снапшоты `destinationAddress`, `boardId`, `standardAccess`), `PlatformPublishResult` / `PublishProgressCallback` (`destinationId`), `PinterestBoardCatalog.listBoards({accountId})` и `WorkspaceRepository`;
  - добавлены per-account построители ключей `SecretKeys.*For(accountId)` с валидацией ID и `SecretKeys.isSecretKey`;
  - расширен `DuplicateDetector` (`DuplicateScope`: `sameDestination` / `otherDestination` / `workspace`, `TargetDestinationRef`), чтобы предупреждать о дублях в той же цели и показывать спокойную пометку при кросс-посте в другой канал/аккаунт.
- **Хранилище (`packages/storage`)**:
  - SQLite-миграция `schemaVersion = 2` (`_upgradeV1ToV2` с сохранением данных и транзакционным откатом): таблицы `platform_accounts`, `telegram_channels` (`ON DELETE CASCADE`), `account_presets`, аддитивные колонки на `platform_drafts`, `publish_targets`, `published_media_hashes`, изоляция `cached_boards` по `account_id`, обновление бота через `ON CONFLICT DO UPDATE` без каскадного сброса каналов, уникальность `is_default` на площадку и защита метаданных от утечки секретов (включая 32–64-символьные hex app-secret и префиксы токенов).
- **Платформенные адаптеры (`packages/platforms`)**:
  - per-job / per-account резолв конфигураций в `TelegramPublisher`, `InstagramPublisher` и `PinterestPublisher` с сохранением обратной совместимости прежних конструкторов;
  - полная изоляция конкурентного состояния: `_botStates` (`getUpdates`-offset/forwards) в Telegram по `(accountId, tokenFingerprint)`, in-flight token refresh в Instagram и Pinterest по `(accountId, tier, credentialFingerprint)`, дедупликация пагинированных досок Pinterest и использование снапшота `existingTarget.boardId` при ретрае.
- **Десктопное приложение (`apps/desktop`, Вариант A)**:
  - `StudioViewModel` и `FinePostApp`: независимая поплощадочная автомиграция legacy-настроек и Vault-ключей (с изоляцией legacy-фоллбэка строго на канонический мигрированный ID), промоут демо-аккаунтов без записи в `demo_*` ключи Vault, per-post память целей, наследование активного пресета/дефолта новыми постами, защита от неоднозначного ретрая старых null-целей, иммутабельный адрес TG-канала и Trial/Standard-тариф Pinterest при ретрае и учёте хэшей, очистка `discussionGroupId` при смене адреса канала или верификации без `linked_chat_id`, дедупликация досок;
  - `DesktopShell`: адаптивная пилюля пресета в шапке (`Default for new posts` + `Apply to current post` + `Manage accounts…`) с защитой хоткеев и закрытием по `Esc`;
  - `PlatformLabView` и `PlatformPreviewStage`: компактная строка маршрутизации под `Publish to` (группировка TG-каналов по ботам, предупреждение при включённых оригиналах в канале без группы обсуждений, пометка `otherDestination` для дублей, адаптивная ширина чипа Pinterest без переноса), кликабельный переключатель аккаунта/канала прямо в шапке карточки живого превью;
  - `SettingsPage` + `settings_accounts_card.dart`: секция `Accounts & Channels` (быстрые пресеты с диалогом редактирования, Telegram-боты с вложенными каналами и `Verify channel`, аккаунты Instagram, аккаунты Pinterest с изолированным `Sync boards` и Trial/Standard, подтверждение удаления, очистка незасохранённых полей секретов при смене аккаунта);
  - `HistoryPage` и `l10n` (+60 пар ключей EN/RU, итого 364 ключа с полным паритетом): отображение целевых каналов/аккаунтов в записях истории.
- Проведено независимое read-only код-ревью всего диффа через Codex (`gpt-6.3-astra`, `--effort high`): исправлены все **13 замечаний** (7 P1 + 6 P2) и 2 визуальные мелочи со скриншота, все фиксы покрыты регрессионными тестами.

### Проверено в исходной ветке до слияния
- `dart format --output=none --set-exit-if-changed apps packages` — 0 расхождений (97 файлов).
- `flutter analyze --no-pub` по всему workspace — 0 замечаний.
- `python3 tool/check_workspace.py` — 0 нарушений (паритет 364/364 ключей EN/RU, чистота `domain`, запрет хардкодных цветов/`fontSize`, отсутствие утечек секретов); `python3 -m unittest tool/test_check_workspace.py tool/test_package_release.py` — **20/20 passed**.
- Единый полный прогон всех 7 пакетов workspace с реальными loopback-сокетами (`unshare -rn`, лог `multi_accounts_full_suite.log`) — **360/360 passed** (+82 новых теста):
  - `packages/domain`: **66/66 passed** (+17);
  - `packages/design_system`: **11/11 passed**;
  - `packages/media_core`: **18/18 passed**;
  - `packages/storage`: **27/27 passed** (+9, включая файловую миграцию v1 → v2 с откатом, каскадную защиту и отклонение секретов);
  - `packages/ai_client`: **14/14 passed**;
  - `packages/platforms`: **79/79 passed** (+10, включая изоляцию ботов/токенов/ретраев и дедупликацию досок на loopback);
  - `apps/desktop`: **145/145 passed** (+46: `multi_account_view_model_test.dart`, `multi_account_studio_ui_test.dart`, `multi_account_settings_ui_test.dart`, EN/RU `2.0×` на `900×700`/`1280×800`/`1600×900`/`2560×1440`, контраст WCAG AA и все 99 прежних тестов).
- Живая сборка и запуск Linux debug-бандла на Hyprland с изолированным `XDG_DATA_HOME`: 0 runtime-ошибок, создана БД `finepost.sqlite` (`user_version = 2`), визуально проверен финальный скриншот `accounts_live_studio_final.png` (`940×1002`) — пилюля пресета `Street Brand`, однострочный чип Pinterest `@alex_pins · Standard` и выровненная стрелка переключателя `@alex.street ⌄` отображаются чисто.

### Не проверено
- Живые внешние API (Telegram Bot API, Instagram Login API, Cloudflare R2, `cloudflared`, Pinterest API v5) и реальный Ollama — все сетевые сценарии проверялись на локальных mock-HTTP серверах без реальных публикаций.
- Второй ПК владельца (**AMD Cezanne** ноутбук), а также нативные сборки/keyring под **Windows x64** и **macOS arm64**.
- Итоговая проверка объединённой версии с историей 7.1 и авторизацией 7.2a.

### Риски
- В исходной ветке от Стадии 6 (`b9aef1a`) миграция аккаунтов тоже имела номер v2. При проверке цепочки v1 → v2 → v3 проверить сохранность `publish_targets` и отсутствие повторного добавления `destination_id`.
- Как и в Стадии 5, `TelegramPublisher` использует `getUpdates` во время `postActions` (отправки оригиналов в комментарии), поэтому для каждого Telegram-бота с оригиналами не должен быть включён webhook на том же токене.

### Объединение с 7.1 и 7.2a
- Вариант A (`SettingsAccountsCard`, Top-Bar Preset Pill и Compact Routing Strip) объединён с выбором `InstagramAuthMode` для каждого аккаунта, включая Unified Login SUAT (изолированные ключи Vault per-account и per-mode, строгая цифровая валидация IG ID, без синтетического `+55 дней`). Аналитика использует зафиксированный `accountId` и отображает замороженный `destinationLabel`.
- В `main` SQLite v2 относится к истории и метрикам. Объединённая схема — `user_version = 3` (14 таблиц) с идемпотентной миграцией из `v1`, `main v2` (7.1) и `feat/multi-accounts v2`.
- Проведено независимое read-only ревью объединённого диффа (`gpt-6.3-astra --effort high`): устранены и покрыты регрессионными тестами все **7 P1 и 6 P2** замечаний (0 P0), включая: заморозку внешнего IG ID и `instagramAuthMode` на ретрае (`ig_target_account_mismatch`), блокировку неоднозначного legacy-ретрая Pinterest, безопасную миграцию Vault без удаления ключа до read-back и SQLite-коммита, разрешение валидных 32-символьных hex `r2AccountId`, сохранение `stripGps` в `PublishedPostSnapshot`, явное подтверждение ретрая `outcome_unknown` (`retry_dialog.dart`), атомарную/откатываемую ротацию пары токенов Pinterest (`pin_token_persistence_failed`), независимую отмену ожидающих в общих refresh-координаторах (`shared_refresh.dart`), защиту legacy-аналитики и legacy Telegram-комментариев, инвалидацию устаревших проб при `ig_token_revoked` и отображение замороженного маршрута ретрая в Studio.

### Проверка слияния
- `dart format --output=none --set-exit-if-changed apps packages` — 0 расхождений.
- `flutter analyze --no-pub` по всему workspace — 0 замечаний.
- `python3 tool/check_workspace.py` — 0 нарушений; `python3 -m unittest tool/test_check_workspace.py tool/test_package_release.py` — **20/20 passed**.
- Единый полный прогон всех 7 пакетов workspace (`stage72b_merge_full_suite.log`) — **565/565 passed**:
  - `packages/domain`: **80/80 passed**;
  - `packages/design_system`: **20/20 passed**;
  - `packages/media_core`: **18/18 passed**;
  - `packages/storage`: **44/44 passed**;
  - `packages/ai_client`: **14/14 passed**;
  - `packages/platforms`: **170/170 passed**;
  - `apps/desktop`: **219/219 passed**.
- Сборка `flutter build linux --debug --no-pub` и живой запуск в изолированном `XDG_DATA_HOME`: 0 Flutter runtime-ошибок, подтверждено создание `finepost.sqlite` (`user_version = 3`, **14 таблиц**). (dGPU NVIDIA RTX 3060 уже была `active` до запуска, состояние не менялось: `active -> active`.)
- **Не проверено**: живые внешние API (Telegram, Instagram SUAT/Login, R2, `cloudflared`, Pinterest), второй ПК (AMD Cezanne) и нативные сборки Windows/macOS.

### Следующий шаг
- Перейти к **Подстадии 7.2c** — встроенный кроссплатформенный планировщик отложенных публикаций (Calendar Queue по утверждённому Варианту B с 0% idle CPU, замороженными целями и баннером `Missed`), затем HTML-макет и реализация **7.3**.

---

## Подстадия 7.2a — Совместимость Instagram Unified Login / Facebook Login for Business (SUAT, dual-mode) (`done`)

**Дата**: 2026-12-26

### Сделано
- Проведён полный аудит авторизации, мультиаккаунтов и будущего публичного OAuth (3 параллельных read-only аудита `gpt-6.3-astra --effort high` + проверка актуальной документации Meta и Pinterest); зафиксированы решения по 7.2a, 7.2 и Стадии 8 в [`DECISIONS.md`](DECISIONS.md), [`ARCHITECTURE.md`](ARCHITECTURE.md) и [`PLAN.md`](PLAN.md).
- Создан интерактивный HTML-макет [`design/stage72-profiles-schedule-options.html`](design/stage72-profiles-schedule-options.html) (Варианты A/B/C, Neutral/Dynamic, Dark/Light, симуляции смены профиля, отзыва SUAT и Reconnect Guard) — утверждён **Вариант B («Account Cards + Slide-Over Drawer + Agenda Timeline»)**.
- **`packages/domain` и `packages/storage`**:
  - добавлены `InstagramAuthMode { instagramLogin, facebookBusinessSystemUser }`, поле `AppSettings.instagramAuthMode` (дефолт `instagramLogin` для обратной совместимости), отдельный ключ Vault `SecretKeys.instagramSystemUserAccessToken` + `SecretKeys.instagramTokenFor(mode)` (нулевое переиспользование токенов между режимами), и параметр `authMode` в `ServiceConnectionTester.testInstagram`;
  - добавлен allowlist-roundtrip `instagramAuthMode` и строгая цифровая валидация (`^\d+$`) непустого `instagramUserId` в режиме `facebookBusinessSystemUser` (защита от сохранения случайно вставленного токена в plaintext SQLite без определения типа токена по префиксу).
- **`packages/platforms`**:
  - `InstagramPublisher` и `InstagramAnalyticsProvider` поддерживают явный dual-mode роутинг (`https://graph.instagram.com/v22.0` vs `https://graph.facebook.com/v22.0`) с валидацией доверенного origin (loopback разрешён только для тестов);
  - для `facebookBusinessSystemUser` (Unified Login SUAT): полностью отключены проактивный и реактивный `ig_refresh_token` (0 вызовов `/refresh_access_token`), `/me` не используется как профиль Instagram, проверка `GET /{ig-user-id}?fields=id,username` со сверкой совпадения `id` выполняется и в `testConnection()`, и в `publish()` **до** подготовки медиа и загрузки в стейджинг (R2/`cloudflared`);
  - нормализованы числовые и строковые Graph-коды (`code`/`error_subcode`, включая `"190"` и `"33"`), добавлена безопасная классификация (`ig_token_revoked`, `ig_permission_denied`, `ig_account_not_accessible`, `ig_rate_limited`, `ig_insights_unavailable`) без утечки сырых сообщений Meta; отзыв токена на `/insights` не маскируется под нехватку прав.
- **`apps/desktop` и `docs/API_SETUP.md`**:
  - `LiveServiceConnectionTester.testInstagram` делегирован в `InstagramPublisher.testConnection()`;
  - `FinePostApp` (`app.dart`) и `StudioViewModel` используют раздельные ключи Vault per-mode с ревалидацией `credentialGeneration` и `authMode` после `await`, не ставят синтетический `+55 дней` на SUAT, пробрасывают `ig_token_revoked` из публикации и `HistoryController.refreshStats` в статус подключения Settings (снимая `Connected`), и инкрементируют генерацию при обновлении legacy `instagramUserId`;
  - в `SettingsPage` добавлен M3-переключатель `FpSegmentedPill<InstagramAuthMode>` (`Unified Login (SUAT)` vs `Instagram Login (60d)`), понятные пояснения требований площадки и скрытие клиентских `App ID`/`App Secret` в режиме Unified Login; добавлена полная EN/RU локализация новых диагностик (`app_en.arb`, `app_ru.arb`, `l10n_helpers.dart`) и актуализирован раздел 2 [`docs/API_SETUP.md`](docs/API_SETUP.md).
- Проведено независимое код-ревью диффа через `gpt-6.3-astra --effort high` — устранены и покрыты регрессионными тестами все **4 P1 и 7 P2** замечаний (0 P0).

### Проверено
- `dart format --output=none --set-exit-if-changed apps packages` — 0 расхождений (106 файлов).
- `flutter analyze --no-pub` по всему workspace — 0 замечаний.
- `python3 tool/check_workspace.py` — 0 нарушений; `python3 -m unittest tool/test_check_workspace.py tool/test_package_release.py` — **20/20 passed**.
- Единый полный прогон всех 7 Dart/Flutter-пакетов workspace (лог `stage72a_full_suite.log`) — **442/442 passed**:
  - `packages/domain`: 58/58 passed;
  - `packages/design_system`: 20/20 passed;
  - `packages/media_core`: 18/18 passed;
  - `packages/storage`: 30/30 passed;
  - `packages/ai_client`: 14/14 passed;
  - `packages/platforms`: 145/145 passed;
  - `apps/desktop`: 157/157 passed (включая регрессии изоляции ключей между режимами, гонок отложенного Vault, цифровой валидации Unified ID, инвалидации `Connected` при `ig_token_revoked` и локализации EN/RU).
- Сборка `flutter build linux --debug --no-pub` и живой запуск в изолированном `XDG_DATA_HOME` на Lenovo Legion:
  - подтверждено создание `finepost.sqlite` (`user_version = 2`, 11 таблиц), 0 Flutter runtime-ошибок, снят и проинспектирован скриншот живого окна `stage72a_live_window.png`;
  - **dGPU NVIDIA RTX 3060 (`0000:01:00.0`)**: `suspended` до → `suspended` во время → `suspended` после выхода (0 пробуждений dGPU).

### Не проверено
- Живой запрос против реального Meta App FinePost (`graph.facebook.com/v22.0/{ig-user-id}` с реальным System-User Access Token, публикация и `/insights`) — проверялось на локальных mock-HTTP серверах без реальных запросов и публикаций.
- Живое раскрытие панели `Settings → Instagram` мышью в окне (проверено widget-тестами EN/RU и на `900..2560` / `2.0×`, живое главное окно проинспектировано на скриншоте).
- Второй ПК (**AMD Cezanne**) и нативные сборки/рантайм **Windows** и **macOS**.

### Риски
- В Meta Graph API v25.0+ (февраль 2026) часть метрик `/insights` мигрирует с `views`/`reach` на `media_view`/`total_media_view_unique`; сейчас зафиксирован стабильный `v22.0` (поддерживается до 20.05.2027), реальный ответ `/insights` приложения FinePost стоит сверить на первом живом тесте владельца.

### Следующий шаг на момент завершения 7.2a
- Живая проверка **Test connection** (и при желании тестовой публикации) с реальным Unified Login SUAT владельца в `Settings → Instagram`, затем реализация основной **Подстадии 7.2** (мультиаккаунты `PlatformProfile`, `v3.<provider>.<profileId>.*`, SQLite v3, безопасная миграция глобальных ключей и календарная очередь отложенного постинга по утверждённому Варианту B).

---

## Подстадия 7.1 — История постов (Вариант B), иммутабельные снапшоты и статистика (`done`)

**Дата**: 2026-12-26

### Сделано
- Зафиксированы решения Стадии 7 в [`DECISIONS.md`](DECISIONS.md) и разбивка на подстадии 7.1–7.4 в [`PLAN.md`](PLAN.md); создан интерактивный HTML-макет [`design/stage7-history-options.html`](design/stage7-history-options.html) (Варианты A/B/C) и утверждён **Вариант B («Visual Archive Grid + Slide-Over Inspector Drawer»)**.
- **`packages/domain` и `packages/storage` (SQLite `user_version = 2`)**:
  - добавлены иммутабельные модели снапшота и аналитики (`PublishedMediaSnapshot`, `PublishedTargetSnapshot`, `PublishedPostSnapshot`, `MetricAvailability`, `PlatformMetricsSnapshot` с nullable-счётчиками и `batchId`, `AnalyticsFetchRequest`, `PlatformAnalyticsProvider`), а также `destinationId`, `remotePostIds`/`effectiveRemotePostIds` и `isSandbox`/`isSandboxTier` в `PublishTargetState` и `PlatformPublishResult`;
  - устранена P0-уязвимость каскадного удаления при ретраях (`INSERT OR REPLACE` заменён на явный `UPSERT`), добавлен строгий атомарный `createPublishRun` (защита от коллизий ID между процессами и запрет live-отправки при сбое записи), транзакционная миграция `v1 -> v2` (11 таблиц, включая `publish_snapshots` и `publish_metric_snapshots`), merge новых площадок в снапшоте, лёгкий `loadPublishSearchIndex()` и `loadLatestMetricsByRun()`;
  - обновлена `PublishStateMachine`: инкрементальные подтверждения multi-pin Pinterest до очистки стейджинга, неизменяемость `destinationId` только после подтверждения публикации и сохранение `isSandbox`.
- **`packages/design_system`**:
  - добавлены переиспользуемые M3-виджеты `FpMetricTile` (семантические роли, фокус/`Enter`/`Space`, `2.0×`) и `FpTrendChart` (`CustomPainter` с разрывами для пропущенных интервалов, клавиатурной навигацией `←`/`→`, `Semantics` и `disableAnimations`).
- **`packages/platforms`**:
  - все три паблишера (`TelegramPublisher`, `InstagramPublisher`, `PinterestPublisher`) сохраняют подтверждённые `destinationId` и полные упорядоченные `remotePostIds` (включая альбомы Telegram и подтверждение пинов Pinterest до очистки стейджинга);
  - добавлены `InstagramRefreshCoordinator` и `PinterestRefreshCoordinator` с привязкой к `credentialGeneration` и per-config `onTokenRefreshed`;
  - реализованы 3 адаптера `PlatformAnalyticsProvider` (экспортированы из `finepost_platforms`):
    - `TelegramAnalyticsProvider` — для публичных `@channel` парсинг официального embed `https://t.me/<channel>/<msgId>?embed=1` (без передачи bot token) + Bot API `getChatMemberCount`; для приватных каналов (`-100...` / `t.me/c/...`) и legacy-записей без канала — честный статус `unsupported` (`views: null`, никогда не `0`);
    - `InstagramAnalyticsProvider` — `like_count`/`comments_count` + `/insights` (`views`, `reach`, `saved`, `shares`) с graceful degradation при нехватке `instagram_business_manage_insights` и общим refresh-координатором;
    - `PinterestAnalyticsProvider` — `/v5/pins/{pinId}/analytics` (`IMPRESSION`, `SAVE`, `PIN_CLICK`, `OUTBOUND_CLICK`) с 90-дневным окном, честной проверкой полноты сумм многопиновых публикаций, поддержкой refresh-only креденшалов и строгим учётом сохранённого `isSandbox` (`Trial / Sandbox`).
- **`apps/desktop` (Вариант B)**:
  - выделен контроллер `HistoryController` (`history_controller.dart`, `history_demo.dart`, `studio_history.dart`), оставляя `StudioViewModel` чистым: гидратация истории + индекса поиска + последних метрик без N+1, долговечные приватные превью в `history_previews/` (`0700`/`0600`) с обязательной проверкой `gpsStripped`, `Refresh stats` строго по запросу (0% idle CPU) с общим `batchId`, безопасная дубликация в Studio с выделением свежих `mediaId` и проверкой SHA-256, иммутабельный ретрай по снапшоту с проверкой SHA-256 и сериализованная запись обновлённых токенов в Vault;
  - переработан `HistoryPage` + добавлены `HistoryInspectorDrawer` и `HistoryLightboxDialog` строго по **Варианту B**: адаптивная фото-сетка архива с поиском и фильтрами статуса/площадок, выезжающая справа панель инспектора (`AppMotion` + `disableAnimations`), 4 интерактивные KPI-плитки `FpMetricTile`, график `FpTrendChart`, вкладки `1`–`3`, кинолента + лайтбокс, честное отображение `—` для недоступных/sandbox/неполных метрик, полная клавиатурная навигация (`j`/`k`, `Enter`, `Esc`, `1`–`3`, `r`, `/`, `?`), защита горизонтального скролла киноленты от `navigateBack` и 100% EN/RU перевод всех канонических кодов провайдеров.
- Проведено полное код-ревью всех изменений Подстадии 7.1 через Codex (`gpt-6.3-astra --effort high`) — устранены и покрыты регрессионными тестами все **4 P0, 9 P1 и 8 P2** замечаний.

### Проверено
- `dart format --output=none --set-exit-if-changed apps packages` — 0 расхождений (106 файлов).
- `flutter analyze --no-pub` по всему workspace — 0 замечаний.
- `python3 tool/check_workspace.py` — 0 нарушений; `python3 -m unittest tool/test_check_workspace.py tool/test_package_release.py` — **20/20 passed**.
- Единый полный прогон всех 7 Dart/Flutter-пакетов workspace (лог `stage71_full_suite.log`) — **380/380 passed**:
  - `packages/domain`: 58/58 passed;
  - `packages/design_system`: 20/20 passed;
  - `packages/media_core`: 18/18 passed;
  - `packages/storage`: 28/28 passed (включая `v1 -> v2` миграцию, `createPublishRun` collision guard, P0 `UPSERT` без каскада, merge снапшота, `loadPublishSearchIndex`);
  - `packages/ai_client`: 14/14 passed;
  - `packages/platforms`: 106/106 passed (включая mock-HTTP тесты TG/IG/Pinterest аналитики, координаторов refresh и мульти-ID паблишеров);
  - `apps/desktop`: 136/136 passed (включая 24 теста History & Analytics: Вариант B, SQLite reopen search, Duplicate to Studio + reclustering, immutable SHA-256 retry, клавиатура `1–3`/`r`/`j`/`k`/`Enter`/`Esc`, трекпад-скролл, EN/RU локализация, `2.0×` и `disableAnimations`).
- Сборка `flutter build linux --debug --no-pub` и живой запуск в изолированном `XDG_DATA_HOME` на Lenovo Legion:
  - подтверждено создание `finepost.sqlite` с `user_version = 2` и всеми **11 таблицами**, 0 runtime-ошибок Flutter;
  - **dGPU NVIDIA RTX 3060**: `suspended` до → `suspended` во время → `suspended` после выхода (0 пробуждений dGPU);
  - визуально проинспектированы отрендеренные скриншоты `stage71_history_grid.png` (3-колоночная сетка архива) и `stage71_history_drawer.png` (выезжающий Slide-Over Inspector Drawer с `FpMetricTile`, `FpTrendChart` и миниатюрами снапшота) — чистая вёрстка без переполнений.

### Не проверено
- Живые внешние API статистики (`https://t.me/<channel>/<msgId>?embed=1`, `getChatMemberCount`, Instagram Login Insights API, Pinterest v5 Pin Analytics) — проверялись на локальных mock-HTTP серверах без реальных сетевых запросов к площадкам.
- Второй ПК владельца (**AMD Cezanne** ноутбук), а также сборка и запуск на **Windows** и **macOS**.

### Риски
- Разметка публичного веб-виджета `https://t.me/<channel>/<msgId>?embed=1` не является официально гарантированным JSON-контрактом Telegram; если Telegram изменит CSS-класс `tgme_widget_message_views`, `TelegramAnalyticsProvider` безопасно вернёт `views: null` с кодом `tg_embed_views_unavailable`, сохранив число подписчиков через Bot API.
- Для Instagram Insights (`views`, `reach`, `saved`, `shares`) в Meta App требуется право `instagram_business_manage_insights`; без него провайдер честно возвращает доступные `likes`/`comments` и локализованную подсказку.

### Следующий шаг на момент завершения 7.1
- **Подстадия 7.2**: HTML-макет и реализация мультиаккаунтов (профилей площадок с изолированными ключами в `SecretVault`) + встроенного планировщика отложенных публикаций (календарная очередь, 0% idle CPU, статус `Missed`).

---

## Стадия 6 — Кроссплатформенная полировка, доступность, клавиатурный аудит и сборки (`done`)

**Дата**: 2026-12-26

### Сделано
- **Аудит и завершение применения иконки Afterglow (`06 · Afterglow`) и метаданных на всех ОС**:
  - проверено побайтовое/попиксельное совпадение всех бренд-ассетов (`docs/assets/app-icon.{svg,png}`, `apps/desktop/assets/branding/app_icon.png`, `apps/desktop/linux/runner/resources/app_icon.png`, Windows 7-кадровый `app_icon.ico` с отличием `0.00` от PNG, macOS `AppIcon.appiconset` `16..1024`);
  - в карточках живого предпросмотра (`PlatformPreviewStage` / `_ProofAuthorRow`) круглая заглушка `FP` заменена на круглую иконку Afterglow (с фоллбэком на `FP`);
  - **Linux**: добавлены `dev.finepost.finepost_desktop.desktop` (проверен `desktop-file-validate` без замечаний) и масштабируемый `app_icon.svg` в `apps/desktop/linux/runner/resources/`, установка `.desktop` и иконок `hicolor` (`256×256` PNG + `scalable` SVG) в `apps/desktop/linux/CMakeLists.txt`, а также `gtk_window_set_default_icon_from_file` в `my_application.cc`;
  - **Windows**: обновлены заголовок/размер окна (`"FinePost"`, `1200×720`) в `apps/desktop/windows/runner/main.cpp` и метаданные `FileDescription`/`ProductName` в `Runner.rc`, добавлена упаковка `finepost_media_core.dll` и `FINEPOST_SQLITE3_DLL` в `windows/CMakeLists.txt`;
  - **macOS**: добавлен `CFBundleDisplayName = FinePost` в `Info.plist`, заменены плейсхолдеры `APP_NAME` и размер окна (`1380×840`) в `MainMenu.xib`, добавлены `network.client`, `network.server` (для локального loopback-фоллбэка `cloudflared`) и `files.user-selected.read-only` в `Release.entitlements`, а `NativeMediaCoreClient` ищет `../Frameworks/libfinepost_media_core.dylib`.
- **Скрипты сборки и кроссплатформенный CI/CD**:
  - создан `tool/build_linux.sh` (с поддержкой `--no-pub`, `--no-package`, `--out-dir`, `--version`: сборка Rust `media_core`, `ldd`-аудит, `flutter gen-l10n`, `flutter build linux --release`, валидация `.desktop`, упаковка и smoke-проверка `.tar.gz`);
  - настроены `.github/workflows/ci.yml` (3-OS матрица Linux/Windows/macOS, исправлено условие `inputs.use_cache != false` для чистых релизных прогонов), `.github/workflows/release.yml` (проверка тега/коммита/changelog, очистка старых ассетов при переиспользовании draft-релиза, `SHA256SUMS.txt` и build provenance attestation) и `tool/package_release.py` (+ 9 unit-тестов; для Linux теперь проверяются `data/app_icon.png`, `.desktop` и иконки `hicolor`).
- **Доступность (WCAG AA), клавиатурный аудит, масштаб 2.0×, ширины 900–2560 и `disableAnimations`**:
  - по согласованию с владельцем (`DECISIONS.md`): возвращён стандартный обход фокуса `Tab` / `Shift+Tab` во всех экранах (включая Studio), а переключение канала предпросмотра перенесено на `1` / `2` / `3`, `[` / `]` и `Ctrl+Tab` / `Ctrl+Shift+Tab`; защищены оба `MenuAnchor` (Import и Merge) от перехвата глобальных хоткеев и закрываются по `Esc`; восстановление фокуса на триггер при закрытии `ShortcutsDialog` и клавиатурная прокрутка (`↑`/`↓`/`PgUp`/`PgDn`) внутри него;
  - `packages/design_system`: подтянут контраст Light `ok` (`#146C36`), `warning` (`#7D4E00`), Light `onSurfaceVariant` (`#494954`) и Neutral `outline` (`#6A6A76` / `#767684`) под WCAG AA 4.5:1 и 1.4.11 3:1; добавлен токен `onWarning`; добавлены `FpLinearProgress` / `FpCircularProgress` (статический рендер без фейковых процентов при `disableAnimations: true`); `FpStatusBadge` с `Flexible`; сохранение `SemanticsAction.tap` при исключении дублирования текста в `FpSelectableTile`, `FpSegmentedPill`, `FpFilterChip`;
  - `apps/desktop`: адаптивная вёрстка без переполнений при масштабе `2.0×` на `900×700`, `1280×800`, `1600×900`, `2560×1440` (EN и RU) — адаптивный перенос верхней панели, `NavigationRail`, заголовка/слайдера/AI-карточки/панели публикации, превью-хедера и `SettingsPage`; одинарный фокус-стоп `_InlineCheckbox`; видимые фокус-рамки и `Semantics` на плитках Telegram-альбома и точках пагинатора (`28×28`); `liveRegion: true` на баннерах прогресса/ошибок и `header: true` на заголовках;
  - обновлены пользовательские `README.md` и `README.en.md` (актуальный честный статус MVP, таблица хоткеев и сборка через `tool/build_linux.sh`).
- Проведено код-ревью всех изменений Стадии 6 через Codex (`gpt-6.3-astra`, `--effort high`) — исправлены все 8 практических замечаний P1–P2 (сохранение `SemanticsAction.tap`, защита меню `Merge…` + `Esc`, очистка старых draft-ассетов в `release.yml`, `inputs.use_cache != false` в `ci.yml`, прокрутка `ShortcutsDialog` с клавиатуры, отсутствие фейковых процентов при `disableAnimations`, `--no-pub` в `build_linux.sh`, начальный размер окна Windows `1200×720`) и покрыты регрессионными тестами.

### Проверено
- `dart format --output=none --set-exit-if-changed apps packages` — 0 расхождений (91 файл).
- `flutter analyze --no-pub` по всему workspace — 0 замечаний.
- `python3 tool/check_workspace.py` — 0 нарушений; `python3 tool/package_release.py check-version` — `0.1.0`; `python3 -m unittest tool/test_check_workspace.py tool/test_package_release.py` — **20/20 passed**.
- `desktop-file-validate apps/desktop/linux/runner/resources/dev.finepost.finepost_desktop.desktop` — 0 ошибок и 0 подсказок.
- Rust `native/media_core`: `cargo fmt --check`, `cargo clippy --offline --locked --all-targets -- -D warnings`, `cargo test --offline --locked` — **14/14 passed**.
- Единый полный прогон всех 7 Dart/Flutter-пакетов workspace (лог `stage6_full_suite.log`) + точечный перезапуск `packages/design_system` и `stage6_accessibility_test.dart` после фиксов ревью Codex — **278/278 passed**:
  - `packages/domain`: 49/49 passed;
  - `packages/media_core`: 18/18 passed (с живым `libfinepost_media_core.so`);
  - `packages/storage`: 18/18 passed;
  - `packages/ai_client`: 14/14 passed;
  - `packages/platforms`: 69/69 passed;
  - `packages/design_system`: 11/11 passed (включая WCAG-контраст и reduced-motion progress);
  - `apps/desktop`: 99/99 passed (84 прежних + 15 новых в `stage6_accessibility_test.dart`: `900×700`/`1280×800`/`1600×900`/`2560×1440` × EN/RU × `2.0×`, `textContrastGuideline` + `labeledTapTargetGuideline` в Dark/Light, `Tab` / `1–3` / `[` `]` / `Ctrl+Tab` / меню / прокрутка `ShortcutsDialog` / `SemanticsAction.tap` / иконка Afterglow).
- Релизная сборка `./tool/build_linux.sh --no-pub --out-dir <scratch>/dist`:
  - `libfinepost_media_core.so`: `ldd` — 6 записей, 0 пропавших, 0 GPU-зависимостей;
  - архив `finepost-0.1.0-linux-x64.tar.gz` + `.sha256` собран и проверен (`verify-archive`, `Smoke OK (linux-x64): fp_version=0.1.0`), внутри подтверждены `data/app_icon.png`, `share/applications/dev.finepost.finepost_desktop.desktop` и иконки `hicolor` PNG/SVG.
- Живой запуск Linux release-бинарника на Lenovo Legion (Hyprland, изолированный `XDG_DATA_HOME`):
  - окно `class=dev.finepost.finepost_desktop`, `title=FinePost` (`940×1002`), визуально проверен скриншот `stage6_live_window.png` — иконка Afterglow чётко отображается и в шапке, и в превью;
  - **простой CPU за 5.0 с: `0.00%` (0 ticks @ 100 Hz)**, RSS `240.8 MB`, `finepost.sqlite` (WAL) в `0700`;
  - **dGPU NVIDIA RTX 3060 (`0000:01:00.0`)**: `suspended` до запуска → `suspended` во время живой работы → `suspended` после выхода (0 пробуждений dGPU).

### Не проверено
- Второй ПК владельца (**AMD Cezanne** ноутбук без dGPU) и реальный инференс **Ollama** (`gemma4:e4b`/`e2b`, `qwen3-vl`) — на текущем хосте `ollama` / `llama-server` не установлены.
- Живые внешние API Telegram / Instagram / Cloudflare R2 / `cloudflared` / Pinterest (чек-лист живого теста из Стадии 5 остаётся открытым до первого реального прогона с владельцем).
- Сборка и живой запуск на реальных машинах **Windows x64** и **macOS arm64** (пайплайн автоматизирован в GitHub Actions `ci.yml`/`release.yml`, но на реальном железе Windows/macOS не прогонялся).

### Риски
- На **macOS** при включённом App Sandbox (`Release.entitlements`) сохранённые в SQLite пути к внешним фото после перезапуска приложения потребуют macOS Security-Scoped Bookmarks (либо переимпорта файла); реализация нативных bookmarks оставлена на проверку на реальном macOS.
- Архив `macos-arm64` в CI подписывается ad-hoc (`-`) без Developer ID и notarization (Gatekeeper потребует явного разрешения пользователя до настройки сертификатов Apple).

### Следующий шаг
- MVP (Стадии 0–6) полностью завершён локально. Следующие опциональные шаги по решению владельца: живой прогон чек-листа реальных API + Ollama, проверка на ноутбуке AMD Cezanne, публикация в удалённый репозиторий / тестовый прогон CI, либо переход к **Стадии 7** (пост-MVP: расписание, видео/Reels, мультиязык, водяные знаки, профили).

---

## Стадия 5 — Платформенные адаптеры (TG, IG + R2/`cloudflared`, Pinterest) и движок публикации (`done`)

**Дата**: 2026-12-26

### Сделано
- Расширен чистый Dart-слой `packages/domain` и хранилище `packages/storage`:
  - создан `PublishEngine` (`publish_engine.dart`, экспортирован в `finepost_domain.dart`): параллельный запуск очередей по каждой площадке поверх `PublishStateMachine`, live-коллбэки прогресса, отмена через `CancelToken`, санитизация ошибок через `SecretSanitizer` и идемпотентный «Retry failed platforms only» без повторной отправки уже успешных площадок;
  - расширены контракты (`contracts.dart`, `models.dart`, `publishing.dart`, `secret_sanitizer.dart`): `PublishProgressCallback`, поле `detail` в `PlatformPublishResult`, флаг `skipOversizedTelegramOriginals` в `PublishJob`, `PinterestBoardCatalog`, несекретные метки истечения токенов `instagramSessionExpiresAt` / `pinterestSessionExpiresAt` в `AppSettings` (allowlist-сохранение в `packages/storage/lib/src/settings.dart`), поддержка дописывания `remotePostId` при частичном ретрае многопинового Pinterest и расширение редактирования секретов (`refresh_token`, `x-amz-credential`, `x-amz-signature`).
- Реализован пакет `packages/platforms` (`finepost_platforms`, при участии 3 параллельных воркеров Codex `gpt-6.3-astra --effort high`):
  - общие утилиты: `PlatformHttpClient` (`platform_http.dart`: JSON, form, потоковый multipart с точным `Content-Length`, `followRedirects = false`, `DIRECT` для loopback, таймауты и мгновенный обрыв сокета по `CancelToken`), `AwsSigV4Signer` (`aws_sigv4.dart`: подпись S3 `HEAD`/`PUT`/`DELETE` с `cache-control`) и `PublishMediaPreparer` (`media_preparer.dart`: строгая очистка GPS через `MediaCoreClient` с проверкой `exported.gpsStripped` при `stripGps: true`, проверка JPEG-сигнатуры на raw fallback и автоочистка временных файлов прогона);
  - стейджинг Instagram: `CloudflareR2Staging` (`cloudflare_r2_staging.dart`: S3 SigV4 `PUT` с `Cache-Control: no-store`, привязка `DELETE` к снапшоту конфигурации загрузки, гарантированная очистка в `finally` и best-effort очистка при прерванном `PUT`, read-only `testConnection`) и `CloudflaredTunnelStaging` (`cloudflared_tunnel_staging.dart`: ленивый loopback HTTP-сервер на `127.0.0.1` с криптослучайными одноразовыми токенами + запуск/гарантированная остановка `cloudflared tunnel --url`);
  - `TelegramPublisher` (`telegram_publisher.dart`): `sendMessage` / `sendPhoto` / `sendMediaGroup`, отложенный поллинг `getUpdates` строго во время `postActions` (сериализован и кэширует перехваченные `is_automatic_forward`), автоприкрепление оригиналов в комментариях батчами по 10 через `sendDocument`/`sendMediaGroup`, контроль лимита 50 MB Bot API (с опцией пропуска тяжёлых оригиналов) и честный статус `outcome_unknown` при обрыве финального запроса;
  - `InstagramPublisher` (`instagram_publisher.dart`): одиночное фото и карусель 2–10 кадров через `graph.instagram.com`, поллинг статуса контейнера, автообновление 60-дневного токена (со слиянием параллельных refresh-запросов), валидация `instagram.com` permalink, очистка всех staged-объектов в `finally` и честные коды `ig_timeout_cleanup_failed` / `ig_published_cleanup_warning` при сбое удаления;
  - `PinterestPublisher` (`pinterest_publisher.dart`): пагинация `GET /v5/boards` с защитой от зацикливания, `POST /v5/pins` через `image_base64` с опциональным fallback через staging URL, OAuth2 refresh-token flow, переключение `api-sandbox.pinterest.com` (Trial) vs `api.pinterest.com` (Standard) и дубликат-безопасный частичный ретрай многопиновой публикации.
- Интегрировано в `apps/desktop`:
  - `LiveServiceConnectionTester.testR2` / `testCloudflared` делегированы в `CloudflareR2Staging.testConnection()` и `CloudflaredTunnelStaging.testConnection()` (удалён дубликат SigV4 и закрыта утечка процесса при отмене);
  - `FinePostApp` подключает живой `PublishEngine` (`TelegramPublisher.dynamic`, `InstagramPublisher.dynamic`, `PinterestPublisher.dynamic`, R2/`cloudflared`, `PublishMediaPreparer`, мемоизированный `SecretVault` и защищённые счётчиком поколений refresh-коллбэки);
  - `StudioViewModel` выполняет реальный пайплайн `_publishWithEngine`: немедленная запись `remotePostId` в SQLite, восстановление прерванных `inProgress`-запусков на старте, заморозка правок у активно публикующейся группы, `cancelActivePublish`, пер-групповой `skipOversizedTelegramOriginals`, `syncPinterestBoards`, сброс кэша досок при смене тарифа/аккаунта Pinterest, 55-дневное окно обновления при сохранении IG-токена, изоляция демо-ID и точный учёт опубликованных хэшей (исключая Trial-пины и неопубликованные кадры cover-only Pinterest);
  - обновлены `PlatformLabView`, `PlatformPreviewStage`, `SettingsPage`, `HistoryPage`, `DesktopShell` и локализация EN/RU (`app_en.arb`/`app_ru.arb`): живая полоса прогресса и кнопка `Cancel` (плюс `Esc`), отображение канала Telegram и бейджа `+N` для альбомов >3, предупреждение >50 MB с переключателем пропуска оригиналов, сворачивание длинной подписи Instagram (`… more`/`less`) и реальный handle, бейдж `Trial / Sandbox` vs `Standard`, кнопка `Sync boards` и поле `Refresh token` в Vault, скрытие демо-чипа `Demo IG error` в live-режиме.
- Проведено полное ревью всех 23 файлов Стадии 5 через Codex (`gpt-6.3-astra`, `--effort high`), исправлены все 20 выявленных замечаний (P0–P2) и покрыты регрессионными тестами.

### Проверено
- `dart format --output=none --set-exit-if-changed apps packages` — 0 расхождений (90 файлов).
- `flutter analyze --no-pub` по всему workspace — 0 замечаний.
- `python3 tool/check_workspace.py` — 0 нарушений; `python3 -m unittest -v tool/test_check_workspace.py` — 11/11 passed.
- Единый полный прогон всех Dart/Flutter тестов workspace (лог в scratch `stage5_full_suite.log`) + точечный перезапуск `persistence_and_settings_test.dart` после актуализации проверки cover-only хэшей Pinterest — **261/261 passed**:
  - `packages/domain`: 49/49 passed (включая `PublishEngine` и multi-pin partial retry);
  - `packages/design_system`: 9/9 passed;
  - `packages/media_core`: 18/18 passed;
  - `packages/storage`: 18/18 passed;
  - `packages/ai_client`: 14/14 passed;
  - `packages/platforms`: 69/69 passed (`staging_test.dart` 18, `telegram_publisher_test.dart` 20, `instagram_pinterest_publisher_test.dart` 30, `finepost_platforms_test.dart` 1 E2E TG+IG/R2+Pinterest с частичным ретраем);
  - `apps/desktop`: 84/84 passed (72 прежних + 12 новых в `stage5_publishing_test.dart`, написанных через Codex `gpt-6.3-astra --effort medium` и дополненных регрессиями P0/P1, включая EN/RU 1.5x на `960×700`).
- Сборка `flutter build linux --debug` (`apps/desktop/build/linux/x64/debug/bundle/finepost_desktop`), живой запуск на Linux/Hyprland с изолированным `XDG_DATA_HOME` (`libfinepost_media_core.so` и `libsqlite3.so` подтверждены в `/proc/<pid>/maps`, 0 runtime-ошибок Flutter) и визуальная проверка скриншота `stage5_live_window.png` (`940×1002`) — чистая вёрстка без переполнений и артефактов.

### Не проверено
- Живые внешние API: Telegram Bot API, Instagram Login Graph API, Cloudflare R2, бинарник `cloudflared` против реального туннеля и Pinterest API v5 — все проверки выполнялись на локальных mock-HTTP/mock-process серверах без реальных публикаций и загрузок в облако.
- Второй ПК (ноутбук AMD Cezanne) и сборки/запуск под Windows и macOS.

### Риски
- На macOS для fallback-режима `cloudflared` (локальный loopback HTTP-сервер `HttpServer.bind(127.0.0.1, 0)`) в `apps/desktop/macos/Runner/Release.entitlements` потребуется право `com.apple.security.network.server` (оставлено на Стадию 6, чтобы не конфликтовать с несвязанными правками entitlements в рабочем дереве).
- Метод Telegram Bot API `getUpdates` несовместим с активным webhook на том же боте и может конкурировать с другими клиентами того же токена — для публикации оригиналов в комментариях следует использовать выделенного бота без webhook.
- В режиме Pinterest `Trial / Sandbox` созданные пины видны только владельцу приложения и не попадают в индекс дублей; для публичных пинов требуется `Standard Access`.

### Контролируемый чек-лист живого теста (с владельцем перед первой реальной публикацией)
- [ ] **Telegram**: тестовый приватный канал + привязанная группа обсуждений → 1 текстовый пост и 1 альбом (2 фото) с оригиналами (<50 MB), а также проверка предупреждения при файле >50 MB.
- [ ] **Instagram + R2 / `cloudflared`**: тестовый бакет R2 (с Lifecycle 24h) → 1 фото и карусель из 2 фото → убедиться, что временные объекты удалены из бакета сразу после публикации; опционально проверить fallback через `cloudflared`.
- [ ] **Pinterest**: `Sync boards` в Settings → публикация 1 пина в `Trial / Sandbox` (проверить бейдж режима и обновление списка досок).
- [ ] **Частичный ретрай**: воспроизвести сбой одной из площадок (например, неверный токен на одной площадке) и проверить, что «Retry failed platforms only» доотправляет только упавшую площадку без дублей на остальных.

### Следующий шаг
- **Стадия 6**: кроссплатформенная полировка, полный клавиатурный и a11y-аудит (масштаб ×2, ширины `900`/`1280`/`1600`/`2560`, `disableAnimations`, добавление `com.apple.security.network.server` при необходимости), проверка на обоих устройствах владельца (AMD Cezanne + Lenovo Legion RTX 3060) и финальные релизные сборки.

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
