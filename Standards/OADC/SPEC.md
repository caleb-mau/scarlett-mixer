# Open Audio Device Control (OADC)
**Draft 0.1, proposal only.** Maintainers: MixSpan contributors.
This is a proposed interoperable device-control profile, not a recognized
USB-IF, AES, MIDI Association or other formally ratified standard.

## 1. Purpose

Allow firmware developers and applications to discover audio device
capabilities and exchange typed control values without reverse-engineering
vendor-specific desktop applications. OADC does NOT replace USB Audio Class,
CoreAudio, WASAPI, ALSA, AES67, or any PCM audio transport.

A baseline implementation MUST support discovery and typed read-only control
inspection. Writes, events, scenes and routing are optional negotiated features.

## 2. Relationship to existing standards

- USB Audio Device Class: retain class-compliant streaming, clocks and standard
  controls. An optional OADC transport uses a separate vendor-specific or HID
  interface and does not claim a new USB-IF class code.
  https://www.usb.org/document-library/usb-audio-devices-release-40-and-adopters-agreement
- AES70 / OCA: where available, software SHOULD map exposed controls onto
  existing AES70 objects rather than create a duplicate network controller.
  https://ocaalliance.github.io/aes70.html
- MIDI-CI Property Exchange: an existing way to discover and exchange JSON
  properties. A future OADC binding MAY map to an appropriately namespaced
  MIDI-CI resource, but this draft does not invent or claim one exists.
  https://midi.org/midi-2-0-property-exchange
- Open Sound Control: optional mapping for automation; OSC alone does not
  define capability permissions.
  https://github.com/CNMAT/OpenSoundControl.org/blob/master/spec-1_0.md

## 3. Capability manifest

A device exposes a bounded UTF-8 manifest as described by manifest.schema.json
and examples/example-manifest.json. Mandatory keys:

- protocol: "oadc"; version: "0.1"
- device.id: model-level identifier, not a persistent serial number;
  device.vendor, device.model, device.firmware
- revision: monotonically increasing state revision within a session
- features: optional extensions supported
- controls: stable unique paths, semantics, type, units, readable, writable,
  notifiable, requiresConfirmation, and optionally min/max/step/choices.

Control paths MUST be unique. Unknown paths return unknown_control; unknown
enum values are rejected. Numeric values MUST be finite and checked against
range and step. A manifest MAY change after a device topology change, in
which case revision must change and interested subscribers notified.

Suggested semantic terms include gain_db, mute, phantom_power, direct_monitor,
routing, meter, clock_source, sample_rate, scene and dsp_parameter. Units
must distinguish dBFS, dBu and linear gain. Controls that could disrupt audio
must be marked requiresConfirmation.

## 4. Operations (transport independent)

| Operation | Required | Direction | Purpose |
|---|---|---|---|
| HELLO | yes | host to device | negotiate version, size limits |
| MANIFEST_GET | yes | host to device | enumerate capabilities |
| CONTROL_READ | yes | host to device | fetch value and revision |
| CONTROL_SET | optional | host to device | change value with expectedRevision |
| SUBSCRIBE | optional | host to device | request event streams |
| EVENT | optional | device to host | changes, meters and faults |
| ERROR | yes | device to host | typed failure, never silent |

Every reply carries a request sequence, status and revision if relevant.
CONTROL_SET MUST be denied unless writable=true and authorized. If the host
passes expectedRevision and the device revision differs, the device MUST
respond conflict without applying the change. Property-boundary operations
SHOULD be atomic; multi-property routing needs a separately negotiated
transaction capability and MUST NOT falsely claim atomicity.

Status values: ok, unsupported, unauthorized, busy, invalid_value,
unknown_control, conflict, version_mismatch, internal_error.

## 5. Experimental USB vendor control framing

Reference/OadcFrame.hpp is an experimental reliable-frame codec, independent
of Focusrite or other vendor USB requests. It is NOT a USB-IF assigned class,
an AES70 replacement, or a production-ready network protocol.

Bytes 0..3: magic ASCII OADC
Byte 4: major = 1
Byte 5: minor = 0
Byte 6: operation code
Byte 7: flags, must be 0 (all reserved)
Bytes 8..11: sequence, uint32 little-endian
Bytes 12..15: payload length, uint32 little-endian
Bytes 16..end: UTF-8 JSON payload (prototype only)

Maximum payload is 4096 bytes. The enclosing transport MUST preserve
message boundaries or reassemble complete frames. USB HID feature reports
often cannot fit a full frame; fragmentation is NOT specified by v0.1 and
must be addressed before a production HID mapping. A transport unable to
carry complete frames must negotiate smaller messages or remain unsupported.

Operation codes: 1 HELLO; 2 MANIFEST_GET; 3 CONTROL_READ; 4 CONTROL_SET;
5 SUBSCRIBE; 6 EVENT; 7 ERROR. This prototype permits one in-flight request
per endpoint only. Unknown kinds, flags, major versions, oversized frames or
length mismatches must be rejected before payload parsing.

## 6. Security, permissions and audio safety

- No firmware update, erase, factory reset or raw-memory access is defined.
- Physical USB possession is not authorization for a disruptive control.
- Phantom power, output-level jumps, speaker routing and clock changes MUST
  require explicit user confirmation before CONTROL_SET.
- Remote mappings MUST use authenticated encryption and per-controller
  permissions (such as properly authenticated TLS 1.3); credential lifecycle
  needs a separate standard before claiming network interoperability.
- Anonymous discovery MUST NOT expose persistent serials or user labels.
- Meter streams MUST have bounded update rates and backpressure and MUST NOT
  block the real-time DSP/audio callback.
- Competing clients require explicit ownership/arbitration policies; the
  specification does not grant unlimited write access to any application.

## 7. Baseline conformance

1. Advertise a valid manifest containing at least one readable control.
2. Reject malformed frames, unknown opcodes and unsupported major versions.
3. Implement HELLO, MANIFEST_GET, CONTROL_READ and typed ERROR.
4. Never report a successful SET until a change has actually committed.
5. Preserve normal audio streaming when OADC is unavailable.
6. Document permissions, transport, max payload and update rate limits.

Optional operations may only be advertised when implemented. Minor versions
add compatible optional fields; breaking required behavior bumps the major.
Conformance tests should include malformed frames, limits, permission failure,
conflicting revision, disconnect, and a successful baseline read exchange.

## 8. Open design questions

- Should v1 be only a capability profile over AES70/MIDI-CI, with a USB
  vendor binding as a separate optional module?
- Should embedded devices use CBOR rather than JSON for compact payloads?
- Which controls should map to preexisting USB Audio Class entities?
- What is the correct USB HID fragmentation and arbitration model?
- Who governs device extensions and semantic-control identifiers?

Independent firmware developers and standards organizations must review
the proposal before anyone calls it a broadly adopted standard.
