# MixSpan TypeScript Studio and C++ native service

The Electron main process and sandboxed preload now compile from strict TypeScript. A separate C++20 native host owns the routing graph, OS audio device enumeration and the experimental physical monitor audio callback. There is no JavaScript code in the real-time PCM callback.

## Source layout

- apps/desktop/ts/contracts/audio.ts: typed sources, buses, graph and device models.
- apps/desktop/ts/main/index.ts: Electron lifecycle and native service startup.
- apps/desktop/ts/main/ipc.ts: authorized renderer IPC, native commands and persistence.
- apps/desktop/ts/main/audio/commands.ts: untrusted IPC input to allowlisted native verbs.
- apps/desktop/ts/main/audio/native-host.ts: child process supervision, bounded replies, timeouts, device caching.
- apps/desktop/ts/main/state/graph-store.ts: validated software graph save/restore, without mic autostart.
- apps/desktop/ts/main/platform/window.ts: secure local BrowserWindow configuration.
- apps/desktop/ts/preload/index.ts: narrow sandbox-compatible renderer API.
- apps/desktop/dist: generated build output, excluded from Git.
- apps/desktop/main.cjs, native-host.cjs and graph-store.cjs: small compatibility loaders, not new implementation monoliths.
- NativeHost/main.cpp: small command-line/process entrypoint.
- NativeHost/ControlService.hpp and ControlService.cpp: authoritative graph commands and state.
- NativeHost/RealtimeMonitor: real-time C++ physical input/output processing, opt-in only.
- NativeHost/DevicesMac, DevicesWindows, DevicesLinux: platform audio discovery.
- NativeHost/Integrations/Shure/UlxdProtocol.hpp: read-only bounded ULX-D report parsing (parser-only).

## Boundary

Renderer -> sandboxed TypeScript preload -> allowlisted TypeScript main IPC -> validated private stdio JSON-lines -> C++ service -> MatrixEngine and native platform drivers.

- Native AudioHost owns real PCM processing; Electron only sends parameters.
- Network hardware adapters and health checks must run outside any audio callback, with immutable observed state.
- Future independent MixSpan Service can be detached from Electron without changing the renderer's shared contracts.
- The old Scarlett compatibility bridge remains separately available but is not part of the new native engine.
- Device discovery and logical graph sends are **not** evidence that captured PCM is actually flowing.
- Application capture, virtual Broadcast and Chat Mic endpoints, vendor SDK access and network media remain unimplemented.

## Security and failure handling

Only the single authorized BrowserWindow may invoke IPC handlers. The renderer has contextIsolation and sandbox enabled, with nodeIntegration disabled. External web loads are blocked; docs use a fixed allowlisted URL. Native command input is validated by TypeScript and C++. Requests use a bounded pending-response queue; a timeout resets the service to avoid mismatching replies. No implicit shell execution or arbitrary network/USB control commands are exposed.

Graph persistence uses atomic file writes and replays only software send/gain/mute commands. It never automatically starts microphone monitoring, flips phantom power, flashes firmware, or changes OS audio defaults.

## Build and test

From apps/desktop:

    npm ci
    npm run build:ts
    npm run check
    npm run build:native
    npm run pack:mac

The Electron bundle includes compiled dist code, native-host staging binary, brand assets and the original HTML renderer. The UI itself was not modified in this service refactor. Check exact feature support in docs/PLATFORM-BLUEPRINT.md.

## Official design source

Framer project: Mixspan | Product Design, Brand identity and Logo exports. The SVGs and design tokens copied in apps/desktop/assets/brand are from the actual current Framer project, not guessed mockups. No font binaries are redistributed. A downloaded brand kit ZIP was not located on the Mac; do not substitute a fabricated file for that source.

## System health and production preflight contract

The production system inventory foundation is implemented in apps/desktop/ts/contracts/system.ts and apps/desktop/ts/main/system/inventory.ts.

The read-only Electron channel named mixspan:system-state wraps actual native OS audio endpoint observations. It returns separate fields for detection evidence, control availability, health and clock status, with a timestamp. OS discovery sets evidence=detected and health/clock=unknown. Nothing is labeled RF-ready, Dante-synced or audio-verified simply because a device name was found.

An internal expected-topology model can distinguish required devices that are missing, stale, or lacking a capability. The expected topology is not yet persisted or editable by end users. Vetted future console/RF/Dante adapters will feed trusted observations into this model, not arbitrary community JSON.

The existing Studio frontend is unchanged. Its design agent can consume the typed systemState preload API when the production overview is connected to real data.
