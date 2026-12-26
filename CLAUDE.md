# CLAUDE.md

Руководство для Claude Code и агентных сессий в репозитории **FinePost**.
Все проектные правила (стадии, коммиты, архитектура, M3/Neutral-Dynamic UI, безопасность, железо AMD/Legion, роутинг Codex `gpt-6.3-astra`, проверки) заданы в `AGENTS.md`, который подключён целиком и имеет приоритет:

@AGENTS.md

Ниже — практические команды, особенности окружения и короткий список жёстких запретов.

## Архитектура в двух абзацах

`apps/desktop` — десктопное Flutter-приложение (Linux/Windows/macOS) с рабочим пространством курации фотогрупп (drag-and-drop, мгновенная перегруппировка по порогу схожести), генерацией подписей/хештегов через локальный ИИ, живым превью под каждую площадку и публикацией в один клик с частичным ретраем. Доменные модели, стейт-машина публикации и интерфейсы адаптеров живут в `packages/domain` (строго чистый Dart). Вся тема (Material 3 + переключатель Neutral Canvas / Dynamic Material You), motion и общие компоненты вынесены в `packages/design_system`.

Адаптеры разделены по пакетам: `packages/storage` (SQLite + зашифрованное хранилище токенов), `packages/ai_client` (OpenAI-совместимый клиент к Ollama / `llama-server` под Gemma 4 Edge и Qwen3-VL/3.5), `packages/platforms` (Telegram Bot API + оригиналы в комментариях, Instagram Login API + `MediaStagingProvider` для Cloudflare R2 и `cloudflared`, Pinterest API v5). Тяжёлая локальная медиаобработка (чтение/чистка EXIF GPS, CPU-миниатюры, кроп/рамки под Instagram, SHA-256/pHash и SigLIP ONNX-эмбеддинги) выполняется в нативном Rust-модуле `native/media_core` через FFI.

## Что читать перед работой

- Правила и границы — `AGENTS.md` (уже подключён).
- Принятые решения, утверждённый HTML-макет и хоткеи — `DECISIONS.md`.
- Контракты, схема БД, пайплайн публикации — `ARCHITECTURE.md` (читай нужный раздел).
- Текущая стадия и открытые задачи — `PLAN.md` и хвост `STATUS.md`.
- Навигация по файлам — `docs/PROJECT_MAP.md`.

## Команды разработки и проверки

*(Команды Dart/Flutter активны со Стадии 1; команды Rust появятся на Стадии 2 после создания `native/media_core`.)*

### Dart / Flutter

```bash
# Зависимости workspace (из корня)
flutter pub get

# Форматирование и статический анализ
dart format <изменённые .dart файлы>
flutter analyze --no-pub
python3 tool/check_workspace.py

# Локализация после правок app_en.arb / app_ru.arb
(cd apps/desktop && flutter gen-l10n)
```

В агентской песочнице обычный `flutter test` может зависать на `loading` из-за `HTTP(S)_PROXY` и блокировки loopback. Запускай точечные тесты из каталога пакета так:

```bash
cd apps/desktop   # или packages/<pkg>
unshare -rn sh -c 'ip link set lo up && export NO_PROXY=127.0.0.1,localhost,::1 no_proxy=127.0.0.1,localhost,::1 && flutter test --no-pub -r failures-only test/<file>_test.dart'
# один тест: добавь --plain-name 'часть имени'
```

- Всегда используй `-r failures-only` (или `-r compact`), не `expanded`.
- Для полных прогонов перенаправляй вывод в `<Artifact Directory Path>/scratch/<suite>.log` и ищи ошибки через `grep '\[E\]'`.

### Rust (`native/media_core`)

```bash
cd native/media_core
cargo fmt --check
cargo clippy --all-targets -- -D warnings
cargo test
```

### Codex (`gpt-6.3-astra`) — вызов из CLI

Выбирай `--effort` (`low`/`medium`/`high`/`xhigh`) строго по матрице из `AGENTS.md` (раздел 7):

```bash
codex exec -C /home/cybercat/Projects/FinePost -m gpt-6.3-astra --effort medium "<task prompt>" < /dev/null
```

## Жёсткие запреты

- Не делай `git push`, релизы и реальные публикации в Telegram/Instagram/Pinterest/R2 без явного разрешения владельца в текущей сессии.
- Не коммить незавершённую стадию; добавляй файлы поимённо, не `git add -A`/`git add .`.
- Не добавляй `Color(...)`, `Colors.*` (кроме `Colors.transparent`), `fontSize:` и свои `ThemeData`/кривые анимаций в экранах — только через `packages/design_system`.
- Не импортируй `dart:io`, `dart:ui` или `package:flutter` в `packages/domain`.
- Не хардкодь видимые строки и название продукта в виджетах — только через l10n (`app_en.arb` + `app_ru.arb` с одинаковыми ключами).
- Не выводи токены, секреты, заголовки авторизации и сырые upstream-ответы с ключами в логи, `stderr` и тесты.
- Не буди dGPU на Legion для миниатюр, EXIF и кропа — обработка медиа на CPU.
- Не рисуй постоянные нижние полосы подсказок хоткеев; подсказки клавиш открываются по `?`.

## Отчёт после стадии

Коротко и по-русски: что сделано, что проверено (конкретные тесты/команды и результат), что не проверено (включая вторую платформу/GPU), hash коммита, статус обновления `AGENTS.md`/`PROJECT_MAP.md`/`CHANGELOG*.md`, следующий шаг.
