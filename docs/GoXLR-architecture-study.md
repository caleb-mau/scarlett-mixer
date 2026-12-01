# GoXLR study: informing Scarlett Mixer, not copying GoXLR

This is a technical investigation of two user-provided GoXLR Windows installers:
- GoXLR App v1.6.4.014 (Inno Setup 6.3).
- TC-HELICON GoXLR USB Audio Driver v5.72.0 (self-extracting 7-Zip containing WiX-built x86, x64 and ARM64 MSIs).

**Scope:** static, offline inspection of supplied files. No proprietary Windows installer or driver was executed. Do not ship extracted TC-Helicon artwork, source binaries, branded icons, firmware, or DLLs as part of Scarlett Mixer.

## Extracted architecture facts

The x64 MSI contains `goxlr_audio.inf` and `goxlr_audioks.inf`, describing the GoXLR USB audio and Windows Kernel Streaming drivers. USB identities are VID 1220, PID 8FE0 (GoXLR), PID 8FE4 (GoXLR Mini). The 2024 driver configuration names five **playback** endpoints: System, Game, Chat, Music, Sample. The full-size GoXLR **recording** names are Stream Mix 1, Chat Mic, Sample and Stream Mix 2; Mini omits the Sample recording endpoint.

The Inno LZMA1 payload was decompressed and its native GoXLR App executable recovered. Its static strings include many-to-many routing keys such as `gameToHP`, `gameToStream`, `gameToChat`, `micToLineOut`, and similarly named pairs for system, music, sample, console and line input. Its compiled UI includes dark panels, fader graphics, tabs, profile and channel art. A separate x86 `TCLoudnessProc.dll` exports `CreateTCLoudnessProc` and `DestroyTCLoudnessProc`. The app references JUCE and Thesycon APIs, and the text symbols identify microphone EQ, gate, compressor, de-esser, sampler and voice-chat compressor controls. This proves named parameters and interfaces, **not** the original algorithms.

No standalone valid RIFF/WAVE audio clip was recovered from the decompressed application by file-signature scanning. The app references WAV/MP3/OGG user sample import and GoXLR profiles. Do not claim an included sound library exists without additional evidence.

## Target model for Scarlett Mixer

**One physical device, software-defined console.**

- The Scarlett is the real macOS Core Audio input/output interface and the source of physical input samples. Scarlett USB control continues to work independently of any GoXLR software.
- Software **logical** channels such as Game, Chat, Browser, Music and System need not all become selectable macOS audio drivers. Capture/process audio using Core Audio process taps when applicable.
- Implement a central real-time mixer graph with independent sends from every source to several output **buses** (Monitor, Broadcast, Chat Mic and optional per-source recording stems). Never use a UI-only checkbox to imply a nonexistent send.
- Mix the Monitor output to Scarlett's physical output 1-2. Publish the Broadcast and Chat Mic buses as **optional** software capture endpoints for OBS and chat apps. The hardware Scarlett must stay present in Core Audio.
- Add microphone software DSP (gate, EQ, compressor and de-esser), sampler playback, meters, faders, scenes and mute logic as engine modules. Only physical Scarlett features actually supported by its USB protocol belong in the hardware controller.
- Prevent chat feedback by default: never route captured chat application audio back into its own chat microphone input.
- The GoXLR-inspired UI can show 4 prominent assigned faders and additional hidden/secondary mixes, a many-to-many routing matrix, profiles, and dedicated microphone/sampler pages. Use original Scarlett design assets, not proprietary GoXLR artwork.

## Important implementation caveat

The existing Scarlett Mixer v0.3.3 engine's per-app output routing accepts one destination for each group, and the audio bridge combines installed named buses into physical stereo playback. It is **not** a full multi-send matrix. It does not currently generate independently mixed Broadcast and Chat Mic buses. Keep unsupported routes disabled or label them clearly in the UI until the graph is implemented and measured. Do not change the default audio driver inventory to two buses until the replacement output bus path has passed tests.

## Phased engineering and acceptance gates

1. Design: typed audio sources, output buses and sends; an original native UI showing actual working route state and disabled future sends; stream/monitor/chat channel layout.
2. DSP engine: real-time render callback, independent send gains, sidechain-free core gate/EQ/compressor, callback-safe state snapshots, latency and sample rate management. Do not allocate memory or hold locks in callback.
3. Capture endpoints: optional Broadcast and Chat Mic, no duplicate names, safe migration from old alpha drivers, recover automatically after USB reconnect.
4. Live validation on Scarlett Solo 4th Gen, OBS and a chat app: stable monitoring and stream capture, zero feedback, separate adjustable mix levels, microphone processing, observed callback timing/underruns.

### External reference

GoXLR-on-Linux reverse engineered hardware protocol: https://github.com/GoXLR-on-Linux/goxlr-utility

This research is for interoperability and independent design. Scarlett Mixer remains an unofficial application not affiliated with GoXLR or Focusrite.

## Follow-up: the deeper GoXLR executable study in macOS Downloads

Located at `/Users/caleb/Downloads/goxlr-main-analysis/` and preserved separately as `GoXLR-main-exe-reverse-engineering.zip`. Inspected its own `README.md`, `reconstructed.cpp`, `rtti-classes.csv`, `usb-api-function-slots.csv`, and its `embedded-svg/` directory.

This corpus is more detailed than the earlier extracted installer artwork. It includes:
- **172** unique embedded SVG byte sequences (some may be incomplete or malformed); useful as *layout and control interaction references*, not assets to copy into our app.
- Approximately **1,300** C++ RTTI name occurrences, identifying `VirtualMixer`, `VirtualFaderMix`, `ChannelMixer`, `RoutingConfig`, `RoutingTable`, `FaderStrip`, `FaderMeter`, and `FaderStripMini`.
- **63** observed dynamically resolved USB API slots, including `TUSBAUDIO_RegisterPnpNotification`, `TUSBAUDIO_RegisterDeviceNotification`, `TUSBAUDIO_ReadDeviceNotification`, device enumeration, open/close, sample rate, volume/mute and DSP property access.
- A bounded reconstruction of USB DLL loading and **two event-handler** methods. In the `RoutingTable_on_event` pseudocode, the handler reacts to an object identity and asks another function to refresh routing state. This is evidence of an event-oriented application update mechanism, **not** proof of an audio-processing thread implementation.

**Do not call this a complete source decompilation.** Its `reconstructed.cpp` has only 62 lines and is explicitly *not compilable*, with unknown fields marked; the `disassembly.asm.gz` is a linear disassembly and could include data decoded as instructions. The evidence does not reveal the full proprietary routing graph, processing algorithm, or runtime thread model.

Engineering implication: Use event-driven/macOS Core Audio device-change notifications for the USB connection and audio source graph. Avoid needless USB interface reopen/poll cycles; keep the hardware-control session persistent. Keep real-time mixer processing separate from SwiftUI view refreshes. Present a large on-screen software mixer with original fader/meters, a true routing matrix once multi-send outputs exist, and one visible physical Scarlett interface.
