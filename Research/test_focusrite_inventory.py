from io import BytesIO
from pathlib import Path
from hashlib import sha256
import json
import sys
import tempfile
import unittest
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).parent))
from focusrite_app_firmware_inventory import inventory


class FocusriteInventoryTests(unittest.TestCase):
    def test_manifest_with_verified_hash_and_embedded_data(self):
        data = b"example synthetic flash segment, not actual firmware"
        package = BytesIO()
        with ZipFile(package, "w") as zipfile:
            zipfile.writestr("component", data)
            zipfile.writestr("manifest.json", json.dumps({
                "product": "Synthetic Audio Device",
                "components": [{
                    "name": "example",
                    "version": "1.0",
                    "bin": {
                        "path": "component",
                        "sha256": sha256(data).hexdigest(),
                        "encrypted": False,
                    },
                }],
            }))
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "dummy.bin"
            path.write_bytes(b"prefix" + package.getvalue() + b"suffix")
            results = inventory(path)
            self.assertEqual(len(results), 1)
            self.assertEqual(results[0]["product"], "Synthetic Audio Device")
            self.assertEqual(results[0]["components"][0]["bytes"], len(data))

    def test_bad_sha_is_rejected(self):
        package = BytesIO()
        with ZipFile(package, "w") as zipfile:
            zipfile.writestr("payload", b"bad")
            zipfile.writestr("manifest.json", json.dumps({
                "product": "Do Not Trust",
                "components": [{
                    "name": "corrupted",
                    "version": "1",
                    "bin": {
                        "path": "payload",
                        "sha256": "0" * 64,
                    },
                }],
            }))
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "dummy.bin"
            path.write_bytes(package.getvalue())
            self.assertEqual(inventory(path), [])


if __name__ == "__main__":
    unittest.main()
