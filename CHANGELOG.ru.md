# История изменений

Все заметные для пользователя изменения **FinePost** фиксируются в этом файле.

## [Unreleased]

### Добавлено
- Инициализация проекта, правила разработки, архитектурная спецификация, памятка по настройке API-ключей и интерактивный HTML-макет интерфейса (утверждён Вариант F — «Примерка на площадке» / Platform Lab).
- Стадия 1 — каркас Dart Pub Workspace (`apps/desktop`, чистый Dart `packages/domain`, дизайн-система Material 3 `packages/design_system` с режимами Neutral Canvas ↔ Dynamic Material You и Dark/Light, каркасы адаптеров, `tool/check_workspace.py`), полная локализация EN/RU и десктопная UI-оболочка Варианта F (клавиатурная навигация и справка `?`, drag-and-drop между группами, живой ползунок автогруппировки, примерка Telegram/Instagram/Pinterest в режимах `Phone`/`Wide` и идемпотентный частичный ретрай публикации).
- Стадия 2 — CPU-only Rust-ядро `native/media_core` и Dart FFI-мост `packages/media_core`: импорт реальных файлов и папок (JPEG/PNG/WebP без `.jxl`), чтение EXIF и чистка GPS по умолчанию, поиск дубликатов по SHA-256 и 64-bit dHash, быстрые SIMD CPU-миниатюры, экспорт под Instagram (`crop_4_5`/`1:1`/`1.91:1`/`fit_white`/`fit_blur`), in-memory JPEG ≤768 px для VLM, CPU-only ONNX SigLIP с загрузкой весов по запросу в Settings и быстрым визуальным фоллбэком, адаптация Dynamic Material You от реальных фото, перестановка кадров (DnD + кнопки) и слияние/разделение/разблокировка групп.
