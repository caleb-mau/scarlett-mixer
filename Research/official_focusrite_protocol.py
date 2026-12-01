"""Offline, independently documented Focusrite DCP / XMOS image structures.

These facts were recovered from Focusrite Control 2 version 1.1232.0.0's
USBDevice_OSX and DeviceBase host functions and XMOS's published sc_flash.
No device I/O, firmware writes, USB transport, or proprietary payload included.
"""
from dataclasses import dataclass
from pathlib import Path
import struct


# Command category and index pairs recovered from Focusrite host code.
# Mutation entries are included for forensic identification ONLY.
HOST_COMMANDS = {
    "peak_capabilities": (1, 0, False),
    "peak_values": (1, 1, False),
    "mixer_coefficients": (2, 1, False),
    "routing_capabilities": (3, 0, False),
    "get_routes": (3, 1, False),
    "set_routes": (3, 2, True),
    "flash_capabilities": (4, 0, False),
    "flash_segment_info": (4, 1, False),
    "flash_erase": (4, 2, True),
    "flash_erase_progress": (4, 3, False),
    "flash_program": (4, 4, True),
    "flash_read": (4, 5, False),
    "flash_crc32": (4, 6, False),
}
XMOS_TOOLS13_IMAGE_TAG = 0x00FF51DE
XMOS_LEGACY_IMAGE_TAG = 0x01A551E5
REQUEST_HEADER_LENGTH = 16


def dcp_command_id(category: int, index: int) -> int:
    """Focusrite USBDevice::transferRequest: 12-bit category + 12-bit index."""
    if not (0 <= category <= 0xFFF and 0 <= index <= 0xFFF):
        raise ValueError("category/index must fit in 12 bits")
    return (category << 12) | index


def command_id(name: str) -> int:
    category, index, _mutating = HOST_COMMANDS[name]
    return dcp_command_id(category, index)


def describe_command(value: int) -> tuple[str, bool] | None:
    for name, (category, index, mutating) in HOST_COMMANDS.items():
        if dcp_command_id(category, index) == value:
            return name, mutating
    return None


def build_dcp_request_packet(
    category: int, index: int, sequence: int, payload: bytes = b"", remaining_chunks: int = 0
) -> bytes:
    """Build an offline example of Focusrite USBDevice::transferRequest framing.

    This produces bytes IN MEMORY, not a USB transmission. The 16-byte
    header was recovered from the official application's ARM64 code.
    The second dword packs the 16-bit payload size and 16-bit TX sequence.
    Byte 12 stores the number of chunks remaining after this one.
    """
    if not 0 <= sequence <= 0xFFFF:
        raise ValueError("USB DCP sequence must fit in 16 bits")
    if not 0 <= remaining_chunks <= 0xFF:
        raise ValueError("remaining chunks must fit in 8 bits")
    if not isinstance(payload, bytes) or len(payload) > 0xFFFF:
        raise ValueError("payload must be bytes no longer than 65535")
    header = struct.pack(
        "<IHHIB3x", dcp_command_id(category, index),
        len(payload), sequence, 0, remaining_chunks
    )
    assert len(header) == REQUEST_HEADER_LENGTH
    return header + payload


def build_flash_read_payload(segment: int, offset: int, requested_size: int) -> bytes:
    """Encode the 12-byte request used by DeviceBase::downloadNvm.

    Offline representation ONLY. Does not transmit to the hardware.
    """
    for number in (segment, offset, requested_size):
        if not (0 <= number <= 0xFFFFFFFF):
            raise ValueError("NVM read fields must be unsigned 32-bit")
    if requested_size == 0:
        raise ValueError("requested_size must be positive")
    return struct.pack("<III", segment, offset, requested_size)


def decode_flash_read_payload(payload: bytes) -> tuple[int, int, int]:
    if len(payload) != 12:
        raise ValueError("NVM read payload must contain exactly 12 bytes")
    return struct.unpack("<III", payload)


def bit_reverse_byte(value: int) -> int:
    return int(f"{value:08b}"[::-1], 2)


BIT_REVERSE_TABLE = bytes(bit_reverse_byte(value) for value in range(256))


def decode_xmos_flash_header(data: bytes) -> "XmosImageHeader":
    """Read only verified XMOS Tools13 fields, without decoding the payload.

    XMOS sc_flash applies byterev(bitrev(word)) to header words. In a
    little-endian file this corresponds to reversing bits within each byte.
    """
    if len(data) < 28:
        raise ValueError("XMOS image header must be at least 28 bytes")
    tag = int.from_bytes(data[0:4].translate(BIT_REVERSE_TABLE), "little")
    if tag != XMOS_TOOLS13_IMAGE_TAG:
        raise ValueError("No XMOS Tools13 image tag at offset zero")
    version = int.from_bytes(data[20:24].translate(BIT_REVERSE_TABLE), "little")
    declared_size = int.from_bytes(data[24:28].translate(BIT_REVERSE_TABLE), "little")
    if declared_size < 28 or declared_size > len(data):
        raise ValueError("Declared XMOS image size exceeds available data")
    return XmosImageHeader(tag=tag, version=version, declared_size=declared_size, file_size=len(data))


@dataclass(frozen=True)
class XmosImageHeader:
    tag: int
    version: int
    declared_size: int
    file_size: int

    @property
    def trailing_bytes(self) -> int:
        return self.file_size - self.declared_size


def inspect_file(path: Path) -> XmosImageHeader:
    return decode_xmos_flash_header(path.read_bytes())


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description="Offline XMOS flash-image header inspection (no device access)")
    parser.add_argument("image", type=Path)
    args = parser.parse_args()
    header = inspect_file(args.image)
    print(f"tag=0x{header.tag:08x}, version={header.version}, declared_image_bytes={header.declared_size}, trailing_bytes={header.trailing_bytes}")
