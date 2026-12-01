"""Synthetic tests for Focusrite's independently recovered host protocol."""
import sys
import unittest
from pathlib import Path
import struct

sys.path.insert(0, str(Path(__file__).resolve().parent))
from official_focusrite_protocol import (
    BIT_REVERSE_TABLE, HOST_COMMANDS, XMOS_TOOLS13_IMAGE_TAG,
    build_flash_read_payload, build_dcp_request_packet, command_id, dcp_command_id,
    decode_flash_read_payload, decode_xmos_flash_header, describe_command,
)


class ProtocolTests(unittest.TestCase):
    def test_command_id_matches_disassembled_category_layout(self):
        self.assertEqual(dcp_command_id(4, 5), 0x4005)
        self.assertEqual(command_id("flash_read"), 0x4005)
        self.assertEqual(command_id("get_routes"), 0x3001)
        self.assertEqual(command_id("peak_values"), 0x1001)

    def test_reject_out_of_range_command_parts(self):
        for category, index in ((-1, 0), (0, -1), (4096, 0), (0, 4096)):
            with self.assertRaises(ValueError):
                dcp_command_id(category, index)

    def test_write_commands_are_tagged_mutating(self):
        self.assertEqual(describe_command(0x4002), ("flash_erase", True))
        self.assertEqual(describe_command(0x4003), ("flash_erase_progress", False))
        self.assertEqual(describe_command(0x4004), ("flash_program", True))
        self.assertEqual(describe_command(0x3002), ("set_routes", True))
        self.assertEqual(describe_command(0x4005), ("flash_read", False))
        self.assertEqual(describe_command(0xF00000), None)

    def test_exact_device_read_request_packet_offline(self):
        request = build_flash_read_payload(1, 0, 1024)
        framed = build_dcp_request_packet(4, 5, 1, request)
        self.assertEqual(len(framed), 28)
        self.assertEqual(framed.hex(), (
            "054000000c0001000000000000000000"
            "010000000000000000040000"
        ))
        self.assertEqual(framed[16:], request)

    def test_dcp_header_validation(self):
        for seq in (-1, 65536):
            with self.assertRaises(ValueError):
                build_dcp_request_packet(4, 5, seq)
        for chunks in (-1, 256):
            with self.assertRaises(ValueError):
                build_dcp_request_packet(4, 5, 1, remaining_chunks=chunks)

    def test_flash_read_payload_exact_layout(self):
        expected = struct.pack("<III", 1, 2048, 1024)
        self.assertEqual(build_flash_read_payload(1, 2048, 1024), expected)
        self.assertEqual(decode_flash_read_payload(expected), (1, 2048, 1024))

    def test_flash_read_validation(self):
        for args in ((0, 0, 0), (-1, 0, 1), (1, 0, 0x100000000)):
            with self.assertRaises(ValueError):
                build_flash_read_payload(*args)
        for malformed in (b"", b"\x00" * 11, b"\x00" * 13):
            with self.assertRaises(ValueError):
                decode_flash_read_payload(malformed)

    def test_xmos_tools13_header_synthetic(self):
        plain = bytearray(128)
        struct.pack_into("<I", plain, 0, XMOS_TOOLS13_IMAGE_TAG)
        struct.pack_into("<I", plain, 20, 1)
        struct.pack_into("<I", plain, 24, 96)
        encoded = bytes(plain).translate(BIT_REVERSE_TABLE)
        result = decode_xmos_flash_header(encoded)
        self.assertEqual((result.tag, result.version, result.declared_size, result.trailing_bytes),
                         (0x00FF51DE, 1, 96, 32))

    def test_unrecognized_image_rejected(self):
        with self.assertRaises(ValueError):
            decode_xmos_flash_header(b"\x00" * 128)
        with self.assertRaises(ValueError):
            decode_xmos_flash_header(b"\x00" * 5)

    def test_oversized_image_rejected(self):
        plain = bytearray(128)
        struct.pack_into("<I", plain, 0, XMOS_TOOLS13_IMAGE_TAG)
        struct.pack_into("<I", plain, 24, 500)
        with self.assertRaises(ValueError):
            decode_xmos_flash_header(bytes(plain).translate(BIT_REVERSE_TABLE))


if __name__ == "__main__":
    unittest.main()
