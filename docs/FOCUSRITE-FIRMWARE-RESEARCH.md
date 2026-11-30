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

## Actual connected Scarlett Solo firmware dumped successfully (Nov 30, 2026)

The public Linux Scarlett2 driver documents read-only USB flash commands:
INFO_FLASH = 0x4000, INFO_SEGMENT = 0x4001, and READ_SEGMENT = 0x4005.
The original implementation in USBControl/scarlett2_probe.c can now query flash
partition metadata and read the explicitly named App_Upgrade partition.

The **physical Scarlett Solo 4th Gen (VID 1235, PID 8218, firmware 2452)** reported:

| Segment | Name | Size | Read |
| ---: | --- | ---: | --- |
| 0 | App_Gold | 262144 bytes | No, preserved recovery firmware |
| 1 | App_Upgrade | 262144 bytes | **Yes, read twice** |
| 2 | App_Disk | 196608 bytes | No |
| 3 | App_Env | 65536 bytes | No |
| 4 | App_Settings | 262144 bytes | No |

The **actual current firmware** App_Upgrade partition was saved at:
~/Downloads/Scarlett-Solo-4th-Gen-Firmware-2452-App_Upgrade.bin

SHA-256:
46ab1298d11a524e46d7d9dd8914b0ac5485da0e21ed42fff62a064699e5b87d

Independent reads of the exact same 262144-byte partition were byte-for-byte
identical (cmp passed). The raw partition is not the same as a wrapped
SCARLETT-format distributed firmware package. No recovery, settings, calibration
or other flash segment was read or written, and no firmware flash, erase, reboot
or device reset occurred.

To inspect firmware with explicit read-only opt-in:

    bash USBControl/build-probe.sh
    build/scarlett2_probe 0x8218 --list-flash
    build/scarlett2_probe 0x8218 --dump-firmware /private/new/output.bin

These commands need vendor USB interface access, which may be held by Focusrite
Control 2 or another app. Never forcibly detach an audio interface or overwrite
an existing output file. The full USB dump procedure and validation are in
USBControl/FIRMWARE-READBACK.md.

The firmware image is stored privately on the owner's Mac, **not in GitHub**.
The restrictive manufacturer firmware license is retained in research copies.
The image has not been converted to compilable C++ source. It is an actual
firmware partition, **not a complete whole-device flash backup**.

## Firmware-version compatibility rules

- Treat USB VID/PID and firmware version as an explicit protocol-mapping key. Never reuse a memory offset from firmware 2417 on 2452 without independent verification.
- Separate Scarlett2 and FCP protocols. Large fourth-generation devices need a separate FCP adapter; do not target their controls using a Solo packet.
- Optional physical controls remain disabled unless the adapter advertises the capability and firmware-specific implementation. Direct audio streaming through OS Core Audio/USB remains functional even without vendor control.
- Use readback for every hardware change, bounded retries and a single persistent USB control worker. No hardware command belongs on a real-time DSP callback.

## Implementation direction

Vendor firmware is not needed for the universal mixer. Focus on interfaces, host PCM sample capture/render and device capabilities. Hardware protocol support should be a separately tested enhancement with no dependency on firmware decompilation.
