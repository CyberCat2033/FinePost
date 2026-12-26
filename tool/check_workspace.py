#!/usr/bin/env python3
"""Check FinePost package boundaries, desktop styling, translations and secrets."""

import argparse
import json
from pathlib import Path
import re
import sys

ADAPTERS = {
    "finepost_app_update", "finepost_storage", "finepost_ai_client",
    "finepost_platforms", "finepost_media_core",
}
DOMAIN_BLOCKED = ADAPTERS | {
    "flutter", "finepost_design_system", "http", "dio", "sqflite", "sqlite3", "drift",
}
FORBIDDEN = {
    "domain": DOMAIN_BLOCKED | {"ffi"},
    "design_system": ADAPTERS | {"finepost_desktop", "finepost_domain"},
}
for adapter in ADAPTERS:
    FORBIDDEN[adapter[len("finepost_"):]] = (
        ADAPTERS - {adapter} | {"finepost_desktop", "finepost_design_system"}
    )
FORBIDDEN["platforms"].remove("finepost_media_core")
FORBIDDEN["media_core"].add("flutter")
FORBIDDEN["app_update"].add("flutter")
BLOCKED_PREFIXES = tuple("package:" + name for name in DOMAIN_BLOCKED)

UI_RULES = {
    r"\bColor\s*\(\s*0[xX]|\bColor\s*\.\s*from(?:ARGB|RGBO)\s*\(": "use ColorScheme instead of Color",
    r"\bColors\s*\.\s*(?!transparent\b)\w+": "use ColorScheme instead of Colors",
    r"\bfontSize\s*:": "use TextTheme instead of fontSize",
    r"\bThemeData\s*\(": "use AppTheme.create instead of ThemeData",
}
SECRETS = {
    rb"""FINEPOST_UPDATE_SIGNING_KEY['"]?\s*[:=]\s*['"]?[A-Za-z0-9_-]{43}(?![A-Za-z0-9_-])""": "update signing seed",
    rb"[0-9]{8,12}:AA[A-Za-z0-9_-]{30,}": "Telegram bot token",
    rb"-----BEGIN (?:[A-Z0-9-]+ )*PRIVATE KEY-----": "private key",
    rb"AKIA[A-Z0-9]{16}": "AWS/R2 access key",
    rb"(?i)Bearer[ \t]+eyJ[A-Za-z0-9_.-]+": "Bearer JWT",
}
L10N = Path("apps/desktop/lib/l10n")


def dependencies(source):
    # shortcut: read pub's block and inline maps, revisit if manifests use YAML aliases.
    active = False
    indent = None
    depth = 0
    for line, raw in enumerate(source.splitlines(), 1):
        text = raw.split("#", 1)[0].rstrip()
        if not text:
            continue
        if not text[0].isspace() and not depth:
            section, _, text = text.partition(":")
            active = section.strip(" '\"") in {
                "dependencies", "dev_dependencies", "dependency_overrides"
            }
            indent = None
        if not active:
            continue
        if not depth and not text.lstrip().startswith("{"):
            if not text.strip():
                continue
            spaces = len(text) - len(text.lstrip())
            if indent is None:
                indent = spaces
            if spaces == indent:
                yield line, text.partition(":")[0].strip(" '\"")
            continue
        for token in re.finditer(r"""[{}]|['"]?(\w+)['"]?\s*:""", text):
            if token[0] == "{":
                depth += 1
            elif token[0] == "}":
                depth -= 1
            elif depth == 1:
                yield line, token[1]


DART_TOKEN = re.compile(
    r"//[^\n]*|/\*|\b(?:import|export)\b|;|"
    r"""r?("{3}|'{3}|'|")(?:\\.|(?!\1)[^\\])*\1""",
    re.S,
)


def dart_code(source, path, package, report):
    """Mask comments and literals without moving line numbers. Check import URIs first."""
    code = list(source)
    importing = False
    pos = 0
    while match := DART_TOKEN.search(source, pos):
        pos = match.end()
        if match[0] in ("import", "export", ";"):
            importing = match[0] != ";"
            continue
        if match[0] == "/*":
            depth = 1
            for marker in re.finditer(r"/\*|\*/", source[pos:]):
                depth += 1 if marker[0] == "/*" else -1
                if not depth:
                    pos += marker.end()
                    break
            else:
                pos = len(source)
        elif importing and match[1]:
            uri = match[0].lstrip("r").strip("'\"")
            prefix = uri.partition("/")[0]
            domain_blocked = package == "domain" and (
                uri in {"dart:io", "dart:ui", "dart:ffi"} or uri.startswith(BLOCKED_PREFIXES)
            )
            dependency = prefix.removeprefix("package:") if prefix.startswith("package:") else None
            if domain_blocked or dependency in FORBIDDEN.get(package, ()):
                line = source.count("\n", 0, match.start()) + 1
                report(path, line, f"forbidden {package} import {prefix}")
        code[match.start():pos] = re.sub(r"[^\n]", " ", source[match.start():pos])
    return "".join(code)


def placeholders(message):
    # ICU plural/select branches wrap translated text in another pair of braces.
    names = set()
    stack = []
    for token in re.finditer(r"\{\s*(\w+)?\s*(,)?|}", message):
        if token[0] == "}":
            if stack:
                stack.pop()
        elif stack and stack[-1]:
            stack.append(False)
        else:
            if token[1]:
                names.add(token[1])
            stack.append(bool(token[2]))
    return names


def check_l10n(root, report):
    locales = []
    for language in ("en", "ru"):
        path = L10N / f"app_{language}.arb"
        try:
            source = (root / path).read_text(encoding="utf-8")
            data = json.loads(source, parse_constant=reject_constant)
        except json.JSONDecodeError as error:
            report(path, error.lineno, "invalid JSON: " + error.msg)
            continue
        except (OSError, ValueError):
            report(path, 1, "missing, unreadable or invalid UTF-8 JSON")
            continue
        if not isinstance(data, dict):
            report(path, 1, "expected a JSON object")
            continue
        lines = {}
        messages = {}
        for key, value in data.items():
            if key.startswith("@"):
                continue
            match = re.search(re.escape(json.dumps(key, ensure_ascii=False)) + r"\s*:", source)
            lines[key] = source.count("\n", 0, match.start()) + 1 if match else 1
            if not isinstance(value, str):
                report(path, lines[key], f"{key} must be a string")
            else:
                messages[key] = placeholders(value)
        if not isinstance(data.get("appName"), str) or not data["appName"].strip():
            report(path, lines.get("appName", 1), "appName must be present and non-empty")
        locales.append((path, lines, messages))

    if len(locales) != 2:
        return
    en_path, en_lines, en = locales[0]
    ru_path, ru_lines, ru = locales[1]
    for key in sorted(en_lines.keys() - ru_lines.keys()):
        report(en_path, en_lines[key], f"{key} missing in {ru_path.name}")
    for key in sorted(ru_lines.keys() - en_lines.keys()):
        report(ru_path, ru_lines[key], f"{key} missing in {en_path.name}")
    for key in sorted(en.keys() & ru.keys()):
        if en[key] != ru[key]:
            report(ru_path, ru_lines[key], f"{key} placeholders differ from English")


def reject_constant(value):
    raise ValueError("invalid JSON constant")


def check_file(root, file, report):
    path = file.relative_to(root)
    try:
        raw = file.read_bytes()
    except OSError:
        report(path, 1, "cannot read file")
        return
    for rule, label in SECRETS.items():
        for hit in re.finditer(rule, raw):
            report(path, raw.count(b"\n", 0, hit.start()) + 1, "possible " + label)
    package = path.parts[1]
    desktop = path.parts[:3] == ("apps", "desktop", "lib")
    library = path.parts[0] == "packages" and path.parts[2] == "lib" and package in FORBIDDEN
    if file.suffix != ".dart" or not (desktop or library):
        return
    if path.parent == L10N and path.match("app_localizations*.dart"):
        return
    try:
        source = raw.decode("utf-8")
    except UnicodeError:
        report(path, 1, "invalid UTF-8 Dart file")
        return
    code = dart_code(source, path, package, report)
    if desktop:
        for rule, message in UI_RULES.items():
            for hit in re.finditer(rule, code):
                report(path, code.count("\n", 0, hit.start()) + 1, message)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1])
    root = parser.parse_args().root
    failed = False

    def report(path, line, message):
        nonlocal failed
        failed = True
        diagnostic = f"{path}:{line}: {message}".encode("utf-8", "backslashreplace")
        for pattern in SECRETS:
            diagnostic = re.sub(pattern, b"[redacted]", diagnostic)
        print(diagnostic.decode(), file=sys.stderr)

    check_l10n(root, report)
    for name, blocked in sorted(FORBIDDEN.items()):
        path = Path("packages") / name / "pubspec.yaml"
        if name != "domain" and not (root / path).exists():
            continue
        try:
            for line, dep in dependencies((root / path).read_text(encoding="utf-8")):
                if dep in blocked:
                    report(path, line, f"{name} cannot depend on {dep}")
        except (OSError, UnicodeError):
            report(path, 1, "missing or unreadable UTF-8 pubspec")

    for group in ("apps", "packages"):
        for folder in ("lib", "test"):
            for file in sorted(root.glob(f"{group}/*/{folder}/**/*")):
                if not file.is_file():
                    continue
                check_file(root, file, report)
    for pattern in ("tool/app_update_manifest.dart", ".github/workflows/*.yml", "packaging/windows/*"):
        for file in sorted(root.glob(pattern)):
            if file.is_file():
                check_file(root, file, report)
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
