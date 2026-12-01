#!/usr/bin/env python3
"""Offline, read-only Focusrite firmware HEADER identification.

Reads only file magic and published metadata. Does not decrypt, disassemble,
read a USB device, change firmware, or redistribute copyrighted images.
"""
import argparse
from pathlib import Path
import struct
import sys

def identify(path: Path) -> dict:
    with path.open("rb") as stream:
        header = stream.read(32)
    if len(header) < 16:
        raise ValueError("firmware is shorter than 16 bytes")
    magic = header[:8]
    if magic == b"SCARLETT":
        if len(header) < 16:
            raise ValueError("invalid Scarlett2 header")
        vendor, product, version = struct.unpack_from(">HHI", header, 8)
        family = "Scarlett2"
    elif magic == b"SCARLBOX":
        if len(header) < 24:
            raise ValueError("invalid Scarlett4 package header")
        vendor, product = struct.unpack_from(">HH", header, 8)
        version = struct.unpack_from(">I", header, 20)[0]
        family = "FCP package"
    else:
        raise ValueError("unknown firmware header (do not guess format)")
    return dict(file=path.name, family=family, vid=f"{vendor:04x}",
                pid=f"{product:04x}", version=version, bytes=path.stat().st_size)

def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("files", nargs="+", type=Path)
    args = parser.parse_args(argv)
    for path in args.files:
        try:
            record = identify(path)
            print(f"{record['file']}: {record['family']} VID={record['vid']}"
                  f" PID={record['pid']} version={record['version']}"
                  f" size={record['bytes']} bytes")
        except (OSError, ValueError) as error:
            print(f"{path}: {error}", file=sys.stderr)
            return 2
    return 0

if __name__ == "__main__":
    sys.exit(main())
