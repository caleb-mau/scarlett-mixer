# MixSpan

**One workspace for everything audio.**

MixSpan is an open-source project to build a universal software audio workstation for creators, gamers, worship teams, broadcasters, podcasters, live production and everyday computer audio.

Use the audio hardware you already own. Treat USB interfaces, local applications, network audio sources and virtual buses as endpoints in the same software routing and mixing environment.

> **Status: early development.** The new Electron interface is running, but native cross-platform capture, true multibus output endpoints, DSP and network audio are not finished. Do not deploy MixSpan for critical live production yet.

## Current working pieces

- **Electron 45 desktop app** under apps/desktop, with native macOS launch and packaging tested. It displays real OS audio endpoints from the new native host and routes the compatibility mixer when available.
- **Legacy Scarlett compatibility backend** under Sources, Bridge and USBControl. It currently exposes a local HTTP control API and basic USB controls for a tested Scarlett Solo 4th Gen on macOS.
- **C++20 NativeHost service** that Electron launches automatically. The host enumerates audio endpoints via Core Audio, WASAPI or Linux ALSA identities, manages the multibus graph, and contains an opt-in miniaudio microphone-to-hardware Monitor path. That real-time monitor code is compiled and offline-tested but has not passed a live listening/latency test. Other PCM routes and independent virtual capture outputs remain incomplete.
- **Public device registry** under adapters with a reviewable JSON capability schema and tested/experimental/planned status distinctions.
- **Open hardware protocol research** and actual physical Scarlett USB App_Upgrade readback tools, with proprietary firmware retained only on the user's local machine.

## Run MixSpan Desktop

On macOS, Windows or Linux with a supported Node.js and desktop environment:

    cd apps/desktop
    npm ci
    npm run check
    npm start

This starts the real Electron UI. To control live faders, start the existing native Scarlett Mixer service separately on macOS. Without it, MixSpan correctly shows the backend as offline. This transitional dependency is being replaced with a standalone native audio service, not kept as the final architecture.

### Native engine and registry tests

    bash Engine/test.sh
    python3 scripts/check_registry.py

The legacy SwiftUI application and installers remain available during migration. MixSpan Electron discovers native audio endpoints without SwiftUI, and has an explicit native mic monitor start/stop path; real hardware monitoring still needs live validation before use in production.

**Product/platform planning:** [MixSpan Platform Blueprint](docs/PLATFORM-BLUEPRINT.md) describes the product families, Studio modes, C++/TypeScript interfaces, compatible transport tiers, brand/website direction, and test-gated roadmap. Features marked as plans in that document are not shipped.

**Engineering references:** [TypeScript/C++ native service boundary](docs/architecture/ELECTRON-NATIVE-BOUNDARY.md) and [device developer access/testing paths](docs/integrations/DEVELOPER-ACCESS.md).

## Architecture

- **Electron control plane:** cross-platform UI, authenticated IPC, scenes, user-facing routing matrix, device registry and controller configuration.
- **Native real-time engine:** C++/Rust DSP graph, channel mixing, effects, routing and sample-time metering. Never process audio callbacks in Electron's renderer or Node event loop.
- **OS audio backends:** macOS Core Audio, Windows WASAPI and optional ASIO, Linux PipeWire/ALSA/JACK.
- **Vendor adapters:** generic OS audio first; optional Scarlett2, Focusrite FCP and future capability-driven hardware controls.
- **Network:** opt-in authenticated management via control messages; media over timestamped audio transport with clock/jitter correction. Planned RTP/AES67 interoperability, without falsely claiming Dante certification.
- **Optional virtual output devices:** independent Broadcast and Chat Mic capture feeds when needed, instead of a new OS driver for every logical slider.

See docs/UNIVERSAL-AUDIO-WORKSTATION.md and docs/DEVICE-REGISTRY.md.

## Community

MixSpan welcomes device support submissions and cross-platform backend contributions. See CONTRIBUTING.md, adapters/README.md and the Device Support GitHub issue template. We welcome feedback from artists, venues, churches, engineers, driver developers, and hardware manufacturers.

## Licensing

Original MixSpan application and tools are covered by LICENSE (MIT), except where a file or bundled component specifies its own license. The legacy virtual-device driver derives from GPL-3.0 BlackHole code, shipped with its source and license. Do not redistribute third-party proprietary firmware or compiled applications as MixSpan artifacts.

MixSpan is an independent project, not affiliated with Focusrite, TC-Helicon, Elgato or Audinate.
