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
def validate(value, spec, path):
    """Validate the subset of JSON Schema used by the device registry."""
    def require(condition, message):
        if not condition:
            raise ValueError(f"{path}: {message}")

    kind = spec.get("type")
    if kind == "object":
        require(isinstance(value, dict), "expected object")
        properties = spec["properties"]
        require(set(spec.get("required", [])) <= value.keys(), "missing required fields")
        if spec.get("additionalProperties") is False:
            require(value.keys() <= properties.keys(), "unknown fields")
        for key in value.keys() & properties.keys():
            validate(value[key], properties[key], f"{path}.{key}")
    elif kind == "array":
        require(isinstance(value, list), "expected array")
        require(len(value) >= spec.get("minItems", 0), "too few items")
        for index, item in enumerate(value):
            validate(item, spec["items"], f"{path}[{index}]")
        if spec.get("uniqueItems"):
            require(len(value) == len(set(value)), "duplicate items")
    elif kind == "string":
        require(isinstance(value, str), "expected string")
        require(spec.get("minLength", 0) <= len(value) <= spec.get("maxLength", float("inf")), "invalid length")
        if "pattern" in spec:
            require(re.search(spec["pattern"], value) is not None, "invalid pattern")
    if "enum" in spec:
        require(value in spec["enum"], "invalid enum value")
    if "const" in spec:
        require(type(value) is type(spec["const"]) and value == spec["const"], "invalid constant")


seen = set()
count = 0

for path in sorted((root / "adapters/registry").glob("*.json")):
    data = json.loads(path.read_text())
    validate(data, schema, str(path))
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
