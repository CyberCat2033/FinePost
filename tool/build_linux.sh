#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="${ROOT}/dist"
VERSION=""
SKIP_PUB=0
SKIP_PACKAGE=0

usage() {
  cat <<'EOF'
Usage: tool/build_linux.sh [options]

Builds FinePost for Linux x64 (Rust CPU media_core + Flutter release bundle),
checks shared-library deps (no missing libs, no GPU runtime linkage), and
optionally packages + smoke-verifies a portable .tar.gz archive.

Options:
  --out-dir <dir>   Output directory for release archive (default: ./dist)
  --version <ver>   Archive version string (default: workspace version)
  --no-pub          Skip `flutter pub get --enforce-lockfile`
  --no-package      Build and check bundle only; skip .tar.gz packaging
  -h, --help        Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --out-dir)
      OUT_DIR="$2"
      shift 2
      ;;
    --version)
      VERSION="$2"
      shift 2
      ;;
    --no-pub)
      SKIP_PUB=1
      shift
      ;;
    --no-package)
      SKIP_PACKAGE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

cd "$ROOT"

echo "==> Checking workspace version parity"
BASE_VERSION="$(python3 tool/package_release.py check-version --print-version)"
if [[ -z "$VERSION" ]]; then
  VERSION="$BASE_VERSION"
fi

echo "==> Building CPU-only Rust native/media_core (release)"
cargo build --release --locked --manifest-path native/media_core/Cargo.toml

echo "==> Auditing libfinepost_media_core.so (no missing or GPU deps)"
python3 tool/package_release.py check-linux-deps \
  --binary native/media_core/target/release/libfinepost_media_core.so

if [[ "$SKIP_PUB" -eq 0 ]]; then
  echo "==> Resolving Dart workspace dependencies"
  flutter pub get --enforce-lockfile
fi

echo "==> Generating localizations and building Linux desktop release bundle"
BUILD_FLAGS=(--release)
if [[ "$SKIP_PUB" -eq 1 ]]; then
  BUILD_FLAGS+=(--no-pub)
fi
(
  cd apps/desktop
  flutter gen-l10n
  flutter build linux "${BUILD_FLAGS[@]}"
)

BUNDLE_DIR="${ROOT}/apps/desktop/build/linux/x64/release/bundle"
DESKTOP_FILE="${BUNDLE_DIR}/share/applications/dev.finepost.finepost_desktop.desktop"
if command -v desktop-file-validate >/dev/null 2>&1 && [[ -f "$DESKTOP_FILE" ]]; then
  echo "==> Validating desktop entry"
  desktop-file-validate "$DESKTOP_FILE"
fi

if [[ "$SKIP_PACKAGE" -eq 0 ]]; then
  echo "==> Packaging and verifying finepost-${VERSION}-linux-x64.tar.gz"
  python3 tool/package_release.py package \
    --target linux-x64 \
    --version "$VERSION" \
    --out-dir "$OUT_DIR"
  python3 tool/package_release.py verify-archive \
    --target linux-x64 \
    --archive "${OUT_DIR}/finepost-${VERSION}-linux-x64.tar.gz"
fi

echo "Done. Bundle: ${BUNDLE_DIR}"
