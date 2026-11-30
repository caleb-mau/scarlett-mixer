# Focusrite Control 2 reverse engineering and update investigation
Date: November 30, 2026. Source: the original vendor-signed macOS application
installed on the user's Mac, downloaded official stable and beta DMGs, and
a physical Scarlett Solo 4th Gen. This document contains no proprietary code.

## Verified official application and release endpoints

- Installed Focusrite Control 2 version: **1.1232.0.0**
- Bundle identifier: com.focusrite.control
- Developer ID signer: Focusrite Audio Engineering Ltd (7VYBQV3T2Q)
- Public stable Sparkle feed:
  https://releases.focusrite.com/com.focusrite.focusrite-control/release/focusrite-control.release.mac.xml
- Public beta Sparkle feed:
  https://releases.focusrite.com/com.focusrite.focusrite-control/beta/focusrite-control.beta.mac.xml
- Latest observed official stable at investigation: 1.1232.0 (Nov 26, 2026)
- Latest observed official beta: 1.1239.0 (Nov 27, 2026)
- Stable DMG:
  https://releases.focusrite.com/com.focusrite.focusrite-control/release/Focusrite-Control-2-1.1232.0.0.dmg
- Beta DMG:
  https://releases.focusrite.com/com.focusrite.focusrite-control/beta/Focusrite-Control-2-Beta-1.1239.0.0.dmg

The public 107 MB stable and 95 MB beta images were downloaded locally into
the ignored build/research/focusrite-official directory. The beta was mounted
read-only without installation. App frameworks include JUCE, libusb.dylib and
Sparkle. These URLs identify application update feeds, NOT a proven standalone
Scarlett Solo firmware download endpoint. No URL is invented.

The Focusrite Control 2 app's local log shows it upgraded the Solo from
firmware 2417 to 2452 on Nov 29, reconnected and restored settings successfully.

## Extracted encrypted manufacturer firmware

The installed signed Focusrite universal app executable includes eight valid
embedded ZIP copies, representing four unique product firmware packages, each
with a manufacturer manifest and three encrypted components. Extracted all 12
components locally and verified every manifest SHA-256 against exact bytes.

| Hardware | Leapfrog | ESP32 | XMOS |
| --- | --- | --- | --- |
| Scarlett 16i16 4th Gen | 4.2.2175.0 | 1.0.493.0 | 4.0.2827.0 |
| Scarlett 18i16 4th Gen | 4.2.2175.0 | 1.0.493.0 | 4.0.2827.0 |
| Scarlett 18i20 4th Gen | 4.2.2175.0 | 1.0.493.0 | 4.0.2827.0 |
| ISA C8X | 4.2.2179.0 | 1.0.493.0 | 4.0.2843.0 |

The current 1.1239 beta has one unique matching ISA C8X firmware package.
The embedded files are marked encrypted by Focusrite's own manifests; they
are not instantly recompilable source. The source-independent manifest
reader Research/focusrite_app_firmware_inventory.py can inspect an official
app and validate component hashes without copying the blobs to GitHub.

## Recovered native C++ routing and USB interfaces

The original arm64 signed binary retains native symbols identifying:

- Scarlett VirtualMixer: setLevel, setMixLevel, setMute, setMixMute,
  setPan, setSolo, getters and source/mix validation.
- Scarlett Routing: toAdaRouting, fromAdaRouting, toAdaRoutings,
  toValueTree, plus actions AddChannelToMixer and SetOutputRouting.
- Scarlett DeviceMediator: hardware state and route event dispatch.
- FCP StandardFirmwareBehaviour: getFirmwareVersion,
  getFirmwareSegments, downloadFirmwareSegment, updateFirmwareSegment.
- FCP meter levels, Pal USB transfer code, thread-safe USB state,
  JUCE message dispatcher, thread pool and Core Audio routines.

The method names prove these routines exist; they do NOT establish identical
capabilities on Scarlett Solo, which uses a different Scarlett2 USB protocol.

## Actual Ghidra 12.2 decompilation

The signed application's arm64 slice was extracted and analyzed in Ghidra.
Whole-program analysis discovered **66 functions matching relevant firmware/
routing patterns**, of which **32 were decompiled** for the selected export.
A second direct address-based analysis separately decompiled seven key
methods: setLevel, setMute, setSolo, setPan, Routing_toAdaRouting,
FCP_downloadFirmwareSegment, and FCP_MeterLevelsFromStaticRouting.

Observed: setLevel and setPan validate the mix/source combination before
modifying distinct fields in per-source mixer state. The mute and solo paths
have more involved group-specific logic. Routing_toAdaRouting translates the
app state and routing validity flags into an ada routing value. FCP firmware
download delegates through device-specific virtual behavior, so its existence
does not prove that Solo has the same FCP interface.

Ghidra-generated types and indirect branches remain approximate. None of
these exports is original compilable vendor C++. Proprietary generated C,
function indexes and feed XML are available privately on the user's Mac:
~/Downloads/Focusrite-Control2-ReverseEngineering/

No vendor code/artwork/firmware is committed to Scarlett Mixer.

## Physical USB investigation and firmware result

The physical Solo exposes audio control interface 0, playback interface 1,
capture interface 2, and Focusrite vendor control interface 3, interrupt
endpoint 0x83. Standard USB DFU is not advertised.

The independently implemented Scarlett2 USB helper successfully listed
all five flash segments and read the 262144-byte App_Upgrade partition of
installed firmware **2452**, twice, producing an identical SHA-256 hash.
Readback of other flash partitions was deliberately excluded. See
docs/FOCUSRITE-FIRMWARE-RESEARCH.md and USBControl/FIRMWARE-READBACK.md.

## Scarlett Mixer architecture conclusions

Keep a physical OS audio backend separate from a USB vendor-control worker,
and implement our own independent software mixer. Use the Focusrite app's
state validation, hardware events, and per-mix route patterns as interface
research, not copied code. Generic audio devices must still work without any
Focusrite-specific driver. Use WebSockets for control and timestamped
RTP/WebRTC transports for network audio.

No firmware update, erase, flash or factory reset happened in this research.
