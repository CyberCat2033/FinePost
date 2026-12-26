# Статус проекта — FinePost

Хронологический журнал завершения стадий (новые записи сверху).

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
