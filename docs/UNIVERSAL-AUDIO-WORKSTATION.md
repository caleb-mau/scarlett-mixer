# Universal Audio Workstation Architecture
Status: proposed system architecture with a small tested C++ multibus engine prototype. Not a shipping universal audio router yet.

## Product principles

1. Every attached standard USB, Thunderbolt, built-in, or network interface is a possible physical input/output device. Focusrite is the first vendor-specific hardware-control backend, not the only supported audio hardware.
2. The operating system owns physical audio data paths. Use Core Audio, WASAPI, PipeWire/ALSA, or device-supported APIs. Vendor USB protocol adapters provide only extra hardware configuration and native metering capabilities. Do not replace class-compliant USB drivers by default.
3. Game, Chat, Browser, System, Music, Mic, Sampler and custom sources are logical DSP channels. They do not individually require separate OS virtual audio devices.
4. Outputs are named destinations, not one mutually exclusive destination per source. Monitor is the physical device mix, Broadcast and Chat Mic are independent optional capture outputs, Recorder offers separate stems. The audio matrix is many-to-many.
5. Show real software faders and live meters prominently, with honest hardware status: software controls are labeled Software, unsupported hardware controls are disabled.
6. Prefer open-source, reproducible builds and clean-room interoperability. Do not vendor proprietary GoXLR programs, artwork, sample media, firmware or decompiled code.

## Modules and responsibilities

- Engine: original C++20 DSP graph. Each input has a stable logical ID, gain and mute. Each output bus has an independent gain, mute, and per-source send coefficient. A first isolated MatrixEngine prototype and unit test are under Engine/.
- Capture adapter: capture a physical mic/line input once; capture requested application audio once. On macOS use Core Audio process taps for application output and HAL AudioUnits for physical devices. On Windows use WASAPI process loopback capture where supported. On Linux prefer PipeWire nodes and link changes, with ALSA/JACK compatibility.
- Output adapter: render Monitor to the selected physical device pair, publish only explicitly enabled Broadcast/Chat Mic/Recording capture endpoints, or transmit to a remote node. Clock, sample format, rate conversion and error recovery belong here, not the UI.
- Device inventory: list physical interfaces and logical software buses in different groups. Store an opaque device ID, model, bus/channel layout, rates, available controls, state and last-seen time. Avoid duplicate device proliferation.
- Hardware controllers: generic standard audio backend first; optional Scarlett2, Focusrite FCP, and future vendor adapters expose only known validated controls. Device capabilities, not model-name branching in SwiftUI, determine what can be operated.
- UI/controller: SwiftUI on macOS, shared declarative state model; fixed major faders, expandable secondary inputs, original routing matrix, scenes, sampler, Mic FX and advanced device panel. Control commands go to a non-real-time command dispatcher; never directly to render callbacks.
- Persistence: store devices by stable ID, logical channel IDs, send matrix, scenes, disabled hardware options and per-endpoint preferences. Preserve user settings when hardware disconnects. Do not infer that a disconnected bus is active.
- Service API: localhost authenticated API (the existing Stream Deck endpoint is currently loopback-only) and an opt-in WebSocket event stream for versioned state patches. Require pairing/token authorization and TLS for access from other machines. WebSockets carry control messages, NOT time-critical PCM samples.
- Network peers: a peer node can own local hardware, advertise capabilities through mDNS, and run the same engine. One peer can coordinate the graph without requiring a mandatory cloud server. LAN audio should use timestamped RTP/UDP with jitter buffer, drift/clock correction and optional AES67 interoperability. WAN audio should use an encrypted real-time media transport (e.g. WebRTC), not raw WebSocket audio. Buffer underrun/disconnection policy must be explicit.
- Plugins: versioned adapter ABI with capability negotiation and crash isolation. No arbitrary third-party code should run inside the audio callback.

## Threads and lifetime

Main/UI thread: present app and apply state patches; never enumerate unrelated drivers synchronously or call blocking USB control operations.

Control executor: single serialized owner of mixer configuration, scenes, Stream Deck requests and the engine control queue. It validates gains and routing before publishing commands.

Audio callback: consumes fixed-capacity commands at block boundaries, mixes preallocated float32 buffers into separate buses, records peaks; no memory allocation, no mutex, no logging, no USB calls, no waiting on UI/network responses. Current prototype has hard clipping pending a validated limiter; clipping is not an acceptable finished DSP design.

USB control worker: keep one session per actual device when the protocol allows; subscribe to OS device add/remove notifications. Firmware-version-sensitive mapping, readback checks, timeouts and delayed reconnect. Unsupported controls do nothing rather than guessing packet values.

Network I/O worker: transmits/receives framed PCM/Opus, separate jitter buffer, network pacing and asynchronous control. Each remote sample clock is independent unless explicitly synchronized, so use measured drift and resampling. RTP/UDP network latency is not the DSP callback budget.

Storage worker: scene persistence, audio sample import/export and optional diagnostics. Mic audio never leaves the host without explicit routing and network permission.

## Hardware adapter API

Hardware/DeviceAdapter.hpp describes a versioned DeviceDescriptor and control interface with capabilities (capture/playback, hardware monitor, gain, phantom power, Air, physical routing, output pairs, meters, clock, hardware DSP). All adapters can report UNSUPPORTED or DISCONNECTED instead of triggering a vendor-specific operation.

First hardware matrix:
- Generic class-compliant: any device recognized by host OS, enumerate and use its OS-exposed inputs/outputs. Hardware extras unavailable unless backend exists.
- Scarlett 4th Gen Solo / 2i2 / 4i4: Scarlett2 Linux kernel reference. Only per-model/per-firmware validated controls are advertised.
- Scarlett 4th Gen 16i16 / 18i16 / 18i20: separate Focusrite Control Protocol (FCP) implementation; do not reuse Solo packet offsets.
- Older Scarlett / Clarett: model-specific tables. Hardware controls range from none to extensive.
- Network endpoints: represent as physical-or-remote capture/playback interfaces with independent clock constraints.

## Route matrix and minimum visible device count

Source channels: Mic, Game, Chat, Music, Browser, System, Samples, Line and user-defined custom channels.

Output buses: Monitor, Broadcast, Chat Mic, Recorder, optional hardware output pairs and remote peer outputs.

Every matrix cell is a send gain plus optional on/off; one source can feed multiple destinations. The UI must never expose false active routes. A chat application cannot be permitted to recapture its own Chat Mic return by default. Device roles and app capture boundaries must also be used to guard feedback, not just channel-name rules.

Recommended default macOS audio devices: the actual Scarlett interface, and optionally two named capture devices (Scarlett Broadcast, Scarlett Chat Mic) only when installed. There is no requirement for one HAL driver per internal logical fader. Implement one dynamic driver with virtual buses or a minimal stable set; retain migration from earlier alpha driver names. Driver change still requires macOS authorization.

## Audio and performance acceptance criteria

- 2-16+ input channels and arbitrary physical output pairs according to actual hardware capabilities, without silently changing sample rate.
- Monitor and Broadcast play genuinely different mixes by assigning different sends. Chat Mic excludes chat playback and never echoes a chat app.
- Physical microphone capture can be processed with adjustable gate, EQ, compressor and de-esser. DSP bypass must return unprocessed signal; no DSP is implemented yet in the current prototype.
- Stable playback over supported device rates, with explicit resampling or an honest unsupported warning. Different physical and network clocks cannot be assumed synchronized.
- Replug hardware and recover the session without UI freezes or generic system-default hijacking.
- Load tests with multiple process taps and two independent capture endpoints. Collect callback P50/P95/P99, xruns, ring overflow, peak/clip events, drift, and real listening verification.
- No more than necessary OS audio devices; no proprietary firmware code or unauthorized flashing.

## Implementation sequence

A. Complete and test the independent matrix/DSP engine; add capability discovery and a simulated hardware adapter.

B. Replace the old exclusive destination model with true multi-send state and route changes in the running audio callback. Integrate with Core Audio process taps and the physical Scarlett render path, preserving current devices and user settings.

C. Implement two optional OS capture buses and accurate low-latency metering; test with OBS and a live chat application.

D. Add validated mic DSP, scenes, pads, Stream Deck controls and an original GoXLR-inspired UI, with state consistency across all control surfaces.

E. Extend vendor hardware adapters and separate device-specific firmware-sensitive settings from host-independent DSP.

F. Add local peer discovery, opt-in authenticated control sockets, RTP audio, clock/drift handling and optional network interoperability. Windows and Linux parity follows real test coverage, not just successful compilation.

## Technical references

- https://developer.apple.com/documentation/CoreAudio/capturing-system-audio-with-core-audio-taps
- https://developer.apple.com/documentation/audiodriverkit
- https://learn.microsoft.com/en-us/windows/win32/coreaudio/loopback-recording
- https://docs.pipewire.org/page_module_rtp_sink.html
- https://docs.pipewire.org/page_module_rtp_source.html
- https://github.com/geoffreybennett/linux-fcp
- https://github.com/geoffreybennett/fcp-support

## Implementation update (December 1, 2026)

The new Electron main process now launches the standalone C++ NativeHost service over private stdio. macOS Core Audio, Windows WASAPI and Linux ALSA discovery modules are implemented and tested in CI. The native host also maintains the source-to-bus MatrixEngine state separately from the previous SwiftUI app. Its UI can show physical inputs/outputs and allow independent graph sends with an explicit not-rendering label.

An initial real-time PCM path is implemented through pinned MIT-0 miniaudio: a manually selected physical microphone input channel can be captured in float32, routed through the Mic source and Monitor bus, and played to a selected physical stereo output when a user explicitly starts software monitoring. This is disabled by default and is not yet live-listening tested. The function does not publish the Broadcast or Chat Mic buses and does not automatically control hardware monitoring or phantom power.

Never represent the presence of the prototype Monitor path as complete universal audio routing. The next engineering gates remain multi-source process capture, independent virtual capture sinks, clock drift handling, DSP, USB controls across more models, and network audio.
