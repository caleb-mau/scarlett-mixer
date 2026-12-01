"""Exercise registry validation against isolated synthetic manifests."""
import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class RegistryTests(unittest.TestCase):
    def test_schema_rejections(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            shutil.copytree(ROOT / "adapters", root / "adapters")
            (root / "scripts").mkdir()
            shutil.copy(ROOT / "scripts/check_registry.py", root / "scripts")
            manifest = next((root / "adapters/registry").glob("*.json"))
            original = json.loads(manifest.read_text())
            def run():
                return subprocess.run([sys.executable, "-O", str(root / "scripts/check_registry.py")], capture_output=True)
            self.assertEqual(run().returncode, 0)
            for patch in ({"manufacturer": ""}, {"model": 123},
                          {"platforms": "macos"}, {"capabilities": {}},
                          {"schemaVersion": True}, {"notes": "x" * 701},
                          {"usb": {"vendorId": "0x1235", "productId": "0x8218", "extra": True}}):
                with self.subTest(patch=patch):
                    manifest.write_text(json.dumps(original | patch))
                    self.assertNotEqual(run().returncode, 0)


if __name__ == "__main__":
    unittest.main()
