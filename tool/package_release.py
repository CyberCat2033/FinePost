#!/usr/bin/env python3
"""FinePost CI/CD helper: version checks, SQLite verification, packaging, and checksums."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile
import urllib.request
import zipfile

SQLITE_WIN_X64_VERSION = "3.55.0"
SQLITE_WIN_X64_URL = "https://www.sqlite.org/2026/sqlite-dll-win-x64-3550000.zip"
SQLITE_WIN_X64_SHA3_256 = (
    "5f7a30b2c16df8173222e9f2d32713ee894c0b8bc71e378d5880043ed3820a14"
)

SEMVER_RE = re.compile(r"^(\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?)$")
TAG_RE = re.compile(r"^v(\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?)$")
PUBSPEC_VERSION_RE = re.compile(r"^version\s*:\s*['\"]?([^\s'\"#]+)['\"]?")
CARGO_VERSION_RE = re.compile(r'^version\s*=\s*"([^"]+)"')
CHANGELOG_HEADING_RE = re.compile(r"^##\s+\[([^\]]+)\](?:\s*-\s*.*)?$")

FORBIDDEN_LINUX_GPU_LIBS = (
    "libcuda",
    "libnvidia",
    "libvulkan",
    "libopencl",
    "libhip",
    "librocm",
)

LINUX_REQUIRED_FILES = (
    "install-kind",
    "finepost_desktop",
    "lib/libfinepost_media_core.so",
    "lib/libflutter_linux_gtk.so",
    "lib/libapp.so",
    "data/icudtl.dat",
    "data/app_icon.png",
    "share/applications/dev.finepost.finepost_desktop.desktop",
    "share/icons/hicolor/256x256/apps/dev.finepost.finepost_desktop.png",
    "share/icons/hicolor/scalable/apps/dev.finepost.finepost_desktop.svg",
)

WINDOWS_VC_REDIST_DLLS = (
    "msvcp140.dll",
    "vcruntime140.dll",
    "vcruntime140_1.dll",
)

WINDOWS_REQUIRED_FILES = (
    "install-kind",
    "finepost_desktop.exe",
    "finepost_media_core.dll",
    "sqlite3.dll",
    "flutter_windows.dll",
    "data/app.so",
    "data/icudtl.dat",
    *WINDOWS_VC_REDIST_DLLS,
)

MACOS_REQUIRED_FILES = (
    "finepost_desktop.app/Contents/Resources/install-kind",
    "finepost_desktop.app/Contents/MacOS/finepost_desktop",
    "finepost_desktop.app/Contents/Frameworks/libfinepost_media_core.dylib",
)

MACOS_REQUIRED_DIRS = (
    "finepost_desktop.app/Contents/Frameworks/App.framework",
    "finepost_desktop.app/Contents/Frameworks/FlutterMacOS.framework",
)

INSTALL_KINDS = {
    "linux-x64": "linux-tarball",
    "windows-x64": "windows-portable",
    "macos-arm64": "macos-tarball",
}

TARGET_EXTENSIONS = {
    "windows-x64-setup": ".exe",
    "linux-x64": ".tar.gz",
    "windows-x64": ".zip",
    "macos-arm64": ".tar.gz",
}

NATIVE_SMOKE_SNIPPET = """
import ctypes, json, os, sys
from pathlib import Path

lib_path = Path(sys.argv[1]).resolve()
handle = os.add_dll_directory(str(lib_path.parent)) if (os.name == "nt" and hasattr(os, "add_dll_directory")) else None
try:
    lib = ctypes.CDLL(str(lib_path))
    lib.fp_version.restype = ctypes.c_void_p
    lib.fp_free_string.argtypes = [ctypes.c_void_p]
    ptr = lib.fp_version()
    if not ptr:
        raise SystemExit("fp_version() returned NULL")
    try:
        payload = json.loads(ctypes.string_at(ptr).decode("utf-8"))
    finally:
        lib.fp_free_string(ctypes.c_void_p(ptr))
finally:
    if handle is not None:
        handle.close()
print(json.dumps(payload))
"""

SQLITE_SMOKE_SNIPPET = """
import ctypes, os, sys
from pathlib import Path

dll_path = Path(sys.argv[1]).resolve()
handle = os.add_dll_directory(str(dll_path.parent)) if (os.name == "nt" and hasattr(os, "add_dll_directory")) else None
try:
    lib = ctypes.CDLL(str(dll_path))
    lib.sqlite3_libversion.restype = ctypes.c_char_p
    raw = lib.sqlite3_libversion()
finally:
    if handle is not None:
        handle.close()
print(raw.decode("utf-8") if raw else "")
"""


class ReleaseError(RuntimeError):
    """Expected validation or packaging error reported cleanly to stderr."""


def default_root() -> Path:
    return Path(__file__).resolve().parents[1]


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(65536), b""):
            digest.update(chunk)
    return digest.hexdigest()


def sha3_256_file(path: Path) -> str:
    digest = hashlib.sha3_256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(65536), b""):
            digest.update(chunk)
    return digest.hexdigest()


def parse_pubspec_version(pubspec_path: Path) -> str:
    if not pubspec_path.is_file():
        raise ReleaseError(f"Missing pubspec: {pubspec_path}")
    for line in pubspec_path.read_text(encoding="utf-8").splitlines():
        match = PUBSPEC_VERSION_RE.match(line.strip())
        if match:
            raw = match.group(1)
            normalized = raw.split("+", 1)[0]
            if not SEMVER_RE.match(normalized):
                raise ReleaseError(f"Invalid pubspec version '{raw}' in {pubspec_path}")
            return normalized
    raise ReleaseError(f"No version field found in {pubspec_path}")


def parse_cargo_version(cargo_path: Path) -> str:
    if not cargo_path.is_file():
        raise ReleaseError(f"Missing Cargo.toml: {cargo_path}")
    in_package = False
    for raw_line in cargo_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.split("#", 1)[0].strip()
        if not line:
            continue
        if line.startswith("[") and line.endswith("]"):
            in_package = line == "[package]"
            continue
        if in_package:
            match = CARGO_VERSION_RE.match(line)
            if match:
                version = match.group(1)
                if not SEMVER_RE.fullmatch(version):
                    raise ReleaseError(f"Invalid Cargo.toml version '{version}' in {cargo_path}")
                return version
    raise ReleaseError(f"No [package] version found in {cargo_path}")


def validate_version(version: str) -> str:
    if not SEMVER_RE.fullmatch(version):
        raise ReleaseError(f"Invalid version '{version}'. Expected X.Y.Z or X.Y.Z-prerelease.")
    return version


def append_github_file(path: Path, lines: list[str]) -> None:
    with path.open("a", encoding="utf-8") as handle:
        for line in lines:
            handle.write(f"{line}\n")


def run_checked(cmd: list[str], *, label: str, timeout: int = 60) -> str:
    try:
        result = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            check=False,
            timeout=timeout,
        )
    except subprocess.TimeoutExpired as exc:
        raise ReleaseError(f"{label} timed out after {timeout}s") from exc
    if result.returncode != 0:
        details = (result.stderr or result.stdout).strip()
        raise ReleaseError(f"{label} failed (exit {result.returncode}): {details}")
    return result.stdout


def cmd_check_version(args: argparse.Namespace) -> int:
    root = args.root.resolve()
    pubspec_ver = parse_pubspec_version(root / "apps/desktop/pubspec.yaml")
    cargo_ver = parse_cargo_version(root / "native/media_core/Cargo.toml")
    if pubspec_ver != cargo_ver:
        raise ReleaseError(
            f"Version mismatch: apps/desktop/pubspec.yaml has {pubspec_ver}, "
            f"native/media_core/Cargo.toml has {cargo_ver}"
        )

    tag = args.tag
    if tag is not None:
        match = TAG_RE.fullmatch(tag)
        if not match:
            raise ReleaseError(
                f"Invalid release tag '{tag}'. Expected vX.Y.Z or vX.Y.Z-prerelease."
            )
        tag_ver = match.group(1)
        if tag_ver != pubspec_ver:
            raise ReleaseError(
                f"Tag '{tag}' ({tag_ver}) does not match workspace version {pubspec_ver} "
                f"(apps/desktop/pubspec.yaml and native/media_core/Cargo.toml)"
            )

    prerelease = "-" in pubspec_ver
    if args.github_output:
        outputs = [
            f"version={pubspec_ver}",
            f"prerelease={'true' if prerelease else 'false'}",
        ]
        if tag is not None:
            outputs.append(f"tag={tag}")
        append_github_file(args.github_output, outputs)

    if args.print_version:
        print(pubspec_ver)
    else:
        print(json.dumps({"version": pubspec_ver, "prerelease": prerelease, "tag": tag}))
    return 0


def parse_changelog_sections(text: str) -> dict[str, str]:
    sections: dict[str, list[str]] = {}
    current: str | None = None
    for line in text.splitlines():
        match = CHANGELOG_HEADING_RE.match(line.strip())
        if match:
            current = match.group(1).strip()
            sections.setdefault(current, [])
            continue
        if current is not None:
            sections[current].append(line)
    return {name: "\n".join(lines).strip() for name, lines in sections.items()}


def cmd_extract_notes(args: argparse.Namespace) -> int:
    root = args.root.resolve()
    version = validate_version(args.version)
    changelog_path = root / "CHANGELOG.md"
    if not changelog_path.is_file():
        raise ReleaseError(f"Missing CHANGELOG.md at {changelog_path}")
    sections = parse_changelog_sections(changelog_path.read_text(encoding="utf-8"))

    body = sections.get(version, "")
    source_section = version
    if not body and args.allow_unreleased:
        body = sections.get("Unreleased", "")
        source_section = "Unreleased"

    if not body:
        hint = (
            " (or [Unreleased] when --allow-unreleased is set)"
            if args.allow_unreleased
            else ""
        )
        raise ReleaseError(f"CHANGELOG.md has no non-empty section for [{version}]{hint}")

    notes = body
    if source_section == "Unreleased":
        notes = f"> Dry-run release notes from `CHANGELOG.md [Unreleased]`.\n\n{body}"

    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(notes + "\n", encoding="utf-8")
    else:
        print(notes)
    return 0


def cmd_fetch_windows_sqlite(args: argparse.Namespace) -> int:
    out_dir = args.out_dir.resolve()
    out_dir.mkdir(parents=True, exist_ok=True)
    expected = args.sha3_256.strip().lower()
    if not re.fullmatch(r"[0-9a-f]{64}", expected):
        raise ReleaseError(f"Invalid expected SHA3-256 digest: {args.sha3_256}")

    with tempfile.TemporaryDirectory(prefix="finepost-sqlite-") as tmp:
        zip_path = Path(tmp) / "sqlite.zip"
        try:
            with urllib.request.urlopen(args.url, timeout=60) as resp:
                with zip_path.open("wb") as handle:
                    shutil.copyfileobj(resp, handle)
        except Exception as exc:
            raise ReleaseError(
                f"Failed to download SQLite archive from {args.url}: {exc}"
            ) from exc

        actual = sha3_256_file(zip_path)
        if actual != expected:
            raise ReleaseError(
                f"SQLite archive SHA3-256 mismatch!\n"
                f"  expected: {expected}\n"
                f"  actual:   {actual}"
            )

        extracted_dll: Path | None = None
        with zipfile.ZipFile(zip_path) as archive:
            for info in archive.infolist():
                member = PurePosixPath(info.filename.replace("\\", "/"))
                if member.is_absolute() or ".." in member.parts:
                    raise ReleaseError(f"Unsafe zip entry path: {info.filename}")
                if member.name.lower() == "sqlite3.dll" and not info.is_dir():
                    target = out_dir / "sqlite3.dll"
                    tmp_dll = out_dir / ".sqlite3.dll.tmp"
                    with archive.open(info) as src, tmp_dll.open("wb") as dst:
                        shutil.copyfileobj(src, dst)
                    tmp_dll.replace(target)
                    extracted_dll = target
                    break

        if extracted_dll is None or extracted_dll.stat().st_size == 0:
            raise ReleaseError("sqlite3.dll not found inside downloaded SQLite archive")

    if args.github_env:
        append_github_file(args.github_env, [f"FINEPOST_SQLITE3_DLL={extracted_dll}"])
    if args.github_path:
        append_github_file(args.github_path, [str(out_dir)])
    print(extracted_dll)
    return 0


def parse_ldd_output(output: str) -> tuple[int, list[str], list[str]]:
    libs = 0
    missing: list[str] = []
    forbidden: list[str] = []
    for raw_line in output.splitlines():
        line = raw_line.strip()
        if not line:
            continue
        libs += 1
        lower = line.lower()
        if "not found" in lower:
            missing.append(line)
        if any(token in lower for token in FORBIDDEN_LINUX_GPU_LIBS):
            forbidden.append(line)
    return libs, missing, forbidden


def check_linux_deps(binary: Path, ldd_output_file: Path | None = None) -> int:
    if ldd_output_file is not None:
        output = ldd_output_file.read_text(encoding="utf-8")
    else:
        if not binary.is_file():
            raise ReleaseError(f"Binary not found for ldd check: {binary}")
        output = run_checked(["ldd", str(binary)], label=f"ldd {binary.name}", timeout=60)

    libs, missing, forbidden = parse_ldd_output(output)
    if missing:
        raise ReleaseError(
            f"Missing shared libraries for {binary}:\n" + "\n".join(f"  {m}" for m in missing)
        )
    if forbidden:
        raise ReleaseError(
            f"Forbidden GPU runtime libraries linked in {binary}:\n"
            + "\n".join(f"  {f}" for f in forbidden)
        )
    if libs == 0:
        raise ReleaseError(f"Empty ldd output for {binary}")
    print(f"OK: {binary} ({libs} entries, 0 missing, 0 forbidden GPU deps)")
    return 0


def cmd_check_linux_deps(args: argparse.Namespace) -> int:
    return check_linux_deps(args.binary, args.ldd_output)


def copy_tree(src: Path, dst: Path) -> None:
    shutil.copytree(src, dst, symlinks=True, dirs_exist_ok=True)


def require_nonempty_files(base: Path, rel_paths: tuple[str, ...], *, context: str) -> None:
    for rel in rel_paths:
        target = base / rel
        if not target.is_file() or target.stat().st_size == 0:
            raise ReleaseError(f"Missing or empty required file '{rel}' in {context}")


def require_dirs(base: Path, rel_paths: tuple[str, ...], *, context: str) -> None:
    for rel in rel_paths:
        target = base / rel
        if not target.is_dir():
            raise ReleaseError(f"Missing required directory '{rel}' in {context}")


def write_tar_gz(stage_dir: Path, root_name: str, archive_path: Path) -> None:
    archive_path.parent.mkdir(parents=True, exist_ok=True)
    source = stage_dir / root_name
    with tarfile.open(archive_path, "w:gz", format=tarfile.PAX_FORMAT) as tar:
        tar.add(source, arcname=root_name, recursive=True)


def write_zip(stage_dir: Path, root_name: str, archive_path: Path) -> None:
    archive_path.parent.mkdir(parents=True, exist_ok=True)
    source = stage_dir / root_name
    with zipfile.ZipFile(archive_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for path in sorted(source.rglob("*")):
            if path.is_dir():
                continue
            arcname = (Path(root_name) / path.relative_to(source)).as_posix()
            zf.write(path, arcname=arcname)


def write_sha256_sidecar(archive_path: Path) -> Path:
    digest = sha256_file(archive_path)
    sidecar = archive_path.with_name(archive_path.name + ".sha256")
    sidecar.write_text(f"{digest}  {archive_path.name}\n", encoding="utf-8")
    return sidecar


def check_macos_arm64_arch(binary: Path) -> None:
    out = run_checked(["lipo", "-info", str(binary)], label=f"lipo -info {binary.name}", timeout=60)
    if "arm64" not in out:
        raise ReleaseError(f"Expected arm64 binary for {binary}, got: {out.strip()}")
    if "x86_64" in out:
        raise ReleaseError(
            f"Expected arm64-only binary (no x86_64) for {binary}, got: {out.strip()}"
        )


def sign_macos_app(app_path: Path, dylib_path: Path, entitlements: Path, identity: str) -> None:
    if not entitlements.is_file():
        raise ReleaseError(f"Missing macOS entitlements: {entitlements}")
    run_checked(
        ["install_name_tool", "-id", "@rpath/libfinepost_media_core.dylib", str(dylib_path)],
        label="install_name_tool",
        timeout=60,
    )
    is_real_identity = identity != "-"
    extra_flags = ["--options", "runtime", "--timestamp"] if is_real_identity else []
    sign_timeout = 180 if is_real_identity else 60

    frameworks_dir = app_path / "Contents/Frameworks"
    if frameworks_dir.is_dir():
        nested_dylibs = sorted(
            p for p in frameworks_dir.rglob("*.dylib") if p.is_file() and not p.is_symlink()
        )
        for item in nested_dylibs:
            run_checked(
                ["codesign", "--force", "--sign", identity, *extra_flags, str(item)],
                label=f"codesign {item.name}",
                timeout=sign_timeout,
            )
        nested_frameworks = sorted(
            (p for p in frameworks_dir.rglob("*.framework") if p.is_dir()),
            key=lambda p: len(p.parts),
            reverse=True,
        )
        for fw in nested_frameworks:
            run_checked(
                ["codesign", "--force", "--sign", identity, *extra_flags, str(fw)],
                label=f"codesign {fw.name}",
                timeout=sign_timeout,
            )

    run_checked(
        [
            "codesign",
            "--force",
            "--sign",
            identity,
            "--entitlements",
            str(entitlements),
            *extra_flags,
            str(app_path),
        ],
        label="codesign macOS app",
        timeout=sign_timeout,
    )
    run_checked(
        ["codesign", "--verify", "--deep", "--strict", "--verbose=2", str(app_path)],
        label="codesign verify",
        timeout=60,
    )


def find_case_insensitive(directory: Path, name: str) -> Path | None:
    direct = directory / name
    if direct.is_file():
        return direct
    lower = name.lower()
    for entry in directory.iterdir():
        if entry.is_file() and entry.name.lower() == lower:
            return entry
    return None


def marker_path(root: Path, target: str) -> Path:
    if target == "macos-arm64":
        root = root / "finepost_desktop.app/Contents/Resources"
    return root / "install-kind"


def bundle_files(root: Path) -> list[str]:
    """The portable updater must never discard files from a mixed directory."""
    files = []
    for path in root.rglob("*"):
        if path.is_symlink() or getattr(path, "is_junction", lambda: False)():
            raise ReleaseError("Link in portable bundle")
        if path.is_file() and path != root / "install-files.json":
            files.append(path.relative_to(root).as_posix())
    return sorted(files)


def write_marker(root: Path, target: str) -> None:
    marker = marker_path(root, target)
    if not marker.resolve().is_relative_to(root) or marker.is_symlink():
        raise ReleaseError("Unsafe install-kind path")
    marker.parent.mkdir(parents=True, exist_ok=True)
    marker.write_bytes((INSTALL_KINDS[target] + "\n").encode("ascii"))
    if target != "macos-arm64":
        inventory = json.dumps(bundle_files(root), ensure_ascii=False)
        (root / "install-files.json").write_text(inventory, encoding="utf-8")


def verify_setup(path: Path) -> None:
    # Validate the DOS header, bounded PE offset and Windows PE signature.
    if not re.fullmatch(r"finepost-[0-9A-Za-z.-]+-windows-x64-setup\.exe", path.name):
        raise ReleaseError("Unexpected Windows installer name")
    with path.open("rb") as stream:
        header = stream.read(64)
        offset = int.from_bytes(header[60:64], "little")
        if header[:2] != b"MZ" or not 64 <= offset <= path.stat().st_size - 24:
            raise ReleaseError("Invalid installer header")
        stream.seek(offset)
        if stream.read(4) != b"PE\0\0":
            raise ReleaseError("Invalid installer PE signature")


def cmd_setup_sidecar(args: argparse.Namespace) -> int:
    if not args.archive.is_file():
        raise ReleaseError("Missing Windows installer")
    verify_setup(args.archive)
    print(write_sha256_sidecar(args.archive))
    return 0


def cmd_package(args: argparse.Namespace) -> int:
    root = args.root.resolve()
    version = validate_version(args.version)
    target = args.target
    out_dir = args.out_dir.resolve()
    out_dir.mkdir(parents=True, exist_ok=True)
    root_name = f"finepost-{version}-{target}"
    archive_path = out_dir / f"{root_name}{TARGET_EXTENSIONS[target]}"

    with tempfile.TemporaryDirectory(prefix=f"finepost-stage-{target}-") as tmp:
        # TEMP may use a Windows 8.3 alias or a symlink (e.g. /var on macOS).
        # Compare the resolved marker against the same physical staging root.
        stage_parent = Path(tmp).resolve(strict=True)
        stage_dir = stage_parent / root_name

        if target == "linux-x64":
            bundle = (
                args.bundle_dir.resolve()
                if args.bundle_dir
                else root / "apps/desktop/build/linux/x64/release/bundle"
            )
            if not bundle.is_dir():
                raise ReleaseError(f"Linux release bundle not found: {bundle}")
            copy_tree(bundle, stage_dir)
            write_marker(stage_dir, target)
            require_nonempty_files(stage_dir, LINUX_REQUIRED_FILES, context="Linux bundle")
            require_dirs(stage_dir, ("data/flutter_assets",), context="Linux bundle")
            exe = stage_dir / "finepost_desktop"
            native_lib = stage_dir / "lib/libfinepost_media_core.so"
            if not args.skip_host_tools:
                if not os.access(exe, os.X_OK):
                    raise ReleaseError(f"Linux executable is not marked executable: {exe}")
                check_linux_deps(native_lib)
            write_tar_gz(stage_parent, root_name, archive_path)

        elif target == "windows-x64":
            bundle = (
                args.bundle_dir.resolve()
                if args.bundle_dir
                else root / "apps/desktop/build/windows/x64/runner/Release"
            )
            if not bundle.is_dir():
                raise ReleaseError(f"Windows release bundle not found: {bundle}")
            copy_tree(bundle, stage_dir)
            # Refuse link destinations before copying any runtime DLLs.
            bundle_files(stage_dir)

            sqlite_dst = stage_dir / "sqlite3.dll"
            if args.sqlite_dll is not None:
                if not args.sqlite_dll.is_file() or args.sqlite_dll.stat().st_size == 0:
                    raise ReleaseError(f"Invalid --sqlite-dll path: {args.sqlite_dll}")
                shutil.copy2(args.sqlite_dll, sqlite_dst)

            if args.vc_redist_dir is not None:
                redist_dir = args.vc_redist_dir.resolve()
                if not redist_dir.is_dir():
                    raise ReleaseError(f"Invalid --vc-redist-dir path: {redist_dir}")
                for dll_name in WINDOWS_VC_REDIST_DLLS:
                    src_dll = find_case_insensitive(redist_dir, dll_name)
                    if src_dll is None or src_dll.stat().st_size == 0:
                        raise ReleaseError(
                            f"Missing required MSVC runtime DLL '{dll_name}' in {redist_dir}"
                        )
                    shutil.copy2(src_dll, stage_dir / dll_name)

            write_marker(stage_dir, target)
            require_nonempty_files(stage_dir, WINDOWS_REQUIRED_FILES, context="Windows bundle")
            require_dirs(stage_dir, ("data/flutter_assets",), context="Windows bundle")
            write_zip(stage_parent, root_name, archive_path)

        elif target == "macos-arm64":
            app_src = (
                args.bundle_dir.resolve()
                if args.bundle_dir
                else root / "apps/desktop/build/macos/Build/Products/Release/finepost_desktop.app"
            )
            dylib_src = (
                args.native_lib.resolve()
                if args.native_lib
                else root / "native/media_core/target/release/libfinepost_media_core.dylib"
            )
            if not app_src.is_dir():
                raise ReleaseError(f"macOS release app bundle not found: {app_src}")
            if not dylib_src.is_file() or dylib_src.stat().st_size == 0:
                raise ReleaseError(f"macOS native library not found or empty: {dylib_src}")
            stage_dir.mkdir(parents=True, exist_ok=True)
            app_dst = stage_dir / "finepost_desktop.app"
            copy_tree(app_src, app_dst)
            frameworks_dir = app_dst / "Contents/Frameworks"
            frameworks_dir.mkdir(parents=True, exist_ok=True)
            dylib_dst = frameworks_dir / "libfinepost_media_core.dylib"
            shutil.copy2(dylib_src, dylib_dst)
            write_marker(stage_dir, target)
            require_nonempty_files(stage_dir, MACOS_REQUIRED_FILES, context="macOS app bundle")
            require_dirs(stage_dir, MACOS_REQUIRED_DIRS, context="macOS app bundle")
            exe = app_dst / "Contents/MacOS/finepost_desktop"
            if not args.skip_host_tools:
                check_macos_arm64_arch(exe)
                check_macos_arm64_arch(dylib_dst)
                entitlements = root / "apps/desktop/macos/Runner/Release.entitlements"
                sign_macos_app(app_dst, dylib_dst, entitlements, args.codesign_identity)
            write_tar_gz(stage_parent, root_name, archive_path)

    sidecar = write_sha256_sidecar(archive_path)
    print(f"Packaged: {archive_path}")
    print(f"Checksum: {sidecar}")
    return 0


def safe_extract_tar(archive: Path, dest: Path, *, allow_symlinks: bool) -> dict[str, int]:
    if not hasattr(tarfile, "data_filter"):
        raise ReleaseError("Python with tarfile.data_filter is required for safe tar extraction")
    dest_resolved = dest.resolve()
    modes: dict[str, int] = {}
    with tarfile.open(archive, "r:gz") as tar:
        members = []
        modes_seen = set()
        links: dict[PurePosixPath, PurePosixPath] = {}
        total = 0
        for member in tar:
            total += member.size
            if len(members) >= 20000 or total > 1024**3 or member.size < 0:
                raise ReleaseError("Tar extraction budget exceeded")
            members.append(member)
            member_path = PurePosixPath(member.name)
            if (member_path.is_absolute() or ".." in member_path.parts
                    or "\\" in member.name or ":" in member.name
                    or member_path.as_posix().casefold() in modes_seen):
                raise ReleaseError(f"Unsafe tar entry path: {member.name}")
            modes_seen.add(member_path.as_posix().casefold())
            if member.islnk() or (member.issym() and not allow_symlinks):
                raise ReleaseError("Unsafe tar link rejected by data filter")
            if member.issym():
                app = PurePosixPath(*member_path.parts[:2])
                target = PurePosixPath(member.linkname)
                if (app.name != "finepost_desktop.app" or member_path == app
                        or target.is_absolute() or ":" in member.linkname or "\\" in member.linkname):
                    raise ReleaseError("Unsafe macOS bundle link")
                links[member_path] = app
            elif not member.isdir() and not member.isfile():
                raise ReleaseError(f"Unsupported special tar entry: {member.name}")
            modes[member_path.as_posix()] = member.mode
        # No writes through links, even under case aliases on macOS.
        try:
            tar.extractall(dest_resolved, members=[m for m in members if not m.issym()], filter="data")
            for link in links:
                (dest_resolved / link).parent.mkdir(parents=True, exist_ok=True)
            for member in members:
                if member.issym():
                    path = dest_resolved / member.name
                    if path.exists() or path.is_symlink():
                        raise ReleaseError("Tar link collides with an extracted path")
                    tar.extract(member, dest_resolved, filter="data")
            for link, app in links.items():
                target = (dest_resolved / link).resolve(strict=True)
                if (dest_resolved / app) not in target.parents:
                    raise ReleaseError("Link outside macOS bundle")
        except (tarfile.FilterError, OSError, RuntimeError) as exc:
            raise ReleaseError(f"Unsafe tar archive rejected by data filter: {exc}") from exc
    return modes


def safe_extract_zip(archive: Path, dest: Path) -> None:
    dest_resolved = dest.resolve()
    with zipfile.ZipFile(archive, "r") as zf:
        if len(zf.infolist()) > 20000 or sum(i.file_size for i in zf.infolist()) > 1024**3:
            raise ReleaseError("ZIP extraction budget exceeded")
        seen = set()
        for info in zf.infolist():
            member = PurePosixPath(info.filename)
            key = member.as_posix().casefold()
            if (member.is_absolute() or ".." in member.parts or key in seen
                    or ":" in info.filename or "\\" in info.filename or info.flag_bits & 1
                    or info.compress_type not in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED)
                    or info.external_attr & 0x400 or stat.S_ISLNK(info.external_attr >> 16)):
                raise ReleaseError(f"Unsafe zip entry path: {info.filename}")
            seen.add(key)
            if any(part.endswith((" ", ".")) for part in member.parts):
                raise ReleaseError(f"Unsafe zip entry path: {info.filename}")
            resolved = (dest_resolved / info.filename).resolve()
            if resolved != dest_resolved and dest_resolved not in resolved.parents:
                raise ReleaseError(f"Zip entry escapes target dir: {info.filename}")
        zf.extractall(dest_resolved)


def smoke_check_native_media_core(lib_path: Path) -> str:
    # Run in a child process so Windows releases DLL locks before TemporaryDirectory cleanup.
    stdout = run_checked(
        [sys.executable, "-c", NATIVE_SMOKE_SNIPPET, str(lib_path)],
        label=f"native smoke check ({lib_path.name})",
        timeout=60,
    )
    payload = json.loads(stdout.strip())
    if not payload.get("ok"):
        raise ReleaseError(f"fp_version() returned error payload: {payload}")
    data = payload.get("data", {})
    if not data.get("onnx_runtime") or not data.get("cpu_only"):
        raise ReleaseError(f"Unexpected fp_version() payload: {payload}")
    return str(data.get("version", ""))


def smoke_check_windows_sqlite(dll_path: Path) -> str:
    # Run in a child process so Windows releases sqlite3.dll before TemporaryDirectory cleanup.
    version = run_checked(
        [sys.executable, "-c", SQLITE_SMOKE_SNIPPET, str(dll_path)],
        label="windows sqlite3.dll smoke check",
        timeout=60,
    ).strip()
    if version != SQLITE_WIN_X64_VERSION:
        raise ReleaseError(
            f"Unexpected sqlite3_libversion() from {dll_path}: '{version}' "
            f"(expected '{SQLITE_WIN_X64_VERSION}')"
        )
    return version


def verify_sidecar(archive: Path) -> str:
    sidecar = archive.with_name(archive.name + ".sha256")
    if not sidecar.is_file():
        raise ReleaseError(f"Missing checksum sidecar: {sidecar}")
    line = sidecar.read_text(encoding="utf-8").strip()
    parts = line.split()
    if len(parts) != 2 or parts[1] != archive.name:
        raise ReleaseError(f"Malformed sidecar {sidecar}: '{line}'")
    expected = parts[0].lower()
    actual = sha256_file(archive)
    if actual != expected:
        raise ReleaseError(
            f"Checksum mismatch for {archive.name}: expected {expected}, actual {actual}"
        )
    return actual


def cmd_verify_archive(args: argparse.Namespace) -> int:
    archive = args.archive.resolve()
    target = args.target
    if not archive.is_file():
        raise ReleaseError(f"Archive not found: {archive}")
    verify_sidecar(archive)
    if target == "windows-x64-setup":
        verify_setup(archive)
        print(f"Verified installer: {archive.name}")
        return 0

    with tempfile.TemporaryDirectory(prefix=f"finepost-verify-{target}-") as tmp:
        dest = Path(tmp)
        tar_modes: dict[str, int] = {}
        if archive.name.endswith(".tar.gz"):
            tar_modes = safe_extract_tar(archive, dest, allow_symlinks=target == "macos-arm64")
        elif archive.name.endswith(".zip"):
            safe_extract_zip(archive, dest)
        else:
            raise ReleaseError(f"Unsupported archive format: {archive.name}")

        top_dirs = [p for p in dest.iterdir() if p.is_dir()]
        if len(top_dirs) != 1:
            raise ReleaseError(
                f"Expected single top-level directory in {archive.name}, found {len(top_dirs)}"
            )
        root_dir = top_dirs[0]
        if (len(list(dest.iterdir())) != 1 or not root_dir.name.endswith(f"-{target}")
                or root_dir.name + TARGET_EXTENSIONS[target] != archive.name):
            raise ReleaseError("Unexpected archive root")
        marker = marker_path(root_dir, target)
        if (marker.is_symlink() or not marker.is_file()
                or marker.read_bytes() != (INSTALL_KINDS[target] + "\n").encode("ascii")):
            raise ReleaseError("Missing or incorrect install-kind")
        if target != "macos-arm64":
            inventory = root_dir / "install-files.json"
            expected = json.dumps(bundle_files(root_dir), ensure_ascii=False)
            if not inventory.is_file() or inventory.read_text(encoding="utf-8") != expected:
                raise ReleaseError("Missing or incorrect install-files.json")

        if target == "linux-x64":
            require_nonempty_files(root_dir, LINUX_REQUIRED_FILES, context=archive.name)
            require_dirs(root_dir, ("data/flutter_assets",), context=archive.name)
            exe_key = f"{root_dir.name}/finepost_desktop"
            if not args.skip_host_tools or os.name != "nt":
                mode = tar_modes.get(exe_key, 0)
                if not (mode & stat.S_IXUSR):
                    raise ReleaseError(f"Linux executable lost +x permission in {archive.name}")
            if not args.skip_host_tools and sys.platform.startswith("linux"):
                native = root_dir / "lib/libfinepost_media_core.so"
                check_linux_deps(native)
                ver = smoke_check_native_media_core(native)
                print(f"Smoke OK (linux-x64): fp_version={ver}")

        elif target == "windows-x64":
            require_nonempty_files(root_dir, WINDOWS_REQUIRED_FILES, context=archive.name)
            require_dirs(root_dir, ("data/flutter_assets",), context=archive.name)
            if not args.skip_host_tools and os.name == "nt":
                sqlite_ver = smoke_check_windows_sqlite(root_dir / "sqlite3.dll")
                fp_ver = smoke_check_native_media_core(root_dir / "finepost_media_core.dll")
                print(f"Smoke OK (windows-x64): sqlite3={sqlite_ver}, fp_version={fp_ver}")

        elif target == "macos-arm64":
            require_nonempty_files(root_dir, MACOS_REQUIRED_FILES, context=archive.name)
            require_dirs(root_dir, MACOS_REQUIRED_DIRS, context=archive.name)
            if not args.skip_host_tools and sys.platform == "darwin":
                app = root_dir / "finepost_desktop.app"
                exe = app / "Contents/MacOS/finepost_desktop"
                native = app / "Contents/Frameworks/libfinepost_media_core.dylib"
                check_macos_arm64_arch(exe)
                check_macos_arm64_arch(native)
                run_checked(
                    ["codesign", "--verify", "--deep", "--strict", "--verbose=2", str(app)],
                    label="codesign verify extracted app",
                    timeout=60,
                )
                fp_ver = smoke_check_native_media_core(native)
                print(f"Smoke OK (macos-arm64): fp_version={fp_ver}")

    print(f"Verified archive: {archive.name}")
    return 0


def cmd_checksums(args: argparse.Namespace) -> int:
    in_dir = args.in_dir.resolve()
    version = validate_version(args.version)
    entries: list[tuple[str, str]] = []
    for target in args.expect_targets:
        if target not in TARGET_EXTENSIONS:
            raise ReleaseError(f"Unknown target: {target}")
        archive = in_dir / f"finepost-{version}-{target}{TARGET_EXTENSIONS[target]}"
        if not archive.is_file():
            raise ReleaseError(f"Expected release archive missing: {archive}")
        if target == "windows-x64-setup":
            verify_setup(archive)
        digest = verify_sidecar(archive)
        entries.append((archive.name, digest))

    entries.sort(key=lambda item: item[0])
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(
        "".join(f"{digest}  {name}\n" for name, digest in entries),
        encoding="utf-8",
    )
    print(f"Wrote {len(entries)} verified checksums to {args.output}")
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)

    p_ver = sub.add_parser("check-version", help="Validate workspace and optional tag versions.")
    p_ver.add_argument("--root", type=Path, default=default_root())
    p_ver.add_argument("--tag", default=None)
    p_ver.add_argument("--github-output", type=Path, default=None)
    p_ver.add_argument("--print-version", action="store_true")
    p_ver.set_defaults(func=cmd_check_version)

    p_notes = sub.add_parser("extract-notes", help="Extract release notes from CHANGELOG.md.")
    p_notes.add_argument("--root", type=Path, default=default_root())
    p_notes.add_argument("--version", required=True)
    p_notes.add_argument("--allow-unreleased", action="store_true")
    p_notes.add_argument("--output", type=Path, default=None)
    p_notes.set_defaults(func=cmd_extract_notes)

    p_sqlite = sub.add_parser(
        "fetch-windows-sqlite",
        help="Download and SHA3-256 verify the pinned official Windows x64 sqlite3.dll.",
    )
    p_sqlite.add_argument("--out-dir", type=Path, required=True)
    p_sqlite.add_argument("--url", default=SQLITE_WIN_X64_URL)
    p_sqlite.add_argument("--sha3-256", default=SQLITE_WIN_X64_SHA3_256)
    p_sqlite.add_argument("--github-env", type=Path, default=None)
    p_sqlite.add_argument("--github-path", type=Path, default=None)
    p_sqlite.set_defaults(func=cmd_fetch_windows_sqlite)

    p_ldd = sub.add_parser(
        "check-linux-deps",
        help="Verify Linux shared library has no missing or GPU deps.",
    )
    p_ldd.add_argument("--binary", type=Path, required=True)
    p_ldd.add_argument("--ldd-output", type=Path, default=None)
    p_ldd.set_defaults(func=cmd_check_linux_deps)

    p_setup = sub.add_parser("setup-sidecar", help="Check Inno Setup PE and write its checksum.")
    p_setup.add_argument("--archive", type=Path, required=True)
    p_setup.set_defaults(func=cmd_setup_sidecar)

    p_pkg = sub.add_parser(
        "package",
        help="Stage, sign (macOS), and archive a desktop release bundle.",
    )
    p_pkg.add_argument("--root", type=Path, default=default_root())
    p_pkg.add_argument("--target", choices=sorted(INSTALL_KINDS), required=True)
    p_pkg.add_argument("--version", required=True)
    p_pkg.add_argument("--out-dir", type=Path, required=True)
    p_pkg.add_argument("--bundle-dir", type=Path, default=None)
    p_pkg.add_argument("--native-lib", type=Path, default=None)
    p_pkg.add_argument("--sqlite-dll", type=Path, default=None)
    p_pkg.add_argument("--vc-redist-dir", type=Path, default=None)
    p_pkg.add_argument("--codesign-identity", default="-")
    p_pkg.add_argument("--skip-host-tools", action="store_true")
    p_pkg.set_defaults(func=cmd_package)

    p_verify = sub.add_parser(
        "verify-archive",
        help="Verify checksum, layout, and runtime loading of an archive.",
    )
    p_verify.add_argument("--target", choices=sorted(TARGET_EXTENSIONS), required=True)
    p_verify.add_argument("--archive", type=Path, required=True)
    p_verify.add_argument("--skip-host-tools", action="store_true")
    p_verify.set_defaults(func=cmd_verify_archive)

    p_sums = sub.add_parser(
        "checksums",
        help="Verify all expected archives and emit SHA256SUMS.txt.",
    )
    p_sums.add_argument("--in-dir", type=Path, required=True)
    p_sums.add_argument("--output", type=Path, required=True)
    p_sums.add_argument("--version", required=True)
    p_sums.add_argument(
        "--expect-targets",
        nargs="+",
        default=sorted(TARGET_EXTENSIONS),
    )
    p_sums.set_defaults(func=cmd_checksums)

    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        return args.func(args)
    except ReleaseError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
