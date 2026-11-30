#!/usr/bin/env python3
"""Validate public MixSpan device manifests using Python's standard library."""
import json
import re
from pathlib import Path

root = Path(__file__).resolve().parents[1]
schema = json.loads((root / "adapters/schema/device-adapter.schema.json").read_text())
required = set(schema["required"])
fields = schema["properties"]
valid_capabilities = set(fields["capabilities"]["items"]["enum"])
valid_statuses = set(fields["status"]["enum"])
valid_platforms = set(fields["platforms"]["items"]["enum"])
valid_transport = set(fields["transport"]["enum"])
seen = set()
count = 0

for path in sorted((root / "adapters/registry").glob("*.json")):
    data = json.loads(path.read_text())
    assert isinstance(data, dict), f"{path}: root must be an object"
    assert required <= data.keys(), f"{path}: missing fields {required - data.keys()}"
    assert set(data) <= set(fields), f"{path}: unsupported fields {set(data) - set(fields)}"
    assert data["schemaVersion"] == 1, f"{path}: schema version"
    assert re.fullmatch(r"[a-z0-9][a-z0-9-]{3,79}", data["id"]), f"{path}: device ID"
    assert data["id"] == path.stem, f"{path}: filename must match ID"
    assert data["id"] not in seen, f"{path}: duplicate device ID"
    seen.add(data["id"])
    assert data["transport"] in valid_transport
    assert data["status"] in valid_statuses
    assert set(data["platforms"]) <= valid_platforms and data["platforms"]
    assert len(data["platforms"]) == len(set(data["platforms"]))
    assert set(data["capabilities"]) <= valid_capabilities
    assert len(data["capabilities"]) == len(set(data["capabilities"]))
    assert data["reference"].startswith("https://")
    if "usb" in data:
        for key in ("vendorId", "productId"):
            assert re.fullmatch(r"0x[0-9a-fA-F]{4}", data["usb"][key]), f"{path}: invalid {key}"
    print("PASS", data["id"], data["status"], "/".join(data["platforms"]))
    count += 1

assert count, "Device registry must not be empty"
print("MIXSPAN_REGISTRY_VALID", count)
