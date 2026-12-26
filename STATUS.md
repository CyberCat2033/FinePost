# Статус проекта — FinePost

Хронологический журнал завершения стадий (новые записи сверху).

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
