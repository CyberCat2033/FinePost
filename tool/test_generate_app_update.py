"""Check the real contract and prove --check detects schema drift without writing."""
from pathlib import Path
import json
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = Path('tool/generate_app_update.py')
SCHEMA = Path('schemas/app-update-v1.json')
OUTPUT = Path('packages/domain/lib/src/app_update_contract.g.dart')


class GeneratorTest(unittest.TestCase):
    def generate(self, root, *args):
        return subprocess.run([sys.executable, str(root / SCRIPT), *args],
                              capture_output=True, timeout=40, text=True)

    def test_committed_contract(self):
        result = self.generate(ROOT, '--check')
        self.assertEqual(result.returncode, 0, result.stderr)
        schema = json.loads((ROOT / SCHEMA).read_text())
        self.assertEqual(schema['payload']['appId']['enum'], [schema['appId']])
        self.assertEqual(schema['payload']['channel']['enum'], schema['channels'])
        self.assertEqual(schema['kinds'], {
            'linux-tarball': ['x64'], 'windows-installer': ['x64'],
            'windows-portable': ['x64'], 'macos-tarball': ['arm64'],
        })

    def test_missing_and_stale(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for path in (SCRIPT, SCHEMA):
                (root / path).parent.mkdir()
                shutil.copyfile(ROOT / path, root / path)
            self.assertNotEqual(self.generate(root, '--check').returncode, 0)
            self.assertEqual(self.generate(root).returncode, 0)
            original = (root / OUTPUT).read_bytes()
            schema = json.loads((root / SCHEMA).read_text())
            schema['manifestMaxBytes'] += 1
            (root / SCHEMA).write_text(json.dumps(schema))
            self.assertNotEqual(self.generate(root, '--check').returncode, 0)
            self.assertEqual((root / OUTPUT).read_bytes(), original)
            self.assertEqual(self.generate(root).returncode, 0)
            self.assertIn('appUpdateManifestMaxBytes = 262145;', (root / OUTPUT).read_text())
            self.assertEqual(self.generate(root, '--check').returncode, 0)
