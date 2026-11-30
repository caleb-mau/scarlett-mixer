# Scarlett Solo 4th Gen read-only firmware segment backup

Original USB implementation: USBControl/scarlett2_probe.c. Tested on a
user-owned Solo 4th Gen, VID 0x1235, PID 0x8218, firmware 2452.

Commands:

    bash USBControl/build-probe.sh
    build/scarlett2_probe 0x8218 --list-flash
    build/scarlett2_probe 0x8218 --dump-firmware /private/new/file.bin

Firmware flash metadata is read with INFO_FLASH (0x4000) and INFO_SEGMENT
(0x4001). The actual segment is copied with READ_SEGMENT (0x4005), from the
published Linux Scarlett2 USB protocol. No flash write/erase/reset opcode
is issued. The tool rejects all segment names except App_Upgrade, refuses
unexpected sizes, uses <= 1024-byte chunks, and never overwrites existing
files. Partial files are discarded if any read fails. The .bin represents
only App_Upgrade, NOT the entire device flash.

Actual read from Scarlett Solo hardware, Nov 30 2026:
- 262144 bytes, firmware 2452 App_Upgrade segment
- SHA-256 46ab1298d11a524e46d7d9dd8914b0ac5485da0e21ed42fff62a064699e5b87d
- Second USB read byte-for-byte identical
- User copy: ~/Downloads/Scarlett-Solo-4th-Gen-Firmware-2452-App_Upgrade.bin
- No recovery image, settings, calibration, flash, erase or USB reset touched

Requires exclusive access to Scarlett2 vendor control interface 3, which
may already be claimed by Focusrite Control 2. Do not force-detach an
active vendor driver or automatically run firmware dump on app startup.

Manufacturer firmware is proprietary, and the extracted .bin must remain
in user-local storage, not the open-source repo.
