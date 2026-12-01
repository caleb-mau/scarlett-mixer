#!/usr/bin/env python3
"""Offline Scarlett2 firmware readback replay and Focusrite host-code correlation.

Consumes a *locally supplied* App_Upgrade image and previously captured flash
inventory metadata. Recreates the read-only USB request/response framing from
USBControl/scarlett2_probe.c, checks byte-perfect reconstruction, and correlates
against names/behavior of separately decompiled Focusrite Control 2 functions.

This file deliberately imports no USB, network, flash or vendor write library.
Every response is SYNTHETIC, populated from the local image, not a device.
The Focusrite update method is MODELLED ONLY; it is NEVER called.
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass
import hashlib
import json
from pathlib import Path
import re
import struct
from typing import Any

CMD_INFO_FLASH = 0x4000
CMD_INFO_SEGMENT = 0x4001
CMD_READ_SEGMENT = 0x4005
CHUNK_BYTES = 1024
HEADER = struct.Struct("<IHHII")
READ_BODY = struct.Struct("<III")
# Focusrite's original transport code initializes the command sequence at 1.
START_SEQUENCE = 1


@dataclass(frozen=True)
class FlashSegment:
    index: int
    name: str
    size: int


@dataclass(frozen=True)
class FlashInventory:
    firmware: int
    protocol: str
    interface: int
    segments: tuple[FlashSegment, ...]

    def upgrade_segment(self) -> FlashSegment:
        candidates = [s for s in self.segments if s.name == "App_Upgrade"]
        if len(candidates) != 1:
            raise ValueError("Expected exactly one App_Upgrade segment")
        segment = candidates[0]
        if segment.index == 0 or segment.size < 4096 or segment.size > 8 * 1024 * 1024:
            raise ValueError("Unsafe or invalid App_Upgrade segment")
        if segment.size % 4096:
            raise ValueError("Firmware flash segment size must be a multiple of 4096")
        return segment


def parse_flash_inventory(text: str) -> FlashInventory:
    details = re.search(r"firmware=(\d+)\s+protocol=(\S+)\s+interface=(\d+)", text)
    if details is None:
        raise ValueError("Missing physical device firmware/protocol/interface information")
    count = re.search(r"flash_segment_count=(\d+)", text)
    if count is None:
        raise ValueError("Missing flash segment count")
    segments = tuple(
        FlashSegment(int(match[0]), match[1], int(match[2]))
        for match in re.findall(r"segment=(\d+)\s+name=(\S+)\s+size=(\d+)", text)
    )
    expected = int(count[1])
    if not 1 <= expected <= 128 or len(segments) != expected:
        raise ValueError("Recorded flash inventory is incomplete or inconsistent")
    if len({s.index for s in segments}) != expected:
        raise ValueError("Duplicate flash segment indexes")
    if any(s.index != position or s.size < 1 for position, s in enumerate(segments)):
        raise ValueError("Flash segment indexes are incomplete or sizes invalid")
    inventory = FlashInventory(
        firmware=int(details[1]),
        protocol=details[2],
        interface=int(details[3]),
        segments=segments,
    )
    inventory.upgrade_segment()
    return inventory


@dataclass(frozen=True)
class ReadRequest:
    command: int
    sequence: int
    segment: int
    offset: int
    count: int

    @property
    def body(self) -> bytes:
        return READ_BODY.pack(self.segment, self.offset, self.count)

    @property
    def host_request(self) -> bytes:
        return HEADER.pack(self.command, len(self.body), self.sequence, 0, 0) + self.body


def plan_readback(inventory: FlashInventory, chunk_size: int = CHUNK_BYTES) -> list[ReadRequest]:
    if chunk_size < 1 or chunk_size > CHUNK_BYTES:
        raise ValueError("Invalid read-only Scarlett2 transfer chunk size")
    segment = inventory.upgrade_segment()
    # The proven C probe issues INIT(1), INIT(1), INFO_FLASH(2),
    # INFO_SEGMENT(3..2+segment_count), then READ_SEGMENT(3+segment_count..).
    first_read_sequence = START_SEQUENCE + 1 + len(inventory.segments) + 1
    requests = []
    for offset in range(0, segment.size, chunk_size):
        count = min(chunk_size, segment.size - offset)
        sequence = first_read_sequence + len(requests)
        if sequence > 0xFFFF:
            raise ValueError("Readback sequence would wrap")
        requests.append(ReadRequest(CMD_READ_SEGMENT, sequence, segment.index, offset, count))
    return requests


def synthetic_reply(request: ReadRequest, image: bytes) -> bytes:
    """Simulation only: make a USB-style response from already captured bytes."""
    if request.command != CMD_READ_SEGMENT:
        raise ValueError("Only read-only READ_SEGMENT requests can be replayed")
    payload = image[request.offset : request.offset + request.count]
    if len(payload) != request.count:
        raise ValueError("Firmware image is shorter than the expected flash segment")
    return HEADER.pack(request.command, len(payload), request.sequence, 0, 0) + payload


def decode_read_reply(request: ReadRequest, reply: bytes) -> bytes:
    """Match the command/sequence/length/status checks in the real C USB probe."""
    if len(reply) != HEADER.size + request.count:
        raise ValueError("USB response length mismatch")
    command, length, sequence, status, reserved = HEADER.unpack_from(reply)
    if (
        command != request.command
        or length != request.count
        or sequence != request.sequence
        or status != 0
        or reserved != 0
    ):
        raise ValueError("USB response header mismatch or device-reported error")
    return reply[HEADER.size :]


def host_code_evidence(decompiled: str | None) -> dict[str, Any]:
    """Evidence of *host* behavior, not claims about device MCU instructions."""
    required = {
        "getSegments": "firmware_getSegments_pal",
        "downloadFirmwareSegment": "StandardFirmwareBehaviour_downloadFirmwareSegment",
        "updateFirmwareSegment": "StandardFirmwareBehaviour_updateFirmwareSegment",
        "getFirmwareVersionFromAppSpace": "getFirmwareVersionFromAppSpace",
    }
    if decompiled is None:
        return {"inspected": False, "found": {}}
    return {
        "inspected": True,
        "found": {name: f"// VERIFIED_ADDR {symbol} " in decompiled
                  for name, symbol in required.items()},
        "host_call_chain": [
            "getFirmwareSegments delegates to device segment inventory",
            "downloadFirmwareSegment delegates selected segment to device interface",
            "updateFirmwareSegment accepts byte-vector + segment, computes vector length",
            "updateFirmwareSegment emits start/end progress when transfer reports success",
            "getFirmwareVersionFromAppSpace reads live AppSpace fields, not this image",
        ],
        "caution": "Host methods were statically decompiled, not executed in the replay.",
    }


def replay(image: bytes, inventory: FlashInventory, host_decompilation: str | None = None) -> dict[str, Any]:
    segment = inventory.upgrade_segment()
    if len(image) != segment.size:
        raise ValueError(
            f"App_Upgrade must match device-reported segment size: {len(image)} != {segment.size}"
        )
    requests = plan_readback(inventory)
    assembled = bytearray()
    for request in requests:
        # Synthetic USB packets only; no hardware library and no real USB I/O.
        packet = synthetic_reply(request, image)
        assembled.extend(decode_read_reply(request, packet))
    if bytes(assembled) != image:
        raise AssertionError("Simulated download does not match the actual image")

    last_content = max((idx for idx, value in enumerate(image) if value != 0xFF), default=-1)
    return {
        "simulation": True,
        "usb_device_contacted": False,
        "firmware_written": False,
        "transport_source": "USBControl/scarlett2_probe.c",
        "image_sha256": hashlib.sha256(image).hexdigest(),
        "firmware_version_from_usb_hello": inventory.firmware,
        "protocol": inventory.protocol,
        "interface": inventory.interface,
        "flash_segment_count": len(inventory.segments),
        "selected_segment": {
            "id": segment.index, "name": segment.name, "bytes": segment.size
        },
        "read_command": hex(CMD_READ_SEGMENT),
        "read_request_count": len(requests),
        "read_chunk_bytes": CHUNK_BYTES,
        "first_request": {
            "command": hex(requests[0].command),
            "sequence": requests[0].sequence,
            "body_hex": requests[0].body.hex(),
            "frame_hex": requests[0].host_request.hex(),
        },
        "last_request": {
            "sequence": requests[-1].sequence,
            "offset": requests[-1].offset,
            "count": requests[-1].count,
        },
        "full_image_round_trip_sha256": hashlib.sha256(assembled).hexdigest(),
        "byte_for_byte_reconstruction": bytes(assembled) == image,
        "non_padding_bytes": last_content + 1,
        "trailing_ff_bytes": len(image) - last_content - 1,
        "would_pass_full_segment_buffer_to_update_function": len(image) == segment.size,
        "host_update_call_executed": False,
        "host_update_packet_framing": "unknown; not inferred from readback opcodes",
        "host_code": host_code_evidence(host_decompilation),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--firmware", required=True, type=Path, help="Local App_Upgrade bytes, never uploaded")
    parser.add_argument("--flash-info", required=True, type=Path, help="Previously recorded read-only USB flash metadata")
    parser.add_argument("--ghidra", type=Path, help="Optional local host application decompilation text")
    parser.add_argument("--output", type=Path, help="Optional JSON report, no firmware content")
    options = parser.parse_args()
    inventory = parse_flash_inventory(options.flash_info.read_text(encoding="utf-8"))
    source = options.ghidra.read_text(encoding="utf-8") if options.ghidra else None
    result = replay(options.firmware.read_bytes(), inventory, source)
    report = json.dumps(result, indent=2, sort_keys=True) + "\n"
    if options.output:
        options.output.parent.mkdir(parents=True, exist_ok=True)
        options.output.write_text(report, encoding="utf-8")
    print(report, end="")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
