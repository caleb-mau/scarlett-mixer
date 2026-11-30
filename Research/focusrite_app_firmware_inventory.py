#!/usr/bin/env python3
"""Read-only inventory of Focusrite firmware packages embedded in a Mach-O.

Original Python implementation based on standard ZIP structures. No updater
execution, hardware access, firmware modification, decryption or app patching.
Only public product/version/hash metadata is returned. No binaries are copied.
"""
from pathlib import Path
from io import BytesIO
from hashlib import sha256
import argparse
import json
import re
import struct
import zipfile


def inventory(executable: Path) -> list[dict]:
    data = executable.read_bytes()
    packages: dict[str, dict] = {}
    for match in re.finditer(re.escape(b"PK\x05\x06"), data):
        end_position = match.start()
        if end_position + 22 > len(data):
            continue
        try:
            _, _, _, _, count, central_size, central_offset, comment_size = (
                struct.unpack_from("<IHHHHIIH", data, end_position)
            )
            if not 1 <= count <= 100:
                continue
            start = end_position - central_size - central_offset
            end = end_position + 22 + comment_size
            if not (0 <= start < end <= len(data)):
                continue
            if data[start:start + 4] != b"PK\x03\x04":
                continue
            with zipfile.ZipFile(BytesIO(data[start:end])) as archive:
                if "manifest.json" not in archive.namelist():
                    continue
                manifest = json.loads(archive.read("manifest.json"))
                if not isinstance(manifest, dict) or not isinstance(
                    manifest.get("components"), list
                ):
                    continue
                components = []
                for item in manifest["components"]:
                    blob = archive.read(item["bin"]["path"])
                    digest = sha256(blob).hexdigest()
                    expected = item["bin"]["sha256"].lower()
                    if digest != expected:
                        raise ValueError(f"SHA-256 mismatch for {item['name']}")
                    components.append({
                        "name": item["name"],
                        "version": item["version"],
                        "bytes": len(blob),
                        "encrypted": bool(item["bin"].get("encrypted", False)),
                        "sha256": digest,
                    })
                product = manifest["product"]
                packages[product] = {
                    "product": product,
                    "archive_bytes": end - start,
                    "components": components,
                }
        except (OSError, ValueError, KeyError, struct.error,
                zipfile.BadZipFile, UnicodeError):
            continue
    return list(packages.values())


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app_executable", type=Path)
    parser.add_argument("--json-output", type=Path)
    args = parser.parse_args()
    packages = inventory(args.app_executable)
    for package in packages:
        print(f"{package['product']} ({package['archive_bytes']} ZIP bytes)")
        for c in package["components"]:
            print(f"  {c['name']} {c['version']} {c['bytes']} bytes"
                  f" SHA256={c['sha256'][:16]}... encrypted={c['encrypted']}")
    print(f"TOTAL_FIRMWARE_PACKAGES={len(packages)}")
    if args.json_output:
        args.json_output.write_text(json.dumps(packages, indent=2) + "\n")


if __name__ == "__main__":
    main()
