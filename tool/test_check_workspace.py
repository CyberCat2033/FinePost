"""Exercise the checker through its CLI against isolated workspaces."""

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

CHECKER = Path(__file__).resolve().with_name("check_workspace.py")
SCREEN = "apps/desktop/lib/screens/photo.dart"
DOMAIN = "packages/domain/lib/src/model.dart"
EN = "apps/desktop/lib/l10n/app_en.arb"
RU = "apps/desktop/lib/l10n/app_ru.arb"


class WorkspaceTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.write("packages/domain/pubspec.yaml", "dependencies:\n  meta: any\n")
        for path in (EN, RU):
            self.arb(path, appName="FinePost")

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return path

    def arb(self, path, **values):
        self.write(path, json.dumps(values, ensure_ascii=False, indent=2))

    def check(self, *errors):
        result = subprocess.run(
            [sys.executable, str(CHECKER), "--root", str(self.root)],
            capture_output=True, text=True, timeout=10,
        )
        self.assertEqual(result.returncode, int(bool(errors)), result.stderr)
        for error in errors:
            self.assertIn(error, result.stderr)
        if not errors:
            self.assertEqual(result.stderr, "")
        return result.stdout + result.stderr

    def test_valid_workspace(self):
        self.write(DOMAIN, "// import 'dart:io';\nimport 'dart:async';")
        self.write(SCREEN, """
            /// Colors.red
            /* Color(0xFF123456) /* nested */ ThemeData( */
            const url = 'https://example.com/Colors.blue';
            const color = Colors.transparent;
            final theme = AppTheme.create();
        """)
        self.write("apps/desktop/lib/l10n/app_localizations_en.dart", "Colors.red")
        self.write("packages/design_system/lib/theme.dart", "ThemeData()")
        self.check()

    def test_domain_imports(self):
        self.write(DOMAIN, """// comment
import 'dart:io';
import "package:flutter/widgets.dart";
import 'stub.dart' if (dart.library.io) 'package:http/http.dart';
""")
        self.check(*(f"{DOMAIN}:{line}: forbidden domain import {uri}"
                     for line, uri in enumerate(("dart:io", "package:flutter", "package:http"), 2)))

    def test_dependencies(self):
        errors = []
        for package, dep in (
            ("domain", "ffi"), ("design_system", "finepost_domain"),
            ("storage", "finepost_ai_client"), ("platforms", "finepost_desktop"),
            ("ai_client", "finepost_design_system"),
        ):
            path = f"packages/{package}/pubspec.yaml"
            self.write(path, f"name: example\ndependencies:\n  '{dep}': any\n")
            errors.append(f"{path}:3: {package} cannot depend on {dep}")
        self.check(*errors)

    def test_media_core_boundaries(self):
        blocked = {name: ["finepost_media_core"]
                   for name in ("domain", "design_system", "storage", "ai_client")}
        blocked["domain"].append("ffi")
        blocked["media_core"] = [
            "flutter", "finepost_desktop", "finepost_design_system",
            "finepost_storage", "finepost_ai_client", "finepost_platforms",
        ]
        self.assert_blocked_edges(blocked)

    def test_app_update_boundaries(self):
        blocked = {name: ["finepost_app_update"]
                   for name in ("domain", "design_system", "storage", "ai_client", "platforms", "media_core")}
        blocked["domain"].append("ffi")
        blocked["app_update"] = [
            "flutter", "finepost_desktop", "finepost_design_system",
            "finepost_storage", "finepost_ai_client", "finepost_platforms", "finepost_media_core",
        ]
        self.assert_blocked_edges(blocked)

    def assert_blocked_edges(self, blocked):
        errors = []
        for package, deps in blocked.items():
            root = f"packages/{package}"
            self.write(f"{root}/pubspec.yaml", "dependencies:\n" +
                       "".join(f"  {dep}: any\n" for dep in deps))
            self.write(f"{root}/lib/test.dart",
                       "".join(f"import 'package:{dep}/file.dart';\n" for dep in deps))
            for line, dep in enumerate(deps, 1):
                errors.append(f"{root}/pubspec.yaml:{line + 1}: {package} cannot depend on {dep}")
                errors.append(f"{root}/lib/test.dart:{line}: forbidden {package} import package:{dep}")
        self.check(*errors)

    def test_media_core_allowed_edges(self):
        for root in ("packages/platforms", "apps/desktop"):
            self.write(f"{root}/pubspec.yaml", "dependencies: {finepost_media_core: any}")
            self.write(f"{root}/lib/main.dart", "import 'package:finepost_media_core/core.dart';")
        self.write("packages/media_core/pubspec.yaml", "dependencies: {finepost_domain: any, ffi: any}")
        self.write("packages/media_core/lib/core.dart",
                   "import 'dart:ffi'; import 'package:ffi/ffi.dart';")
        self.check()
        self.write(DOMAIN, "export 'package:finepost_media_core/core.dart';")
        self.check(f"{DOMAIN}:1: forbidden domain import package:finepost_media_core")

    def test_inline_dependencies(self):
        path = "packages/domain/pubspec.yaml"
        self.write(path, "dev_dependencies: {meta: any, http: any} # flutter: any")
        self.check(f"{path}:1: domain cannot depend on http")

    def test_screen_rules(self):
        cases = [
            "Color(0xFF123456)", "Colors.red", "fontSize: 14", "ThemeData(",
            "Color.fromARGB(1,2,3,4)", "Color.fromRGBO(1,2,3,1)",
            "Colors /* comment */ .transparentRed",
        ]
        self.write(SCREEN, "// header\n" + "\n".join(cases))
        self.check(*(f"{SCREEN}:{n}:" for n in range(2, len(cases) + 2)))

    def test_missing_and_invalid_arb(self):
        (self.root / EN).unlink()
        self.write(RU, "{\ninvalid}")
        self.check(f"{EN}:1:", f"{RU}:2: invalid JSON")
        self.write(EN, "[]")
        (self.root / RU).write_bytes(b"\xff")
        self.check(f"{EN}:1: expected a JSON object", f"{RU}:1:")

    def test_app_name_and_keys(self):
        self.arb(EN, appName=" ", extra="Hi")
        self.arb(RU, other="Привет")
        self.check(f"{EN}:2: appName", f"{RU}:1: appName", "extra missing", "other missing")

    def test_plural_select_and_placeholders(self):
        self.arb(EN, appName="FinePost", count="{n, plural, one{photo} other{{name}}}",
                 label="{kind, select, other{item}}", **{"@label": {}})
        self.arb(RU, appName="FinePost", count="{n, plural, one{фото} few{{name}} other{много}}",
                 label="{kind, select, other{вещь}}")
        self.check()
        self.arb(RU, appName="FinePost", count="{n, plural, other{{person}}}",
                 label="{type, select, other{вещь}}")
        self.check(f"{RU}:3: count placeholders", f"{RU}:4: label placeholders")

    def test_secrets_are_redacted(self):
        errors = []
        secrets = {
            ".github/workflows/release.yml": "FINEPOST_UPDATE_SIGNING_KEY: " + "x" * 43,
            "tool/app_update_manifest.dart": "FINEPOST_UPDATE_SIGNING_KEY = " + "y" * 43,
            "apps/desktop/lib/a.dart": "12345678:AA" + "x" * 30,
            "apps/mobile/test/a.txt": "-----BEGIN RSA PRIVATE KEY-----",
            "packages/storage/lib/a.dart": "AKIA" + "X" * 16,
            "packages/domain/test/a.dart": "Bearer eyJ" + "abc.def.ghi",
        }
        for path, value in secrets.items():
            self.write(path, f"\nconst key = '{value}';")
            errors.append(f"{path}:2: possible")
        output = self.check(*errors)
        for value in secrets.values():
            self.assertNotIn(value, output)


if __name__ == "__main__":
    unittest.main()
