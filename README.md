<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/hero-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/hero-light.svg">
  <img src="docs/assets/hero-dark.svg" width="100%" alt="FinePost — локальная тёмная комната и пульт выкладки для Telegram, Instagram и Pinterest">
</picture>

<br/>

![Platforms](https://img.shields.io/badge/Linux%20%7C%20Windows%20%7C%20macOS-181A20?style=flat-square)
[![Flutter](https://img.shields.io/badge/Flutter%203.41%2B-02569B?style=flat-square&logo=flutter&logoColor=white)](https://flutter.dev)
[![Rust](https://img.shields.io/badge/Rust-CPU%20media__core-E59855?style=flat-square&logo=rust&logoColor=141210)](https://www.rust-lang.org)
[![Material 3](https://img.shields.io/badge/Material%20You-Neutral%20%2F%20Dynamic-6B422D?style=flat-square)](https://m3.material.io)
![Local AI](https://img.shields.io/badge/Local%20AI-Ollama%20%2F%20OpenAI%20API-6D28D9?style=flat-square)
![Telemetry](https://img.shields.io/badge/телеметрия-ноль-059669?style=flat-square)

<br/>

[Три площадки](#-одна-съёмка--три-нативных-мира) · [Два холста](#-два-настроения-одна-клавиша) · [Пайплайн](#-от-карты-памяти-до-ленты) · [Клавиши](#-клавиатура-как-в-тёмной-комнате) · [Сборка](#-сборка-и-инженерная-часть) · [API-гайд](docs/API_SETUP.md) · [English](README.en.md)

</div>

<br/>

> *Вы возвращаетесь со съёмки с сотней кадров. Telegram ждёт альбом и несжатые оригиналы в комментариях, Instagram — карусель 4:5 без отрезанных горизонтов, Pinterest — заголовок и правильную доску.*
> ***FinePost*** *превращает час возни в трёх вкладках в один спокойный вечерний ритуал — полностью локально, на вашем столе.*

> [!NOTE]
> **Честный статус MVP:** все этапы MVP (студия **Platform Lab**, CPU-only Rust-ядро `native/media_core`, автогруппировка, локальная SQLite, `SecretVault`, локальный VLM-клиент Ollama / OpenAI API, движок публикации `PublishEngine` с адаптерами Telegram / Instagram + R2 / `cloudflared` / Pinterest v5, частичный ретрай и кроссплатформенная упаковка) реализованы и проверены на **Linux x64** на локальных mock-HTTP/process и UI/a11y тестах. Живые внешние API соцсетей, второй ПК (AMD Cezanne) и нативный запуск сборок под Windows и macOS (автоматизированных в CI) требуют проверки на реальном окружении владельца.

<br/>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/metrics-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/metrics-light.svg">
    <img src="docs/assets/metrics-dark.svg" width="100%" alt="0 пробуждений dGPU, перегруппировка менее 5 мс в RAM, 100% удаление GPS по умолчанию, 0 облаков и телеметрии">
  </picture>
</p>

---

## 🌐 Одна съёмка — три нативных мира

Каждая площадка говорит на своём языке — и FinePost не усредняет посты под общий знаменатель. Один и тот же кадр сразу примеряется и готовится под правила каждой платформы:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/triptych-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/triptych-light.svg">
    <img src="docs/assets/triptych-dark.svg" width="100%" alt="Один кадр в трёх форматах: Telegram с оригиналами в комментариях, Instagram 4:5 карусель с удалением R2 в finally, Pinterest пин с подбором доски">
  </picture>
</p>

- **Telegram** — одиночные фото, альбомы до 10 кадров и текстовые заметки. Если включён тумблер оригиналов, FinePost ловит авто-форвард в привязанной группе обсуждений и прикрепляет исходники документами без пережатия, заранее проверяя лимит **50 МБ** стандартного Bot API.
- **Instagram** — работает через **Instagram Login API** без привязки Facebook Page. Кропы `4:5` / `1:1` / `1.91:1` или бережное вписывание `Fit White` / `Fit Blur`; временные файлы в **Cloudflare R2** удаляются сразу в `finally` (+ резерв Lifecycle 24 ч), либо работает локальный туннель `cloudflared`.
- **Pinterest** — обложка или отдельные пины для каждого кадра, видео и подбор доски. Фото отправляются напрямую через API v5, для крупных изображений может понадобиться временная ссылка. [Что хранится локально и передаётся ИИ](PRIVACY.md).

> Пошаговая памятка по получению всех токенов и настройке R2 / `cloudflared` / Ollama — в **[docs/API_SETUP.md](docs/API_SETUP.md)**.

---

## 🎨 Два настроения, одна клавиша

Когда проверяешь тени и баланс белого — интерфейс должен исчезнуть и стать **строгим ахроматическим серым**. Когда разбираешь закатную съёмку — приятно, когда всё окно мягко откликается её светом. В FinePost оба мира живут в одном нажатии <kbd>m</kbd> (в тёмной и светлой темах):

<p align="center">
  <img src="docs/assets/canvas-comparison.svg" width="100%" alt="Сравнение Neutral Canvas с RGB-гистограммой и ахроматическими поверхностями против Dynamic Material You с адаптивной палитрой от активного фото">
</p>

---

## 🎞️ От карты памяти до ленты

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/pipeline-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/pipeline-light.svg">
    <img src="docs/assets/pipeline-dark.svg" width="100%" alt="35-мм плёнка пайплайна: 01A Индексация на CPU -> 02A Курация в Platform Lab -> 03A Локальный VLM -> 04A Безопасная публикация">
  </picture>
</p>

<table>
<tr>
<td width="50%" valign="top">

### 📷 Живая автогруппировка в RAM
Загрузите папку `JPEG` / `PNG` / `WebP` — Rust-ядро снимет EXIF, `SHA-256`, 64-битный `dHash` и визуальные векторы (гистограмма или опциональный **SigLIP ONNX**). Двигайте ползунок чувствительности, и серии перестроятся за миллисекунды прямо в памяти; если кадр уже выходил раньше, сработает защита от дублей.

</td>
<td width="50%" valign="top">

### 🦀 Тишина на гибридном ноутбуке
Вся работа с пикселями — миниатюры, кроп, рамки, EXIF и инференс SigLIP — крутится в CPU-only крейте `native/media_core` на `rayon`. В процессе нет `CUDA` и `Vulkan`, поэтому при обычном просмотре фото дискретная GPU не просыпается и кулеры молчат.

</td>
</tr>
<tr>
<td valign="top">

### 🧠 Локальный ИИ под вашим контролем
Подключается к **Ollama** (`127.0.0.1:11434/v1`) или `llama-server` с компактными VLM (**Gemma 4 Edge**, **Qwen3-VL**). Сжимает до 4 кадров в памяти до `≤768 px`, ставит задачи строго по одной, отменяет по <kbd>Esc</kbd> и перегенерирует отдельную площадку или только хештеги, не затирая ваши правки.

</td>
<td valign="top">

### 🔁 Частичный ретрай и приватность
Статус публикации ведётся отдельно по каждой площадке: если Instagram отвалился по сети, **Retry Failed Only** доотправит *только* его без дублей в Telegram. Координаты GPS удаляются по умолчанию, а ключи лежат в системном **Keyring** или локальном `vault.enc` (`AES-256-GCM`, `0600`).

</td>
</tr>
</table>

---

## ⌨️ Клавиатура как в тёмной комнате

Внизу окна нет навязчивой полосы подсказок — нажмите <kbd>?</kbd> или кнопку **Keys**, чтобы открыть оверлей. Полный паритет между клавиатурой и мышью.

| Клавиши | Действие | Клавиши | Действие |
| --- | --- | --- | --- |
| <kbd>j</kbd> / <kbd>k</kbd> · <kbd>↓</kbd> / <kbd>↑</kbd> | Следующая / предыдущая серия | <kbd>g</kbd> | Сгенерировать подписи локальным ИИ |
| <kbd>l</kbd> / <kbd>h</kbd> · <kbd>→</kbd> / <kbd>←</kbd> | Следующий / предыдущий кадр | <kbd>p</kbd> | Опубликовать или повторить упавшие |
| <kbd>Tab</kbd> / <kbd>Shift+Tab</kbd> | Переход фокуса по элементам | <kbd>m</kbd> | **Neutral Canvas** ↔ **Dynamic Material You** |
| <kbd>1</kbd>–<kbd>3</kbd>, <kbd>[</kbd> / <kbd>]</kbd>, <kbd>Ctrl+Tab</kbd> | Переключить площадку на сцене | <kbd>c</kbd> | Назначить обложку серии |
| <kbd>/</kbd> | Поиск по сериям | <kbd>Esc</kbd> | Закрыть диалог, снять фокус или отменить ИИ / публикацию |
| <kbd>?</kbd> | Открыть / закрыть справку | | |

---

## 🛠 Сборка и инженерная часть

Быстрый старт из исходников (**Flutter 3.41+ / Dart 3.11+**, **Rust 1.92+** edition 2024, **Python 3**):

```bash
flutter pub get
cargo build --release --locked --manifest-path native/media_core/Cargo.toml
cd apps/desktop && flutter gen-l10n && flutter run -d linux   # или windows / macos
```

После запуска проверьте в **Settings**, что отображаются **SQLite ready** и **CPU-only native core**.

<details>
<summary><b>Зависимости по ОС и сборка релизных бандлов (Linux · Windows · macOS)</b></summary>

<br/>

| ОС | Зависимости окружения | Релизная сборка и нативные библиотеки |
| --- | --- | --- |
| **Linux x64** | Debian/Ubuntu: `sudo apt install clang cmake ninja-build pkg-config g++ libgtk-3-dev liblzma-dev libsqlite3-dev`. Для системного keyring: `libsecret-tools` и Secret Service. | `./tool/build_linux.sh` (или `flutter build linux --release`) — CMake кладёт `libfinepost_media_core.so`, `data/app_icon.png`, `.desktop` и иконки `hicolor` в бандл; скрипт проверяет `ldd` и собирает `.tar.gz`. |
| **Windows x64** | Visual Studio (**Desktop development with C++**), Windows SDK, Rust MSVC, режим разработчика (symlink плагинов). | `finepost_media_core.dll` копируется CMake автоматически. Перед сборкой пробросьте проверенную `sqlite3.dll` в PowerShell (ниже), затем `flutter build windows --release`. |
| **macOS arm64** | Xcode + Command Line Tools, CocoaPods, нативные Apple Silicon Flutter и Rust (`libsqlite3` встроен в macOS). | `FLUTTER_XCODE_EXCLUDED_ARCHS=x86_64 flutter build macos --release`, затем `python3 tool/package_release.py package --target macos-arm64 --version <ver> --out-dir dist` встроит `libfinepost_media_core.dylib` в `Contents/Frameworks/` и подпишет `.app`. |

PowerShell на Windows перед сборкой или тестами `packages/storage`:

```powershell
$env:FINEPOST_SQLITE3_DLL = python tool/package_release.py fetch-windows-sqlite --out-dir "$env:TEMP\finepost-sqlite"
$env:PATH = "$(Split-Path $env:FINEPOST_SQLITE3_DLL);$env:PATH"
```

</details>

<details>
<summary><b>Релизные архивы и GitHub Actions CI/CD</b></summary>

<br/>

Пайплайны [`.github/workflows/ci.yml`](.github/workflows/ci.yml) и [`.github/workflows/release.yml`](.github/workflows/release.yml) проверяют границы модулей, форматирование, локализации, Rust- и Dart/Flutter-тесты, собирают переносимые архивы, сверяют `SHA256SUMS.txt` и выпускают build provenance attestation:

| Платформа | Архив | Состав и автоматические проверки |
| --- | --- | --- |
| **Linux x64** | `finepost-<ver>-linux-x64.tar.gz` | Bundle с `finepost_desktop`, `lib/libfinepost_media_core.so`, `data/app_icon.png`, `.desktop` и иконками `hicolor`; `ldd`-гейт без пропавших и GPU-библиотек + smoke-тест `fp_version()`. |
| **Windows x64** | `finepost-<ver>-windows-x64.zip` | Portable-архив с `finepost_desktop.exe`, `finepost_media_core.dll`, `SHA3-256`-проверенной `sqlite3.dll` и MSVC CRT (`msvcp140.dll`, `vcruntime140.dll`, `vcruntime140_1.dll`); изолированный smoke-тест DLL. |
| **macOS arm64** | `finepost-<ver>-macos-arm64.tar.gz` | `finepost_desktop.app` с `Contents/Frameworks/libfinepost_media_core.dylib`, проверкой `lipo` (arm64) и `codesign --verify --deep --strict` *(ad-hoc для CI; для публичной дистрибуции нужны Developer ID и notarization)*. |

</details>

<details>
<summary><b>Локальные проверки и запуск тестов</b></summary>

<br/>

```bash
python3 tool/check_workspace.py
python3 tool/package_release.py check-version
python3 -m unittest -v tool/test_check_workspace.py tool/test_package_release.py
dart format --output=none --set-exit-if-changed apps packages
flutter analyze --no-pub
(cd native/media_core && cargo fmt --check && cargo clippy --locked --all-targets -- -D warnings && cargo test --locked)
```

| Команда | Каталоги workspace |
| --- | --- |
| `dart test -r compact` | `packages/domain`, `packages/media_core`, `packages/storage`, `packages/ai_client`, `packages/platforms` |
| `flutter test --no-pub -r failures-only` | `packages/design_system`, `apps/desktop` |

</details>

<details>
<summary><b>Локальные данные, SecretVault и приватность</b></summary>

<br/>

Исходные фотографии не перемещаются и не перезаписываются. База `finepost.sqlite` хранит только метаданные, пути, черновики, эмбеддинги, историю и настройки:

| ОС | Каталог данных | Резервный путь / примечание |
| --- | --- | --- |
| **Linux** | `$XDG_DATA_HOME/finepost` | `$HOME/.local/share/finepost` |
| **Windows** | `%APPDATA%\finepost` | `%USERPROFILE%\AppData\Roaming\finepost` |
| **macOS** | `$HOME/Library/Application Support/finepost` | В App Sandbox `$HOME` указывает на контейнер приложения |

- **Ключи:** `SecretVault` использует Linux Secret Service (`secret-tool`), Windows Credential Manager или macOS Keychain; при недоступности автоматически включает локальный `AES-256-GCM` (`vault.enc` + `vault.key` `0600`).
- **EXIF:** GPS вычищается при экспорте по умолчанию; отправка модели камеры/объектива в ИИ-промпт включается вручную.

</details>

<details>
<summary><b>Стек технологий, структура репозитория и ссылки</b></summary>

<br/>

| Слой | Технологии |
| --- | --- |
| **Desktop UI** | Flutter 3.41+ / Dart 3.11+, Material Design 3, `AppMotion`, локализация EN/RU |
| **Медиаядро** | Rust (`native/media_core` FFI): `kamadak-exif`, `fast_image_resize`, `image`, `rayon`, `sha2`, `ort` (CPU EP) |
| **Хранилище** | SQLite 3 (WAL, 9 таблиц, `Float32`-эмбеддинги), OS Keyring + `AES-256-GCM` |
| **Локальный ИИ** | OpenAI-совместимый `/v1/chat/completions` (Ollama, `llama-server`), очередь `concurrency = 1` |

```text
.github/workflows/       GitHub Actions: ci.yml и release.yml (Linux, Windows, macOS)
apps/desktop/            Flutter Desktop: Platform Lab, History, Settings, l10n EN/RU
packages/
  domain/                Чистый Dart: модели, кластеризация, стейт-машина, контракты
  design_system/         Material 3 (Neutral/Dynamic), AppMotion, общие виджеты
  media_core/            Dart FFI-мост к Rust и загрузчик весов SigLIP ONNX
  storage/               SQLite-репозиторий и SecretVault (Keyring + AES-256-GCM)
  ai_client/             Локальный VLM-клиент (Ollama / OpenAI-совместимый API)
  platforms/             Адаптеры Telegram, Instagram (+ R2/cloudflared), Pinterest
native/media_core/       CPU-only Rust crate (cdylib/rlib) и нативные тесты
docs/                    API_SETUP.md, PROJECT_MAP.md и визуальные ассеты
tool/                    check_workspace.py, package_release.py, build_linux.sh и тесты
```

- [docs/API_SETUP.md](docs/API_SETUP.md) — настройка Telegram, Instagram, R2, `cloudflared`, Pinterest и Ollama
- [CHANGELOG.ru.md](CHANGELOG.ru.md) · [CHANGELOG.md](CHANGELOG.md) — история изменений (RU / EN)
- [README.en.md](README.en.md) — English version

</details>

<br/>

<div align="center">

<img src="docs/assets/app-icon.svg" width="32" height="32" alt="FinePost">

<sub>Сделано для фотографов и авторов, которые держат свои негативы — и свои ключи — на собственном столе.</sub>

</div>
