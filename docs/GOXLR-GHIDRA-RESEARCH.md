# GoXLR App 1.6.4.014 Ghidra investigation
Date: 2026-11-30. Method: non-executing static inspection of user-provided GoXLR installer extraction and Ghidra 12.2 project files. No proprietary GoXLR code is included in this repository.

## What was actually available

Mac path: ~/Downloads/goxlr-ghidra/
- app/app/GoXLR App.exe, PE32 x86 Windows application.
- projects/GoXLRResearch.gpr and GoXLRLoudness.gpr.
- decompiled/functions.csv: 40,984 indexed rows.
- decompiled/pseudocode-0000.c through pseudocode-0081.c: 82 exported C pseudocode chunks.
- decompiled-loudness/: a separate TCLoudnessProc.dll function index and pseudocode exports.
- Ghidra export script and analysis logs.

These are decompiler approximations. Function signatures may be inferred incorrectly and FUN_* names do not identify semantics. Much of the function inventory is JUCE, runtime library, or Windows support rather than GoXLR-specific logic. Do not count 40,984 rows as 40,984 fully recovered original C++ functions.

## Observed software boundaries

1. USB DLL loading. In pseudocode-0026.c, at the Ghidra loader function around address 00621a10, code dynamically locates USB API functions through GetProcAddress after loading a DLL and checks its API version. Function names beginning TUSBAUDIO_ include enumeration, device open/close, version, PnP notifications, device event notifications, sample-rate/clock selection, volume and mute, and configuration/USB access. A prior independent analysis identified 63 dynamically resolved slots. This describes a Windows driver API integration, not an API that exists on macOS.

2. Device notification and lifetime. The same API set includes TUSBAUDIO_RegisterPnpNotification and TUSBAUDIO_ReadDeviceNotification. It points to event notifications as a useful design pattern. It does NOT prove every USB operation is asynchronous or that GoXLR permanently claims a raw USB interface. Our implementation should use native OS device notifications and maintain safe vendor-control session lifetimes.

3. Threads and synchronization. Decompiled pseudocode references JUCE ThreadPoolJob, Timer, and AudioIODeviceCallback vtables, plus Windows WaitForSingleObject, CreateThread, SetEvent, EnterCriticalSection and LeaveCriticalSection. Specific files include pseudocode-0019.c (JUCE audio callback and thread pool references), pseudocode-0024.c (CRT beginthreadex wrapper) and pseudocode-0036.c (timer/wait references). This establishes that the app contains audio callbacks, scheduled work and synchronization primitives; it does not establish all original thread ownership or callback latency constraints.

4. Mixer and routing UI models. RTTI and pseudocode identify VirtualMixer vtables in pseudocode-0027.c / pseudocode-0031.c, RoutingTable in pseudocode-0030.c, and related RoutingConfig/FaderStrip/FaderMeter components. The exported string "Alter RoutingTable" supports an app-managed routing state model. Earlier installer/INF inspection independently demonstrated named playback/record endpoints. Do not infer that every routing-table UI update is real-time PCM processing.

5. Mic audio processing. TCLoudnessProc.dll was separately decompiled. The DLL exists, but exact compression or loudness algorithms have not been verified or rewritten. Use independent DSP design, tests and licensed libraries instead of attempting to port extracted algorithms.

6. UI. Earlier analysis included 76 PNGs and 172 SVG byte sequences. Use layout patterns, not vendor artwork or trademarks. The existing native Scarlett Studio SwiftUI view is an independent GoXLR-inspired layout with working faders and an explicitly incomplete multi-send feature indicator.

## What we can responsibly reconstruct into readable C++20

Build our own software components based on general interfaces, not a line-by-line translation:

- PlatformDeviceRegistry: native Core Audio/WASAPI/PipeWire device observation and capability inspection.
- HardwareControlWorker: optional typed vendor control commands, persistent connection state, serial worker, readback and reconnection backoff. No hardware updates from UI/render threads.
- GraphControlExecutor: serialized control commands from scenes, SwiftUI and Stream Deck; validates a requested send and writes a fixed-capacity command ring.
- MatrixEngine: input-to-output gain matrix, audio callback, independent buses, meters. Initial implementation is in Engine/MatrixEngine.hpp.
- OutputEndpointRegistry: ties independent output buses to physical hardware channels or optional OS capture devices.
- NetworkAudioTransport: RTP timestamps, optional encryption, bounded jitter buffers, clock recovery; never carry real-time audio in UI WebSocket control messages.
- EventBus: versioned immutable state projections for UI/API, queued outside real-time callback. Device changes are events, not constant USB reconnect attempts.

Do not blindly copy Windows synchronization calls into macOS: their C++/Swift implementations need explicit real-time thread guarantees. The command ring in the initial prototype is single-producer and single-consumer and must receive serialized commands from all UI/API sources.

## Confidence and gaps

- High: dynamic TUSBAUDIO_ USB API binding, JUCE types, named routing/mixer UI classes, presence of OS threading primitives, count/location of function exports.
- Medium: GoXLR has an event-oriented device configuration architecture; evidence supports it but full call graph relationships are not reconstructed.
- Low/not established: how many real-time worker threads it has, exact audio PCM processing path, buffer sizes and lock ordering, exact DSP algorithms, how macOS or Linux could reuse Windows drivers, precise end-to-end latency.

The actual clean-room Scarlett engine is testable and independent. The proprietary decompiled files remain only in the user's Downloads folder, not in GitHub.
