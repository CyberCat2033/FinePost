<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/hero-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/hero-light.svg">
  <img src="docs/assets/hero-dark.svg" width="100%" alt="FinePost — local-first darkroom and multi-platform publishing studio for Telegram, Instagram, and Pinterest">
</picture>

<br/>

![Platforms](https://img.shields.io/badge/Linux%20%7C%20Windows%20%7C%20macOS-181A20?style=flat-square)
[![Flutter](https://img.shields.io/badge/Flutter%203.41%2B-02569B?style=flat-square&logo=flutter&logoColor=white)](https://flutter.dev)
[![Rust](https://img.shields.io/badge/Rust-CPU%20media__core-E59855?style=flat-square&logo=rust&logoColor=141210)](https://www.rust-lang.org)
[![Material 3](https://img.shields.io/badge/Material%20You-Neutral%20%2F%20Dynamic-6B422D?style=flat-square)](https://m3.material.io)
![Local AI](https://img.shields.io/badge/Local%20AI-Ollama%20%2F%20OpenAI%20API-6D28D9?style=flat-square)
![Telemetry](https://img.shields.io/badge/telemetry-zero-059669?style=flat-square)

<br/>

[Three Channels](#-one-shoot-three-native-worlds) · [Two Canvases](#-two-moods-one-keypress) · [Pipeline](#-from-memory-card-to-feed) · [Shortcuts](#-darkroom-keyboard-choreography) · [Build](#-build--engineering-details) · [API Guide (RU)](docs/API_SETUP.md) · [Русский](README.md)

</div>

<br/>

> *You come home from a shoot with a hundred frames. Telegram wants an album plus uncompressed originals in the comments, Instagram wants a crisp 4:5 carousel without chopped horizons, and Pinterest wants a title and the right board.*
> ***FinePost*** *turns an hour of juggling browser tabs into one calm evening ritual — strictly local, right on your desk.*

> [!NOTE]
> **Honest MVP status:** all MVP stages (the **Platform Lab** studio, CPU-only Rust core `native/media_core`, auto-grouping, local SQLite storage, `SecretVault`, local VLM captioning via Ollama / OpenAI API, live `PublishEngine` with Telegram / Instagram + R2 / `cloudflared` / Pinterest v5 adapters, partial retry, and cross-platform packaging) are implemented and verified on **Linux x64** using local mock-HTTP/process and UI/a11y suites. Live external social APIs, the secondary AMD Cezanne laptop, and live Windows/macOS hardware runs (automated in CI) remain to be validated on real environments.

<br/>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/metrics-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/metrics-light.svg">
    <img src="docs/assets/metrics-dark.svg" width="100%" alt="0 dGPU wakeups, under 5 ms RAM re-clustering, 100 percent GPS stripped by default, 0 clouds and telemetry">
  </picture>
</p>

---

## 🌐 One Shoot, Three Native Worlds

Every social platform speaks a different visual language — FinePost never flattens your work to the lowest common denominator. One shoot adapts natively to all three channels at once:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/triptych-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/triptych-light.svg">
    <img src="docs/assets/triptych-dark.svg" width="100%" alt="One golden-hour photo prepared simultaneously for Telegram with original comment replies, Instagram 4:5 carousel with R2 cleanup, and Pinterest pin with matched board">
  </picture>
</p>

- **Telegram** — single frames, 2–10 photo albums, and text-only posts. Enable originals in comments and FinePost catches the automatic forward in the linked discussion group to attach uncompressed documents, pre-checking the standard Bot API **50 MB** per-file cap.
- **Instagram** — powered by **Instagram Login API** with no Facebook Page required. Supports `4:5` / `1:1` / `1.91:1` crops or full-frame `Fit White` / `Fit Blur`; ephemeral **Cloudflare R2** objects are deleted immediately in `finally` (+ 24h lifecycle net), or use an optional `cloudflared` quick tunnel.
- **Pinterest** — direct **API v5** uploads via `image_base64` (no external hosting), group cover or all frames as separate pins, dedicated SEO title, locally cached boards for VLM matching, and explicit **Trial / Standard** access indicators.

> Step-by-step credential setup for Telegram, Instagram, Cloudflare R2, `cloudflared`, Pinterest, and Ollama lives in **[docs/API_SETUP.md](docs/API_SETUP.md)** (Russian).

---

## 🎨 Two Moods, One Keypress

When judging shadows and white balance, the interface should disappear into **true achromatic darkroom gray**. When sorting a warm sunset shoot, it feels alive to let the workspace echo its palette. FinePost gives you both in a single tap of <kbd>m</kbd> (Dark and Light supported):

<p align="center">
  <img src="docs/assets/canvas-comparison.svg" width="100%" alt="Neutral Canvas with RGB histogram and chroma-0 surfaces beside Dynamic Material You tinted from the active golden-hour photo">
</p>

---

## 🎞️ From Memory Card to Feed

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/pipeline-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/pipeline-light.svg">
    <img src="docs/assets/pipeline-dark.svg" width="100%" alt="35mm filmstrip pipeline: 01A Rust CPU Ingest -> 02A Platform Lab Curation -> 03A Local VLM -> 04A Safe Publishing">
  </picture>
</p>

<table>
<tr>
<td width="50%" valign="top">

### 📷 Instant RAM Auto-Grouping
Drop a folder of `JPEG`, `PNG`, or `WebP` files — the Rust core extracts EXIF, `SHA-256`, 64-bit `dHash`, and visual vectors (instant histogram or optional **SigLIP ONNX**). Slide the sensitivity handle to re-cluster shoots in milliseconds in RAM, with built-in duplicate warnings for previously published frames.

</td>
<td width="50%" valign="top">

### 🦀 Silent on Hybrid Laptops
Every pixel operation — thumbnails, aspect crops, borders, EXIF, and SigLIP inference — runs in the CPU-only Rust crate `native/media_core` with `rayon`. Zero `CUDA` or `Vulkan` linkage means routine browsing leaves a discrete laptop GPU asleep and fans quiet.

</td>
</tr>
<tr>
<td valign="top">

### 🧠 Local AI Under Your Roof
Talks to **Ollama** (`127.0.0.1:11434/v1`) or `llama-server` running compact VLMs like **Gemma 4 Edge** or **Qwen3-VL**. Resizes up to 4 representative frames in memory to `≤768 px`, runs a strict serial queue with instant <kbd>Esc</kbd> cancel, and regenerates a single platform or hashtags only without overwriting your edits.

</td>
<td valign="top">

### 🔁 Partial Retry & Privacy First
Independent per-platform state machines ensure **Retry Failed Only** retries *only* a failed channel without ever double-posting successful ones. GPS tags are stripped on export by default, and credentials stay inside your OS **Keyring** or local `AES-256-GCM` `vault.enc` (`0600`).

</td>
</tr>
</table>

---

## ⌨️ Darkroom Keyboard Choreography

Zero permanent hint strips cluttering the window — hit <kbd>?</kbd> or **Keys** whenever you want the overlay. Full parity between keyboard and mouse.

| Keys | Action | Keys | Action |
| --- | --- | --- | --- |
| <kbd>j</kbd> / <kbd>k</kbd> · <kbd>↓</kbd> / <kbd>↑</kbd> | Next / previous shoot | <kbd>g</kbd> | Generate local AI captions |
| <kbd>l</kbd> / <kbd>h</kbd> · <kbd>→</kbd> / <kbd>←</kbd> | Next / previous frame | <kbd>p</kbd> | Publish or retry failed |
| <kbd>Tab</kbd> / <kbd>Shift+Tab</kbd> | Move focus between controls | <kbd>m</kbd> | **Neutral Canvas** ↔ **Dynamic Material You** |
| <kbd>1</kbd>–<kbd>3</kbd>, <kbd>[</kbd> / <kbd>]</kbd>, <kbd>Ctrl+Tab</kbd> | Switch stage preview channel | <kbd>c</kbd> | Set shoot cover |
| <kbd>/</kbd> | Filter shoots | <kbd>Esc</kbd> | Close dialog, blur input, or cancel AI / publish |
| <kbd>?</kbd> | Toggle shortcuts overlay | | |

---

## 🛠 Build & Engineering Details

Quick start from source (**Flutter 3.41+ / Dart 3.11+**, **stable Rust 1.92+** edition 2024, **Python 3**):

```bash
flutter pub get
cargo build --release --locked --manifest-path native/media_core/Cargo.toml
cd apps/desktop && flutter gen-l10n && flutter run -d linux   # or windows / macos
```

After launching, confirm **SQLite ready** and **CPU-only native core** in **Settings**.

<details>
<summary><b>Host prerequisites & release bundling (Linux · Windows · macOS)</b></summary>

<br/>

| Host | Prerequisites | Release build & native libraries |
| --- | --- | --- |
| **Linux x64** | Debian/Ubuntu: `sudo apt install clang cmake ninja-build pkg-config g++ libgtk-3-dev liblzma-dev libsqlite3-dev`. For OS keyring: `libsecret-tools` and a Secret Service provider. | `./tool/build_linux.sh` (or `flutter build linux --release`) — CMake bundles `libfinepost_media_core.so`, `data/app_icon.png`, `.desktop`, and `hicolor` icons; the script runs the `ldd` audit and verifies the `.tar.gz`. |
| **Windows x64** | Visual Studio (**Desktop development with C++**), Windows SDK, Rust MSVC toolchain, Developer Mode enabled (plugin symlinks). | CMake bundles `finepost_media_core.dll` automatically. Fetch and export a verified `sqlite3.dll` in PowerShell (below) before `flutter build windows --release`. |
| **macOS arm64** | Xcode + Command Line Tools, CocoaPods, native Apple silicon Flutter and Rust (`libsqlite3` ships with macOS). | `FLUTTER_XCODE_EXCLUDED_ARCHS=x86_64 flutter build macos --release`, then run `python3 tool/package_release.py package --target macos-arm64 --version <ver> --out-dir dist` to embed `libfinepost_media_core.dylib` in `Contents/Frameworks/` and sign the `.app`. |

PowerShell on Windows before configuring Flutter or running `packages/storage` tests:

```powershell
$env:FINEPOST_SQLITE3_DLL = python tool/package_release.py fetch-windows-sqlite --out-dir "$env:TEMP\finepost-sqlite"
$env:PATH = "$(Split-Path $env:FINEPOST_SQLITE3_DLL);$env:PATH"
```

</details>

<details>
<summary><b>Portable release packages & GitHub Actions CI/CD</b></summary>

<br/>

Workflows in [`.github/workflows/ci.yml`](.github/workflows/ci.yml) and [`.github/workflows/release.yml`](.github/workflows/release.yml) enforce workspace boundaries, formatting, l10n parity, Rust and Dart/Flutter tests, package verified portable archives, verify `SHA256SUMS.txt`, and attest build provenance:

| Platform | Archive | Bundled libraries & automated verification |
| --- | --- | --- |
| **Linux x64** | `finepost-<ver>-linux-x64.tar.gz` | Portable bundle with `finepost_desktop`, `lib/libfinepost_media_core.so`, `data/app_icon.png`, `.desktop`, and `hicolor` icons; `ldd` gate enforcing zero missing or GPU libs + `fp_version()` smoke test. |
| **Windows x64** | `finepost-<ver>-windows-x64.zip` | Portable bundle with `finepost_desktop.exe`, `finepost_media_core.dll`, `SHA3-256`-verified `sqlite3.dll`, and MSVC CRT (`msvcp140.dll`, `vcruntime140.dll`, `vcruntime140_1.dll`); isolated child-process DLL smoke test. |
| **macOS arm64** | `finepost-<ver>-macos-arm64.tar.gz` | `finepost_desktop.app` with embedded `Contents/Frameworks/libfinepost_media_core.dylib`, `lipo` arm64 verification, and `codesign --verify --deep --strict` *(ad-hoc signed in CI; public distribution requires Developer ID signing and notarization)*. |

</details>

<details>
<summary><b>Local verification & test suites</b></summary>

<br/>

```bash
python3 tool/check_workspace.py
python3 tool/package_release.py check-version
python3 -m unittest -v tool/test_check_workspace.py tool/test_package_release.py
dart format --output=none --set-exit-if-changed apps packages
flutter analyze --no-pub
(cd native/media_core && cargo fmt --check && cargo clippy --locked --all-targets -- -D warnings && cargo test --locked)
```

| Command | Workspace directories |
| --- | --- |
| `dart test -r compact` | `packages/domain`, `packages/media_core`, `packages/storage`, `packages/ai_client`, `packages/platforms` |
| `flutter test --no-pub -r failures-only` | `packages/design_system`, `apps/desktop` |

</details>

<details>
<summary><b>Local data, SecretVault & privacy guarantees</b></summary>

<br/>

Source photos are never moved or altered. `finepost.sqlite` stores only metadata, file paths, drafts, embeddings, publish history, and preferences:

| OS | Data directory | Fallback / note |
| --- | --- | --- |
| **Linux** | `$XDG_DATA_HOME/finepost` | `$HOME/.local/share/finepost` |
| **Windows** | `%APPDATA%\finepost` | `%USERPROFILE%\AppData\Roaming\finepost` |
| **macOS** | `$HOME/Library/Application Support/finepost` | App Sandbox maps `$HOME` to the app container |

- **Credentials:** `SecretVault` uses Linux Secret Service (`secret-tool`), Windows Credential Manager, or macOS Keychain, automatically falling back to local `AES-256-GCM` (`vault.enc` + `vault.key`, `0600`).
- **EXIF:** GPS coordinates are stripped on export by default; sharing camera/lens tags with local AI prompts is opt-in.

</details>

<details>
<summary><b>Tech stack, repository map & links</b></summary>

<br/>

| Layer | Technologies |
| --- | --- |
| **Desktop UI** | Flutter 3.41+ / Dart 3.11+, Material Design 3, `AppMotion`, EN/RU localization |
| **Media core** | Rust (`native/media_core` FFI): `kamadak-exif`, `fast_image_resize`, `image`, `rayon`, `sha2`, `ort` (CPU EP) |
| **Storage** | SQLite 3 (WAL, 9 tables, `Float32` embeddings), OS Keyring + `AES-256-GCM` |
| **Local AI** | OpenAI-compatible `/v1/chat/completions` (Ollama, `llama-server`), `concurrency = 1` serial queue |

```text
.github/workflows/       GitHub Actions: ci.yml and release.yml (Linux, Windows, macOS)
apps/desktop/            Flutter Desktop: Platform Lab, History, Settings, EN/RU l10n
packages/
  domain/                Pure Dart: entities, clustering, publishing state machine, contracts
  design_system/         Material 3 (Neutral/Dynamic), AppMotion, shared widgets
  media_core/            Dart FFI bridge to Rust and SigLIP ONNX weight downloader
  storage/               SQLite repository and SecretVault (Keyring + AES-256-GCM)
  ai_client/             Local VLM client (Ollama / OpenAI-compatible API)
  platforms/             Telegram, Instagram (+ R2/cloudflared), and Pinterest adapters
native/media_core/       CPU-only Rust crate (cdylib/rlib) and native tests
docs/                    API_SETUP.md, PROJECT_MAP.md, and visual assets
tool/                    check_workspace.py, package_release.py, build_linux.sh, and unit tests
```

- [docs/API_SETUP.md](docs/API_SETUP.md) — setup guide for Telegram, Instagram, R2, `cloudflared`, Pinterest, and Ollama (Russian)
- [CHANGELOG.md](CHANGELOG.md) · [CHANGELOG.ru.md](CHANGELOG.ru.md) — release history (EN / RU)
- [README.md](README.md) — Русская версия

</details>

<br/>

<div align="center">

<img src="docs/assets/app-icon.svg" width="32" height="32" alt="FinePost">

<sub>Built for photographers and creators who keep their negatives — and their keys — on their own desk.</sub>

</div>
