# Карта проекта — FinePost

Быстрая навигация по файлам, модулям и командам. Поддерживается актуальной после каждой значимой стадии.

## 1. Документы истины и справочники
- [`AGENTS.md`](../AGENTS.md) — правила разработки, архитектура, M3/Neutral-Dynamic UI, безопасность, железо AMD/Legion, роутинг Codex `gpt-6.3-astra`.
- [`CLAUDE.md`](../CLAUDE.md) — команды сборки/тестов, обход песочницы Flutter и краткий список запретов.
- [`DECISIONS.md`](../DECISIONS.md) — зафиксированные решения владельца и открытые вопросы.
- [`ARCHITECTURE.md`](../ARCHITECTURE.md) — слои, потоки данных, Rust `media_core`, локальный ИИ, платформенные адаптеры, схема SQLite.
- [`PLAN.md`](../PLAN.md) — этапы 0–7 и критерии готовности.
- [`STATUS.md`](../STATUS.md) — итоги этапов, проверки, риски и открытые чек-листы.
- [`docs/API_SETUP.md`](API_SETUP.md) — пошаговое получение ключей Telegram, Instagram Login API, Cloudflare R2, `cloudflared` и Pinterest API v5.
- [`CHANGELOG.md`](../CHANGELOG.md) / [`CHANGELOG.ru.md`](../CHANGELOG.ru.md) — пользовательская история изменений (EN / RU).

## 2. Дизайн-макеты (`design/`)
- [`design/ui-options.html`](../design/ui-options.html) — интерактивный HTML-макет главного окна (Варианты A–F, переключатель Neutral Canvas ↔ Dynamic Material You, Dark/Light, DnD, превью TG/IG/Pinterest, клавиатура + `?`). **Утверждён Вариант F («Platform Lab» / «Примерка на площадке»).**

## 3. Планируемая структура кода (со Стадии 1–2)
- `apps/desktop/` — Flutter Desktop приложение (Linux, Windows, macOS), экраны, ViewModels, `lib/l10n/app_en.arb`, `app_ru.arb`.
- `packages/domain/` — чистый Dart: модели, кластеризация, стейт-машина публикаций, интерфейсы адаптеров.
- `packages/design_system/` — `AppTheme.create` (M3 + Neutral/Dynamic), `AppMotion`, общие M3-компоненты.
- `packages/storage/` — SQLite + `SecretVault`.
- `packages/ai_client/` — OpenAI-совместимый клиент локального VLM (Ollama / `llama-server`).
- `packages/platforms/` — `TelegramPublisher`, `InstagramPublisher` + `MediaStagingProvider` (`CloudflareR2Staging`, `CloudflaredTunnelStaging`), `PinterestPublisher`.
- `native/media_core/` — Rust FFI crate (EXIF, чистка GPS, CPU-миниатюры, кроп/рамки, SHA-256/pHash, SigLIP ONNX).
- `tool/check_workspace.py` — автоматическая проверка границ пакетов, правил `design_system` и ключей l10n.
