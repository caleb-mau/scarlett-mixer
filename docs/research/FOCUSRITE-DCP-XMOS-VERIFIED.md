# Focusrite Control 2: independent USB command recovery and XMOS flash image

Status: official host command implementation verified, device firmware dispatcher not yet verified.

All command IDs were recovered directly from Focusrite Control 2 1.1232.0.0's arm64 executable in Ghidra. The raw 2452 firmware image was acquired through a separate authorized read-only USB dump, and its format was cross-checked with XMOS's open-source flash library. We did NOT copy these findings from Linux drivers.

## Official app's concrete native USB transport

| Entry in original executable | Address | Verified behavior |
|---|---|---|
| Pal::USBDevice::transferRequest | 0x100ac56f0 | Packs category/index into command ID and sends 16-byte-header request |
| Pal::USBDevice::transferResponse | 0x100ac5d0c | Receives response and checks opcode / sequence |
| Pal::USBDevice::dcpCommand | 0x100ac632c | Request, acknowledgement and response pipeline |
| Pal::USBDevice::initialise | 0x100ac362c | Reads global device information |
| DeviceBase::cacheNvmCapabilities | 0x100abd268 | NVM category/index 4/0 and 4/1 |
| DeviceBase::downloadNvm | 0x100abf558 | NVM category/index 4/5 with three 32-bit request fields |
| DeviceBase::programNvmSegment | 0x100abf1dc | Firmware **write** |
| DeviceBase::calculateNvmCrc32 | 0x100abf8e4 | Firmware CRC |
| DeviceBase::getRouter | 0x100abda24 | Routing 3/1 |
| DeviceBase::getMixerCoeffs | 0x100abdf24 | Mixer 2/1 |
| DeviceBase::getPeaks | 0x100abe1b8 | Metering 1/1 |

Focusrite packet dispatch encodes: command = ((category & 4095) << 12) | (index & 4095).

USB control request: OUT type 0x21, request 2; IN type 0xA1, request 3; initialization IN type 0xA1, request 0. The request and response have a 16-byte header, check command ID and sequence; transfer code splits large transfers into chunks.

An independent offline 16-byte DCP request header builder now reproduces command ID, payload size, TX sequence, reserved zeros and remaining-chunk byte as observed in the original app. It never opens any USB device.\n\nThe 12-byte NVM READ payload consists of **three little-endian uint32 fields**: segment index, byte offset, and requested length. The corresponding command ID is **0x4005**.

## Original Focusrite host command IDs

| ID | Operation | Mutating? |
|---|---|---|
| 0x1000 | Peak meter capabilities | No |
| 0x1001 | Read peak meters | No |
| 0x2001 | Read mixer coefficients | No |
| 0x3000 | Router capabilities | No |
| 0x3001 | Read routes | No |
| 0x3002 | Set routes | YES |
| 0x4000 | NVM capabilities | No |
| 0x4001 | NVM segment information | No |
| 0x4002 | Erase NVM segment | DESTRUCTIVE |
| 0x4003 | Poll erase progress | No |
| 0x4004 | Program NVM segment | DESTRUCTIVE |
| 0x4005 | Read NVM segment | No |
| 0x4006 | Calculate NVM CRC32 | No |

These are command implementations in Focusrite's HOST application. Whether any particular Scarlett firmware accepts them must be separately validated. Do not treat USB control bRequest numbers as the DCP category/index.

## XMOS device firmware image validation

User-owned Scarlett Solo 4th Gen, firmware 2452, App_Upgrade segment:

- Partition: 262144 bytes.
- SHA-256: 46ab1298d11a524e46d7d9dd8914b0ac5485da0e21ed42fff62a064699e5b87d
- Raw first 4 bytes: 7b 8a ff 00.
- Bit-reversal within each byte produces 0x00FF51DE, XMOS Tools13 format tag.
- Decoded XMOS version at word 5: 1.
- Decoded declared image length at word 6: 166256 bytes.
- Last non-0xFF byte boundary: 166256 bytes, EXACT match.
- Remaining 95888 bytes are FF-padded space.

The independently obtained XMOS flash reference is xcore/sc_flash, revision c39116c, module_flash/src/flashlib.c. The host application binary, firmware bytes and decompiled C remain in ignored user-local build/research paths; none are checked into the repository.

## Scope and limitations

- Ghidra 12.2 and the version-matched Ghidra-Rare xCORE extension v1.1.0 have been installed and tested on the Mac, with XS1, XS2 and XS3 definitions.
- A separate bit-corrected research binary was imported into Ghidra for offline disassembly. The true executable section boundaries and CPU variant remain unverified.
- Official XMOS XFLASH includes an offline image analyzer, but downloading XTC Tools from XMOS returned HTTP 406 on this host; XFLASH has NOT been run or installed.
- No firmware commands were sent to the physical Scarlett in this round of analysis.
- No flash writes, erase, reset, USB driver takeover, or proprietary firmware publication were performed.
- Device-side DCP command handler locations are unknown, despite real host implementation confirmation.

To reproduce the independent tests offline:

    python3 -m unittest discover -s Research -p test_official_focusrite_protocol.py -v
    python3 Research/official_focusrite_protocol.py /path/to/user-owned-App_Upgrade.bin

## Next technical milestones

1. Obtain official XMOS XFLASH through a trusted, authorized download and run offline image analysis.
2. Recover real executable section addresses and verify ISA variant from section headers.
3. Trace device-side inbound USB dispatcher to category 4 index 5 and compare field layout with the host-side 12-byte read request.
4. Capture an authorized read-only request/response transcript from hardware and verify the exact packet fields.
5. Wire independently written read-only discovery to a device adapter with explicit model capability checks.

## Cleanroom C++ implementation (MixSpan)

The portable, independent C++20 header is USBControl/FocusriteDcp.hpp. It
provides typed DCP command identifiers, a strictly read-only request builder,
a 12-byte flash-read parameter serializer, response-header validation and
XMOS Tools 13 header identification. It performs no USB I/O and has no
dependencies on Focusrite proprietary code.

Tests:
    cmake -S USBControl -B build/focusrite-protocol -DCMAKE_BUILD_TYPE=Release
    cmake --build build/focusrite-protocol --config Release
    ctest --test-dir build/focusrite-protocol -C Release --output-on-failure

The native host CMake build also runs MixSpanFocusriteReadOnlyProtocol
in normal macOS, Windows and Linux CI checks. GitHub Actions additionally
runs the Python offline firmware-header regression suite.

The user's full Ghidra decompiler exports remain in the ignored local
build/research/focusrite-official/ghidra/output/all-readable directory;
they are NOT compilable and must not be bundled or redistributed.

## Readable host C++ reconstruction and limitations

Ghidra has now indexed 1579 original C++ host symbols, attached class and
method names to 372 functions, and exported all 372 C-like pseudocode bodies
locally (zero decompile errors). A focused list of 49 firmware, USB and routing
functions is also available. The reconstructed files stay under the ignored
build/research/focusrite-official/ghidra/output/all-readable directory.
Return types, local names and indirect control flow may be inferred by Ghidra,
so these are not a complete or compilable reconstruction of Focusrite source.

The independently written USBControl/FocusriteDcp.hpp now provides a typed
read-only request builder, response header validation, bounded 1024-byte
flash read schedule, and XMOS Tools13 format parser. It is compiled as C++20
and tested from the NativeHost CMake target on CI. The local 2452 App_Upgrade
image also passes direct C++ format and padding validation, without being
included in the repository.

Most 8-KiB windows of the recovered firmware image have approximately
7.97 bits/byte entropy. Compression and encryption are possibilities; neither
is established. Until the XMOS code/data boundaries and actual CPU variant
are independently verified, arbitrary XCore disassembly must not be treated
as confirmed device-side USB-command handlers.

## Expanded full host decompilation export

The local symbol pass was expanded to all 1579 indexed vendor functions. The
Ghidra project now has 1579 functions with recovered C++ class/method names.
Of these, 1578 generated Ghidra C-like pseudocode successfully. One unrelated
third-generation device emulation method (deferredSaveToFlashEmulation at
0x100139f30) exceeded both the normal 12-second and extended 90-second
decompilation budgets. Its symbol and function are recovered, but its full
body is not yet available as C pseudocode. The local INDEX.tsv explicitly
marks this failure. Further original app functions outside the 1579-function
selected index are not claimed as recovered.

Ghidra's reconstructed code may still contain param_1, uVar and indirect
function pointer calls; these are not original C++ identifiers or types.
The newly written USBControl C++ source is the readable, compilable
cleanroom equivalent for the verified subset of protocol behavior.

## Read-only C++ host-session reconstruction

USBControl/FocusriteDcpSession.hpp builds readable, independently implemented
C++20 classes for the verified subset of Focusrite host-side behavior:

- IFrameExchange abstracts USB control requests, interrupt acknowledgements,
  and response fetching. No device I/O is implemented in this module.
- ReadOnlyDcpSession encodes the verified category/index and sequence framing,
  checks response sizes, sequence/opcode, device errors, and reserved bytes.
- ReadOnlyNvmReader reconstructs bounded 0x4005 NVM segment readback from
  three uint32 fields (segment index, byte offset, length). It cannot issue
  firmware writes, erases, or resets.

The source is a cleanroom model grounded in recovered host methods, not an
attempt to compile original Focusrite decompiler output. The original app
cannot be rebuilt exactly from reconstructed pseudocode. This module is
transport-independent and can be integrated with a model-validated USB
implementation later.

USBControl/test_focusrite_session.cpp uses an in-memory fake device, tests
multi-chunk read reassembly and deliberately malformed replies, and verifies
that flash program commands are rejected before reaching the transport.

    g++ -std=c++20 -Wall -Wextra -Werror USBControl/test_focusrite_session.cpp -o /tmp/mixspan-focusrite-session
    /tmp/mixspan-focusrite-session

The test is also included in native CMake/CTest for macOS, Windows and Linux.
