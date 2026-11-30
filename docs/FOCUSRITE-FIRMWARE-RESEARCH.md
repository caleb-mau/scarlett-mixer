# Focusrite firmware availability and safety review
Date: 2026-11-30.

## Public sources inspected

- https://github.com/geoffreybennett/scarlett2-firmware (Scarlett Solo, 2i2, 4i4 4th Gen and older models).
- https://github.com/geoffreybennett/scarlett4-firmware (large 4th Gen models using FCP).
- https://github.com/geoffreybennett/scarlett2 (read/write firmware management utility for supported Linux devices).
- https://github.com/geoffreybennett/fcp-support (FCP hardware control and firmware update framework).
- https://github.com/geoffreybennett/linux-fcp (kernel USB control protocol and model tables).
- https://support.focusrite.com/hc/en-gb/articles/13289679039378-Focusrite-Control-2-Release-Notes (manufacturer release history).

These firmware images were cloned only into ignored build/research folders on the user's Mac. No firmware is committed to this repository, read back from a connected device, loaded into Ghidra, or flashed. The official Focusrite firmware license included with each public repository explicitly prohibits firmware reverse engineering, decompilation and disassembly. Respect this license. We can learn the independently authored hardware protocols from open-source drivers and use official firmware only through its supported update tools.

## Verified local public file metadata

- scarlett2-1235-8218-2417.bin: public Scarlett2 package, VID 1235, PID 8218 (Solo 4th Gen), version 2417, 160052 bytes. Header begins with ASCII SCARLETT and exposes numeric metadata.
- scarlett4-1235-821d-2778.bin: public FCP package, VID 1235, PID 821d, version 2778, 1118176 bytes. Header begins with ASCII SCARLBOX and differs from smaller Scarlett2.
- The connected Solo 4th Gen previously reported firmware 2452, not 2417. Focusrite Control 2 1.1210.0 (Oct 20, 2026) includes 2452, and Linux Scarlett driver maintainers released compatibility changes for that firmware. Using the older 2417 image would be a downgrade, not a backup of the connected unit.

The original read-only parser is Research/firmware_metadata.py. It only inspects header metadata and has synthetic tests. Its documented field layouts are limited to inspected package headers and should not be assumed universal.

## Why not dump or rebuild a live firmware image

A published USB firmware-update protocol is not a documented whole-flash readout or a guaranteed way to recover the exact installed firmware. Some devices permit version, config segment or status reads but protect executable flash. Writing, erasing, resetting to bootloader or guessing raw USB memory commands risks losing audio, bricking hardware or changing the USB interface without a recovery path.

Do not invoke erase-firmware, reset-config, update or undocumented raw memory reads on an attached Scarlett as part of discovery. Only opt-in, read-only descriptors and supported documented status queries are within initial hardware discovery scope. Before adding firmware backup support to any adapter, verify a non-destructive readback capability from published hardware/vendor documentation and test it on supported devices with recovery procedures.

## Firmware-version compatibility rules

- Treat USB VID/PID and firmware version as an explicit protocol-mapping key. Never reuse a memory offset from firmware 2417 on 2452 without independent verification.
- Separate Scarlett2 and FCP protocols. Large fourth-generation devices need a separate FCP adapter; do not target their controls using a Solo packet.
- Optional physical controls remain disabled unless the adapter advertises the capability and firmware-specific implementation. Direct audio streaming through OS Core Audio/USB remains functional even without vendor control.
- Use readback for every hardware change, bounded retries and a single persistent USB control worker. No hardware command belongs on a real-time DSP callback.

## Implementation direction

Vendor firmware is not needed for the universal mixer. Focus on interfaces, host PCM sample capture/render and device capabilities. Hardware protocol support should be a separately tested enhancement with no dependency on firmware decompilation.
