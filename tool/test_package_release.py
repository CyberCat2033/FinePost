"""Unit tests for tool/package_release.py."""

from __future__ import annotations

import hashlib
import io
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tarfile
import tempfile
import unittest
from unittest.mock import patch
import zipfile

SCRIPT = Path(__file__).resolve().with_name("package_release.py")


class PackageReleaseTest(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory(prefix="finepost-pkg-test-")
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)

    def write(self, rel: str, text: str) -> Path:
        path = self.root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return path

    def write_bytes(self, rel: str, data: bytes, *, executable: bool = False) -> Path:
        path = self.root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        if executable and os.name != "nt":
            path.chmod(path.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
        return path

    def run_cli(self, *args: str, expect_ok: bool = True) -> subprocess.CompletedProcess[str]:
        res = subprocess.run(
            [sys.executable, str(SCRIPT), *args],
            capture_output=True,
            text=True,
            timeout=20,
        )
        if expect_ok:
            self.assertEqual(res.returncode, 0, f"stdout:\n{res.stdout}\nstderr:\n{res.stderr}")
        else:
            self.assertNotEqual(res.returncode, 0, f"expected failure, got rc=0:\n{res.stdout}")
        return res

    def seed_versions(self, pubspec: str = "0.2.0+7", cargo: str = "0.2.0") -> None:
        self.write("apps/desktop/pubspec.yaml", f"name: finepost_desktop\nversion: {pubspec}\n")
        self.write(
            "native/media_core/Cargo.toml",
            f'[package]\nname = "finepost_media_core"\nversion = "{cargo}"\n\n'
            f'[dependencies]\nserde = {{ version = "1.0" }}\n',
        )

    def seed_linux_bundle(self) -> None:
        base = "apps/desktop/build/linux/x64/release/bundle"
        self.write_bytes(f"{base}/finepost_desktop", b"ELF", executable=True)
        self.write_bytes(f"{base}/lib/libfinepost_media_core.so", b"SO")
        self.write_bytes(f"{base}/lib/libflutter_linux_gtk.so", b"GTK")
        self.write_bytes(f"{base}/lib/libapp.so", b"AOT")
        self.write_bytes(f"{base}/data/icudtl.dat", b"ICU")
        self.write_bytes(f"{base}/data/app_icon.png", b"PNG")
        self.write_bytes(
            f"{base}/share/applications/dev.finepost.finepost_desktop.desktop",
            b"[Desktop Entry]\nType=Application\nName=FinePost\n",
        )
        self.write_bytes(
            f"{base}/share/icons/hicolor/256x256/apps/dev.finepost.finepost_desktop.png",
            b"PNG",
        )
        self.write_bytes(
            f"{base}/share/icons/hicolor/scalable/apps/dev.finepost.finepost_desktop.svg",
            b"<svg/>",
        )
        self.write_bytes(f"{base}/data/flutter_assets/AssetManifest.bin", b"A")

    def seed_windows_bundle(self) -> tuple[Path, Path]:
        base = "apps/desktop/build/windows/x64/runner/Release"
        self.write_bytes(f"{base}/finepost_desktop.exe", b"PE")
        self.write_bytes(f"{base}/finepost_media_core.dll", b"DLL")
        self.write_bytes(f"{base}/flutter_windows.dll", b"FLUTTER")
        self.write_bytes(f"{base}/data/app.so", b"AOT")
        self.write_bytes(f"{base}/data/icudtl.dat", b"ICU")
        self.write_bytes(f"{base}/data/flutter_assets/AssetManifest.bin", b"A")
        sqlite_dll = self.write_bytes("deps/sqlite3.dll", b"VERIFIED-SQLITE-3.55.0")
        redist = self.root / "deps/vcredist"
        for name in ("msvcp140.dll", "vcruntime140.dll", "vcruntime140_1.dll"):
            self.write_bytes(f"deps/vcredist/{name}", b"CRT")
        return sqlite_dll, redist

    def seed_macos_bundle(self) -> None:
        app = "apps/desktop/build/macos/Build/Products/Release/finepost_desktop.app"
        self.write_bytes(f"{app}/Contents/MacOS/finepost_desktop", b"MACHO", executable=True)
        fw_file = self.write_bytes(
            f"{app}/Contents/Frameworks/App.framework/Versions/A/App",
            b"APPFW",
        )
        self.write_bytes(
            f"{app}/Contents/Frameworks/FlutterMacOS.framework/Versions/A/FlutterMacOS",
            b"FLUTTERFW",
        )
        if os.name != "nt":
            (fw_file.parent.parent / "Current").symlink_to("A")
        self.write_bytes("native/media_core/target/release/libfinepost_media_core.dylib", b"DYLIB")

    def test_check_version_normalizes_build_number_and_prerelease(self) -> None:
        self.seed_versions("0.2.0-rc.1+42", "0.2.0-rc.1")
        gh_out = self.root / "github_output.txt"
        res = self.run_cli(
            "check-version",
            "--root",
            str(self.root),
            "--tag",
            "v0.2.0-rc.1",
            "--github-output",
            str(gh_out),
        )
        payload = json.loads(res.stdout)
        self.assertEqual(payload, {"version": "0.2.0-rc.1", "prerelease": True, "tag": "v0.2.0-rc.1"})
        out_text = gh_out.read_text(encoding="utf-8")
        self.assertIn("version=0.2.0-rc.1\n", out_text)
        self.assertIn("prerelease=true\n", out_text)
        self.assertIn("tag=v0.2.0-rc.1\n", out_text)

    def test_check_version_rejects_mismatches_and_bad_tags(self) -> None:
        self.seed_versions("0.2.0+1", "0.1.0")
        res = self.run_cli("check-version", "--root", str(self.root), expect_ok=False)
        self.assertIn("Version mismatch", res.stderr)

        self.seed_versions("0.2.0+1", "0.2.0")
        res = self.run_cli("check-version", "--root", str(self.root), "--tag", "v0.3.0", expect_ok=False)
        self.assertIn("does not match workspace version", res.stderr)

        res = self.run_cli("check-version", "--root", str(self.root), "--tag", "0.2.0", expect_ok=False)
        self.assertIn("Invalid release tag", res.stderr)

    def test_extract_notes_exact_and_dry_run_fallback(self) -> None:
        self.write(
            "CHANGELOG.md",
            "# Changelog\n\n## [Unreleased]\n\n### Added\n- Work in progress\n\n"
            "## [0.1.0] - 2026-12-26\n\n### Added\n- First release\n",
        )
        out = self.root / "notes.md"
        self.run_cli("extract-notes", "--root", str(self.root), "--version", "0.1.0", "--output", str(out))
        self.assertEqual(out.read_text(encoding="utf-8").strip(), "### Added\n- First release")

        res = self.run_cli("extract-notes", "--root", str(self.root), "--version", "0.2.0", expect_ok=False)
        self.assertIn("no non-empty section for [0.2.0]", res.stderr)

        res = self.run_cli(
            "extract-notes", "--root", str(self.root), "--version", "0.2.0", "--allow-unreleased"
        )
        self.assertIn("Dry-run release notes", res.stdout)
        self.assertIn("Work in progress", res.stdout)

    def test_fetch_windows_sqlite_verifies_sha3_256_and_extracts_dll(self) -> None:
        zip_path = self.root / "sqlite.zip"
        with zipfile.ZipFile(zip_path, "w") as zf:
            zf.writestr("sqlite3.dll", b"MZ-FAKE-SQLITE-DLL")
            zf.writestr("sqlite3.def", b"EXPORTS")
        digest = hashlib.sha3_256(zip_path.read_bytes()).hexdigest()

        out_dir = self.root / "sqlite_out"
        gh_env = self.root / "gh_env.txt"
        gh_path = self.root / "gh_path.txt"
        url = zip_path.as_uri()
        self.run_cli(
            "fetch-windows-sqlite",
            "--out-dir",
            str(out_dir),
            "--url",
            url,
            "--sha3-256",
            digest,
            "--github-env",
            str(gh_env),
            "--github-path",
            str(gh_path),
        )
        dll = out_dir / "sqlite3.dll"
        self.assertEqual(dll.read_bytes(), b"MZ-FAKE-SQLITE-DLL")
        self.assertIn(f"FINEPOST_SQLITE3_DLL={dll}\n", gh_env.read_text(encoding="utf-8"))
        self.assertIn(f"{out_dir}\n", gh_path.read_text(encoding="utf-8"))

        bad_res = self.run_cli(
            "fetch-windows-sqlite",
            "--out-dir",
            str(self.root / "bad_out"),
            "--url",
            url,
            "--sha3-256",
            "0" * 64,
            expect_ok=False,
        )
        self.assertIn("SHA3-256 mismatch", bad_res.stderr)

    def test_check_linux_deps_catches_missing_and_gpu_libs(self) -> None:
        ok_ldd = self.write(
            "ok.ldd",
            "\tlinux-vdso.so.1 (0x00007fff)\n\tlibstdc++.so.6 => /usr/lib/libstdc++.so.6\n"
            "\tlibc.so.6 => /usr/lib/libc.so.6\n",
        )
        self.run_cli("check-linux-deps", "--binary", "fake.so", "--ldd-output", str(ok_ldd))

        gpu_ldd = self.write("gpu.ldd", "\tlibcuda.so.1 => /usr/lib/libcuda.so.1\n")
        res = self.run_cli(
            "check-linux-deps", "--binary", "fake.so", "--ldd-output", str(gpu_ldd), expect_ok=False
        )
        self.assertIn("Forbidden GPU runtime libraries", res.stderr)

        missing_ldd = self.write("missing.ldd", "\tlibfoo.so.1 => not found\n")
        res = self.run_cli(
            "check-linux-deps", "--binary", "fake.so", "--ldd-output", str(missing_ldd), expect_ok=False
        )
        self.assertIn("Missing shared libraries", res.stderr)

    def test_package_rejects_missing_flutter_runtime_and_msvc_files(self) -> None:
        dist = self.root / "dist"
        self.seed_linux_bundle()
        (self.root / "apps/desktop/build/linux/x64/release/bundle/lib/libapp.so").unlink()
        res = self.run_cli(
            "package", "--root", str(self.root), "--target", "linux-x64", "--version", "0.1.0",
            "--out-dir", str(dist), "--skip-host-tools", expect_ok=False,
        )
        self.assertIn("lib/libapp.so", res.stderr)

        sqlite_dll, redist = self.seed_windows_bundle()
        # Missing VC++ redist must fail
        res = self.run_cli(
            "package", "--root", str(self.root), "--target", "windows-x64", "--version", "0.1.0",
            "--out-dir", str(dist), "--sqlite-dll", str(sqlite_dll), "--skip-host-tools", expect_ok=False,
        )
        self.assertIn("msvcp140.dll", res.stderr)

        # Missing Flutter AOT app.so must fail even when sqlite3 and VC++ redist are present
        (self.root / "apps/desktop/build/windows/x64/runner/Release/data/app.so").unlink()
        res = self.run_cli(
            "package", "--root", str(self.root), "--target", "windows-x64", "--version", "0.1.0",
            "--out-dir", str(dist), "--sqlite-dll", str(sqlite_dll), "--vc-redist-dir", str(redist),
            "--skip-host-tools", expect_ok=False,
        )
        self.assertIn("data/app.so", res.stderr)

    @unittest.skipIf(os.name == "nt", "Simulate a Windows short temp path with a POSIX symlink")
    def test_package_accepts_temp_alias_but_rejects_marker_link(self) -> None:
        temp = self.root / "temporary files"
        temp.mkdir()
        alias = self.root / "TEMPOR~1"
        alias.symlink_to(temp, target_is_directory=True)
        sqlite_dll, redist = self.seed_windows_bundle()
        args = (
            "package", "--root", str(self.root), "--target", "windows-x64", "--version", "0.1.0",
            "--out-dir", str(self.root / "dist"), "--sqlite-dll", str(sqlite_dll),
            "--vc-redist-dir", str(redist), "--skip-host-tools",
        )
        with patch.dict(os.environ, TMPDIR=str(alias)):
            self.run_cli(*args)
            outside = self.write("outside", "unchanged")
            marker = self.root / "apps/desktop/build/windows/x64/runner/Release/install-kind"
            marker.symlink_to(outside)
            result = self.run_cli(*args, expect_ok=False)
            self.assertIn("Link in portable bundle", result.stderr)
            self.assertEqual(outside.read_text(), "unchanged")

    def test_windows_packaging_overwrites_stale_sqlite_dll(self) -> None:
        dist = self.root / "dist"
        sqlite_dll, redist = self.seed_windows_bundle()
        # Plant a stale sqlite3.dll in the CMake Release directory
        self.write_bytes("apps/desktop/build/windows/x64/runner/Release/sqlite3.dll", b"STALE-OLD-DLL")
        self.run_cli(
            "package", "--root", str(self.root), "--target", "windows-x64", "--version", "0.1.0",
            "--out-dir", str(dist), "--sqlite-dll", str(sqlite_dll), "--vc-redist-dir", str(redist),
            "--skip-host-tools",
        )
        with zipfile.ZipFile(dist / "finepost-0.1.0-windows-x64.zip") as zf:
            self.assertEqual(
                zf.read("finepost-0.1.0-windows-x64/sqlite3.dll"),
                b"VERIFIED-SQLITE-3.55.0",
            )

    def test_reject_invalid_installer_and_wrong_portable_marker(self):
        setup = self.write_bytes("finepost-0.1.0-windows-x64-setup.exe", b"MZ")
        self.run_cli("setup-sidecar", "--archive", str(setup), expect_ok=False)
        self.assertFalse(setup.with_suffix(".exe.sha256").exists())
        archive = self.root / "finepost-0.1.0-windows-x64.zip"
        with zipfile.ZipFile(archive, "w") as zf:
            zf.writestr("finepost-0.1.0-windows-x64/install-kind", b"windows-installer\n")
        self.write(archive.name + ".sha256", f"{hashlib.sha256(archive.read_bytes()).hexdigest()}  {archive.name}")
        result = self.run_cli("verify-archive", "--target", "windows-x64", "--archive",
                              str(archive), expect_ok=False)
        self.assertIn("install-kind", result.stderr)

    def test_verify_archive_blocks_chained_symlink_tar_traversal(self) -> None:
        evil = self.root / "evil.tar.gz"
        with tarfile.open(evil, "w:gz") as tar:
            link1 = tarfile.TarInfo("pkg/a")
            link1.type = tarfile.SYMTYPE
            link1.linkname = ".."
            tar.addfile(link1)

            link2 = tarfile.TarInfo("pkg/a/escape")
            link2.type = tarfile.SYMTYPE
            link2.linkname = ".."
            tar.addfile(link2)

            payload = b"pwned"
            file_info = tarfile.TarInfo("pkg/a/escape/outside.txt")
            file_info.size = len(payload)
            tar.addfile(file_info, io.BytesIO(payload))

        digest = hashlib.sha256(evil.read_bytes()).hexdigest()
        (self.root / "evil.tar.gz.sha256").write_text(f"{digest}  evil.tar.gz\n", encoding="utf-8")
        res = self.run_cli(
            "verify-archive", "--target", "linux-x64", "--archive", str(evil), "--skip-host-tools",
            expect_ok=False,
        )
        self.assertIn("data filter", res.stderr)

    def test_reject_unsafe_zip_members_before_extracting(self):
        for names in (["pkg/A", "pkg/a"], ["C:evil"], ["link"], [r"pkg\bad"]):
            archive = self.root / "unsafe.zip"
            with zipfile.ZipFile(archive, "w") as zf:
                for name in names:
                    info = zipfile.ZipInfo(name)
                    if name == "link":
                        info.external_attr = (stat.S_IFLNK | 0o777) << 16
                    zf.writestr(info, "target")
            self.write("unsafe.zip.sha256", f"{hashlib.sha256(archive.read_bytes()).hexdigest()}  unsafe.zip")
            res = self.run_cli("verify-archive", "--target", "windows-x64",
                               "--archive", str(archive), "--skip-host-tools", expect_ok=False)
            self.assertIn("Unsafe zip entry", res.stderr)

    def test_macos_rejects_link_parent_and_target_outside_bundle(self):
        for target in ("../outside", "real"):
            archive = self.root / "unsafe.tar.gz"
            with tarfile.open(archive, "w:gz") as tar:
                tar.addfile(tarfile.TarInfo("pkg/outside"))
                link = tarfile.TarInfo("pkg/finepost_desktop.app/alias")
                link.type = tarfile.SYMTYPE
                link.linkname = target
                tar.addfile(link)
                if target == "real":
                    tar.addfile(tarfile.TarInfo("pkg/finepost_desktop.app/alias/file"))
            self.write("unsafe.tar.gz.sha256", f"{hashlib.sha256(archive.read_bytes()).hexdigest()}  unsafe.tar.gz")
            res = self.run_cli("verify-archive", "--target", "macos-arm64",
                               "--archive", str(archive), "--skip-host-tools", expect_ok=False)
            self.assertIn("data filter", res.stderr)

    def test_windows_installer_contract(self):
        root = SCRIPT.parent.parent
        packaging = root / "packaging/windows"
        iss = (packaging / "finepost.iss").read_text(encoding="utf-8")
        runner = (root / "apps/desktop/windows/runner/main.cpp").read_text(encoding="utf-8")
        self.assertIn(r'AppMutex=Local\FinePostDesktopRunning', iss)
        self.assertIn(r'L"Local\\FinePostDesktopRunning"', runner)
        self.assertIn("Check: RelaunchRequested", iss)
        self.assertIn("WizardSilent and (ExpandConstant('{param:relaunch|0}') = '1')", iss)
        self.assertNotIn("[InstallDelete]", iss)
        self.assertIn('Source: "install-kind"', iss)
        self.assertEqual((packaging / "install-kind").read_text().strip(), "windows-installer")
        icon = iss.split("SetupIconFile=")[1].splitlines()[0].replace("\\", "/")
        self.assertTrue((packaging / icon).is_file())

    def test_release_uses_flutter_before_signing_and_verifies_before_upload(self):
        workflows = SCRIPT.parent.parent / ".github/workflows"
        publish = (workflows / "release.yml").read_text().split("\n  publish:\n")[1]
        steps = ["subosito/flutter-action@", "flutter pub get --enforce-lockfile",
                 "app_update_manifest.dart build", "app_update_manifest.dart sign",
                 "app_update_manifest.dart verify", "gh release upload"]
        indices = [publish.index(step) for step in steps]
        self.assertEqual(indices, sorted(indices))
        self.assertIn("environment: release", publish)
        self.assertEqual(publish.count("secrets.FINEPOST_UPDATE_SIGNING_KEY"), 1)
        ci = (workflows / "ci.yml").read_text()
        self.assertIn("packages/app_update", ci)
        self.assertIn("install-files.json", ci)

    def test_package_verify_and_checksums_all_four_targets(self) -> None:
        dist = self.root / "dist"
        ver = "0.1.0"
        self.seed_linux_bundle()
        sqlite_dll, redist = self.seed_windows_bundle()
        self.seed_macos_bundle()

        for target, extra in (
            ("linux-x64", []),
            ("windows-x64", ["--sqlite-dll", str(sqlite_dll), "--vc-redist-dir", str(redist)]),
            ("macos-arm64", []),
        ):
            self.run_cli(
                "package",
                "--root",
                str(self.root),
                "--target",
                target,
                "--version",
                ver,
                "--out-dir",
                str(dist),
                "--skip-host-tools",
                *extra,
            )
            ext = ".zip" if target == "windows-x64" else ".tar.gz"
            archive = dist / f"finepost-{ver}-{target}{ext}"
            self.assertTrue(archive.is_file())
            self.run_cli("verify-archive", "--target", target, "--archive", str(archive), "--skip-host-tools")

            top = f"finepost-{ver}-{target}"
            if target == "windows-x64":
                with zipfile.ZipFile(archive) as zf:
                    self.assertEqual(zf.read(f"{top}/install-kind"), b"windows-portable\n")
                    files = json.loads(zf.read(f"{top}/install-files.json"))
                    self.assertIn("finepost_desktop.exe", files)
                    self.assertIn("data/app.so", files)
            else:
                mac = target == "macos-arm64"
                marker = "finepost_desktop.app/Contents/Resources/install-kind" if mac else "install-kind"
                with tarfile.open(archive) as tar:
                    contents = tar.extractfile(f"{top}/{marker}").read()
                    if not mac:
                        files = json.load(tar.extractfile(f"{top}/install-files.json"))
                        self.assertIn("lib/libapp.so", files)
                    self.assertEqual(contents, b"macos-tarball\n" if mac else b"linux-tarball\n")

        setup = self.write_bytes(f"dist/finepost-{ver}-windows-x64-setup.exe",
                                 b"MZ" + bytes(58) + b"\x40\0\0\0PE\0\0" + bytes(20))
        self.run_cli("setup-sidecar", "--archive", str(setup))
        self.run_cli("verify-archive", "--target", "windows-x64-setup", "--archive", str(setup))
        sums = dist / "SHA256SUMS.txt"
        self.run_cli("checksums", "--in-dir", str(dist), "--output", str(sums), "--version", ver)
        lines = sums.read_text(encoding="utf-8").strip().splitlines()
        self.assertEqual(len(lines), 4)
        self.assertIn("finepost-0.1.0-linux-x64.tar.gz", lines[0])
        self.assertIn("finepost-0.1.0-macos-arm64.tar.gz", lines[1])
        self.assertIn("finepost-0.1.0-windows-x64-setup.exe", lines[2])
        self.assertIn("finepost-0.1.0-windows-x64.zip", lines[3])

        win_zip = dist / f"finepost-{ver}-windows-x64.zip"
        win_zip.write_bytes(win_zip.read_bytes() + b"tampered")
        corrupt = self.run_cli(
            "checksums", "--in-dir", str(dist), "--output", str(sums), "--version", ver, expect_ok=False
        )
        self.assertIn("Checksum mismatch", corrupt.stderr)


if __name__ == "__main__":
    unittest.main()
