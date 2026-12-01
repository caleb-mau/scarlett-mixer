"""Only synthetic data. No actual firmware, USB access, or device writes."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).parent))
from scarlett_firmware_replay import (
    CHUNK_BYTES, CMD_READ_SEGMENT, HEADER, READ_BODY,
    decode_read_reply, parse_flash_inventory, plan_readback, replay, synthetic_reply
)

FLASH = """flash_segment_count=5
segment=0 name=App_Gold size=262144
segment=1 name=App_Upgrade size=4096
segment=2 name=App_Disk size=196608
segment=3 name=App_Env size=65536
segment=4 name=App_Settings size=262144
firmware=2452 protocol=Scarlett2 interface=3
App_Upgrade segment=1 bytes=4096
"""


class FirmwareReplayTests(unittest.TestCase):
    def setUp(self):
        self.inventory = parse_flash_inventory(FLASH)
        self.fake_data = (bytes(range(255)) + b"\x00") * 12 + b"\xff" * 1024

    def test_actual_scarlett_usb_request_layout(self):
        reqs = plan_readback(self.inventory)
        self.assertEqual(len(reqs), 4)
        first = reqs[0]
        self.assertEqual(first.command, CMD_READ_SEGMENT)
        self.assertEqual(first.sequence, 8)
        self.assertEqual(first.segment, 1)
        self.assertEqual(first.offset, 0)
        self.assertEqual(first.count, CHUNK_BYTES)
        self.assertEqual(first.body, READ_BODY.pack(1, 0, 1024))
        self.assertEqual(first.host_request, HEADER.pack(0x4005, 12, 8, 0, 0) + first.body)
        self.assertEqual(reqs[-1].sequence, 11)
        self.assertEqual(reqs[-1].offset, 3072)

    def test_byte_perfect_full_partition_replay_preserves_ff_padding(self):
        result = replay(self.fake_data, self.inventory)
        self.assertEqual(result["read_request_count"], 4)
        self.assertTrue(result["byte_for_byte_reconstruction"])
        self.assertEqual(result["full_image_round_trip_sha256"], result["image_sha256"])
        self.assertEqual(result["trailing_ff_bytes"], 1024)
        self.assertEqual(result["non_padding_bytes"], 3072)
        self.assertTrue(result["would_pass_full_segment_buffer_to_update_function"])
        self.assertFalse(result["host_update_call_executed"])
        self.assertFalse(result["usb_device_contacted"])

    def test_corrupt_response_headers_rejected(self):
        req = plan_readback(self.inventory)[0]
        valid = synthetic_reply(req, self.fake_data)
        self.assertEqual(decode_read_reply(req, valid), self.fake_data[:1024])
        for faulty in (
            valid[:-1],
            HEADER.pack(0x4006, 1024, req.sequence, 0, 0) + valid[16:],
            HEADER.pack(0x4005, 1024, req.sequence+1, 0, 0) + valid[16:],
            HEADER.pack(0x4005, 1023, req.sequence, 0, 0) + valid[16:],
            HEADER.pack(0x4005, 1024, req.sequence, 1, 0) + valid[16:],
            HEADER.pack(0x4005, 1024, req.sequence, 0, 1) + valid[16:],
        ):
            with self.subTest(faulty_header=faulty[:16].hex()):
                with self.assertRaises(ValueError):
                    decode_read_reply(req, faulty)

    def test_unrecognized_segment_and_bad_inventory_fail(self):
        with self.assertRaises(ValueError):
            parse_flash_inventory(FLASH.replace("App_Upgrade", "App_Gold"))
        with self.assertRaises(ValueError):
            parse_flash_inventory(FLASH.replace("flash_segment_count=5", "flash_segment_count=4"))
        with self.assertRaises(ValueError):
            parse_flash_inventory(FLASH.replace("segment=1 name=", "segment=0 name="))
        with self.assertRaises(ValueError):
            replay(self.fake_data[:-1], self.inventory)
        with self.assertRaises(ValueError):
            plan_readback(self.inventory, chunk_size=2048)

    def test_optional_real_host_decompilation_evidence_is_explicit(self):
        partial = "// VERIFIED_ADDR firmware_getSegments_pal 100126250\n"
        found = replay(self.fake_data, self.inventory, partial)["host_code"]["found"]
        self.assertTrue(found["getSegments"])
        self.assertFalse(found["downloadFirmwareSegment"])
        self.assertFalse(found["updateFirmwareSegment"])


if __name__ == "__main__":
    unittest.main()
