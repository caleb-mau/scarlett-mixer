import tempfile
import unittest
from pathlib import Path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parent))
from firmware_metadata import identify

class FirmwareHeaderTests(unittest.TestCase):
    def test_scarlett2_synthetic_header(self):
        with tempfile.TemporaryDirectory() as temp:
            p=Path(temp)/"test.bin"
            p.write_bytes(b"SCARLETT"+bytes.fromhex("12 35 82 18 00 00 09 71")+bytes(20))
            got=identify(p)
            self.assertEqual(got["version"],2417)
            self.assertEqual(got["pid"],"8218")
    def test_fcp_synthetic_header(self):
        with tempfile.TemporaryDirectory() as temp:
            p=Path(temp)/"fcp.bin"
            p.write_bytes(b"SCARLBOX"+bytes.fromhex(
              "12 35 82 1d 00 00 00 03 00 00 00 00 00 00 0a da")+bytes(10))
            got=identify(p)
            self.assertEqual(got["version"],2778)
            self.assertEqual(got["family"],"FCP package")
    def test_unknown_firmware_rejected(self):
        with tempfile.TemporaryDirectory() as temp:
            p=Path(temp)/"unknown.bin"
            p.write_bytes(b"\x00"*64)
            with self.assertRaises(ValueError):
                identify(p)
if __name__=="__main__":
    unittest.main()
