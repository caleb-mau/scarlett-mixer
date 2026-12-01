# MixSpan: Product and Platform Blueprint

**Status:** Proposed architecture, not a feature-support claim.
**Working name:** MixSpan. **Tagline:** Sound Without Boundaries.
**Product:** Open-source, local-first universal audio workstation and future hardware/control ecosystem.
**Naming:** "Mixpanel" is an existing analytics software brand. Do not automatically rename the repo, binaries, logos or website to Mixpanel without proper clearance.

## 1. Product thesis

One real-time audio platform to discover compatible sources, capture audio, process through a common DSP graph, mix into distinct buses, route to compatible destinations, and let computers, phones and physical surfaces control the same graph. A discovered endpoint is not automatically routable or controllable.

    Physical input ─────┐
    App audio taps ─────┤
    Virtual devices ────┼──> Input adapters / clock handling
    Network streams ────┤                   │
    Media / soundboard ─┘                   ▼
                             MixSpan native DSP graph
                                         │
                 ┌───────────────────────┼──────────────────────┐
                 ▼                       ▼                      ▼
           Monitor bus             Broadcast/Chat           Network bus
                 │                  Mic virtual I/O               │
        Interface / speakers      OBS / conferencing          Remote peer

The signal/audio data plane is NOT the UI control plane. One DSP engine serves every UI mode and future first-party hardware family.

## 2. Four progressive workstation experiences

| Mode | Main user | Primary interface |
|---|---|---|
| Desktop | Everyday Scarlett/interface user | Device inspector, simple levels, microphone, outputs, safe monitoring |
| Creator | Streamer, gamer, podcaster | Mic, Game, Music, Browser, System, Chat, Sampler; independent Monitor, Broadcast and Chat Mic buses |
| Production | Broadcast, recording, church/FOH | Multichannel strips, AUX sends, subgroups, talkback, scenes, complex routing and snapshots |
| Engineering | System designer and audio engineer | Patchbay, editable node graph, DSP chains, clock domains, buffers, plugin paths and performance diagnostics |

These are **modes of one project format and one audio service**. They should expose more detail progressively rather than installing four competing audio engines.

## 3. Software component boundaries

| Component | Responsibility | Engineering boundary |
|---|---|---|
| MixSpan Engine | Core low-latency audio, DSP graph, buses, effects, meters and scheduling | Original C++20 real-time library, no JavaScript callback |
| MixSpan Devices | Physical device enumeration, hardware drivers, capabilities, optional vendor controls | OS adapters and vetted hardware-specific modules |
| MixSpan Virtual | Process-level capture and minimal OS-visible virtual audio endpoints | Per-OS permissions, loopback, optional driver or extension |
| MixSpan Network | Peers, secure discovery, session control, real RTP audio, clock/jitter | Separate media worker and authenticated network control |
| MixSpan Studio | Primary desktop workstation in four modes | Electron/TypeScript UI with OS-specific native bridges |
| MixSpan Service | Durable background engine, sessions and routing persistence | Native process surviving Studio close |
| MixSpan SDK | Versioned graph and device extension contracts | Stable C ABI and typed TypeScript clients, optional bindings |
| MixSpan Plugins | User effects, vendor controllers, surface extensions | Permissioned plugin host with real-time safety policy |
| MixSpan Remote | Phone/tablet/web control surface | Authenticated client, not an independent audio engine |
| MixSpan Firmware | Future first-party Pad, Deck, Interface, Rack and Console firmware | Versioned embedded targets, signed updates, explicit consent |
| MixSpan Research | Hardware and protocol compatibility R&D | Public research and separate private validation lab |

MixSpan Research and Firmware are future development domains, not processes required for the desktop app to boot.

## 4. Audio data path and control path

### Data path: native

- Host audio backends: Core Audio/process taps on macOS, WASAPI/authorized ASIO on Windows, PipeWire/JACK/ALSA on Linux.
- Each endpoint describes direction, channels, format/sample rates, clock domain, device transport, capability evidence and actual connected state.
- Capture adapters convert PCM into a common stream format. Different device clocks need drift correction, resampling and latency compensation.
- Real-time C++ engine executes per-channel EQ, gate, compressor, limiter, gain/pan, arbitrary sends, subgroups, AUX and destination bus processing.
- Every output bus independently serves its chosen endpoint (physical outputs, OS virtual capture devices, local recording, network transport).
- Audio callback must not allocate, take blocking locks, access files, await network traffic or call TypeScript/Electron.
- Build graph modifications on the control thread and atomically swap validated graph snapshots at audio block boundaries.
- Limit feedback loops with actual source/destination topology, not just UI name strings. Capture privacy, clipping and monitoring remain explicit concerns.

### Control path: native service

- One authoritative service owns graph state, session, devices, clock status and capabilities.
- Clients (Studio, SDK, Remote, Pad, Deck) send versioned typed commands, receive acknowledgements, snapshots and event subscriptions.
- Local IPC: Unix domain socket on macOS/Linux or Windows named pipe with OS user ACLs. Network control needs pairing, access control and encrypted transport.
- Account optional for cloud scenes, teams, external remote access and hardware ownership. Local audio works fully without logging in.
- Event-driven hotplug/app monitoring where supported; avoid rescanning all devices on every UI frame.
- Renderer must not claim "signal flowing" if a logical route exists but its actual PCM backend is not active.

### Proposed C++ interfaces (not yet present as shown)

    struct EndpointInfo {
      EndpointId id;
      Transport transport;
      Direction direction;
      ChannelLayout channels;
      ClockDomainId clock;
      CapabilitySet capabilities;
      ConnectionState state;
    };

    class AudioBackend {
    public:
      virtual ~AudioBackend() = default;
      virtual std::vector<EndpointInfo> discover() = 0;
      virtual OpenResult open(const StreamRequest&) = 0;
      virtual void subscribe(DeviceEventCallback) = 0;
    };

    class DspNode {
    public:
      virtual ~DspNode() = default;
      virtual void process(AudioBlock&, const ProcessContext&) noexcept = 0;
    };

Actual repository baseline: Engine/MatrixEngine.hpp provides a fixed-source/four-bus graph and control queue, not this dynamic interface. Hardware/DeviceAdapter.hpp has a capability-driven control contract; NativeHost includes device discovery and an experimental opt-in physical mic-to-Monitor path.

### Proposed TypeScript SDK/control contracts (not shipped)

    type Endpoint = {
      id: string;
      name: string;
      kind: "physical" | "application" | "virtual" | "network";
      direction: "input" | "output" | "bidirectional";
      channels: number;
      clockDomain?: string;
      status: "detected" | "ready" | "requires-permission" |
              "requires-adapter" | "unsupported" | "disconnected";
      capabilities: string[];
    };

    type Send = {
      sourceId: string;
      busId: string;
      levelDb: number;
      muted: boolean;
    };

    interface MixSpanClient {
      snapshot(): Promise<GraphSnapshot>;
      subscribe(callback: (event: EngineEvent) => void): Unsubscribe;
      apply(commands: ControlCommand[], expectedRevision: number): Promise<Revision>;
      discover(): Promise<Endpoint[]>;
    }

Do not feed arbitrary untrusted JSON device manifests into native executable plugin loading. The SDK needs versioned capabilities, explicit permission boundaries and backwards compatibility.

## 5. What "any source, any destination" can actually mean

Compatibility is a tested capability, not a universal promise. Publish four statuses: **Detected**, **Audio I/O working**, **Hardware control verified**, **Network audio verified**.

| Interface/transport | Intended role | Limitation |
|---|---|---|
| USB-A/C Audio Class, Thunderbolt, PCIe | Generic OS-recognized interface and optional vendor controls | Connector type does not guarantee all audio or hardware functions |
| Bluetooth | OS input/output and approved remote surface | Duplex codec, unpredictable latency and clock drift may make it unsuitable for live mixing |
| HDMI/DisplayPort | OS-exposed playback/capture endpoints | Capture requires real capture hardware |
| XLR/TRS/ADAT/S/PDIF/AES3 | Audio through actual interface, stagebox or console | Analog wiring itself does not expose software discovery |
| MIDI, MIDI 2.0, USB HID | Surface, knob, pad, fader and scene-control protocols | These are not PCM audio transports |
| Virtual/loopback/process taps | Minimal app capture, Broadcast and Chat Mic outputs | OS capture permission, driver/extension requirements and channel clocks vary |
| Ethernet RTP and eventual AES67 | Secure peer media and standards interoperability | Requires full SDP/PTP/jitter/clocking and physical tests; codec alone is not AES67 |
| Wi-Fi/Internet | Remote control, eventually encrypted media | Packet loss and latency are real constraints |
| Dante | Vendor-licensed integration or compatible hardware bridge | Audinate SDK/licensing is required for genuine Dante media |
| Allen & Heath dSNAKE/DX/gigaACE | Supported console, stagebox and legitimate bridge integration | Proprietary layer-2 audio, not generic IP network streams |

Official engineering references:
- Apple Core Audio process taps: https://developer.apple.com/documentation/CoreAudio/capturing-system-audio-with-core-audio-taps
- Dante developer integration: https://www.getdante.com/products/network-management/dante-sdk-connect-edition/
- Allen & Heath proprietary Ethernet audio: https://support.allen-heath.com/hc/en-gb/articles/37287399691409-gigaACE-DX-SLink-a-case-for-proprietary-Audio-over-Ethernet-protocols

## 6. Onboarding and UX

1. Landing page explains the platform, shows honest support status and links to source and downloads.
2. Download without creating an account. Account is OPTIONAL for remote sync/teams.
3. First-run permissions wizard: app audio capture, microphone, optional virtual endpoints, device discovery. Explain each permission and uninstall.
4. Devices page shows actually discovered endpoints with separate real PCM and vendor-control capability badges.
5. User picks Desktop, Creator, Production or Engineering mode. Same engine and settings persist.
6. User routes supported source to monitor/output, chooses safe default gain and confirms live monitoring.
7. When more devices appear, event-driven discovery updates routes and status; unsupported devices show what integration is required.
8. Remote/physical surfaces can connect to the same service; no second engine needed.

## 7. First-party hardware roadmap

| Family | Position | Core implementation concerns |
|---|---|---|
| MixSpan Pad | Scene/mute/sample/talkback/macro grid | HID/MIDI control, programmable actions, optional LED feedback |
| MixSpan Deck | Faders, encoders, meters and dedicated buttons | Surface protocol, state subscriptions and network/USB connection |
| MixSpan Interface | Audio converter, preamps, physical monitor routing | ADC/DAC, analog design, clocking, drivers, fail-safe direct monitoring |
| MixSpan Rack | High-channel-count DSP and network I/O | Thermal, power, redundancy, embedded service, stable standalone processing |
| MixSpan Console | Full professional mixing workstation | Independent embedded DSP, physical redundancy, snapshot recovery and certifications |

**Build Pad/Deck first** because they reuse the Studio/Service/SDK without immediately requiring production-grade ADC/DAC hardware design. Interface, Rack and Console demand significantly greater hardware, firmware, safety, certification and manufacturing investment. A shared graph and scene contract is more important than literally running the same desktop binary on every embedded controller.

## 8. Brand and website design system

- Brand symbol: bold boxy double-M mark, consistent stroke and corner geometry.
- Colors: primarily black/white, graphite panel, signal paper, muted line/dividers, rare purposeful status color.
- Design density: a substantial signal-flow diagram, compact precise product controls, real channel strips/matrix cells, no excessive empty hero/cards.
- Homepage headline: **Sound Without Boundaries.**
- Navigation: Overview, Studio, Engine, Devices, Hardware, Developers, Download, Documentation.
- Site sections: product promise; supported endpoints; signal-flow architecture; four workstation modes; open-source code; proposed hardware families; transparent integration support; download and documentation.
- Shared UI primitives: EndpointCard, DeviceStatus, ChannelStrip, BusStrip, Meter, PatchCell, RouteMatrix, GraphNode, ClockBadge, SceneList, CapabilityInspector, ErrorEvent and LatencyGraph.
- Label features **Available**, **Experimental**, **Planned**, or **Requires licensed integration**, not one misleading "Supports all devices" claim.
- Do not build the website with fabricated demo meters and false live-data badges.

The site and Studio UI can use native Framer/Figma layers for design exploration, but the desktop application's production source should have reusable UI components and typed contracts. Keep layout implementation separate from DSP.

## 9. Phased execution with release gates

### M0: Current baseline, not a complete product

- Implemented: public GitHub app and Electron alpha; MatrixEngine state and persistence; OS audio endpoint discovery; initial hardware SDK; synthetic RTP codec and SPSC tests.
- Experimental: physical mic input -> selected hardware Monitor output using miniaudio, disabled by default. Full listening/latency/feedback validation unfinished.
- Missing: working per-application capture, independently selectable Broadcast/Chat Mic virtual PCM endpoints, true always-running background service, dynamic production graph, real network sockets and standard AES67/Dante interoperability.

### M1: Native reliability and real streams

Build a true background MixSpan Service, event-driven device registry and real physical PCM capture/playback with reconnect and accurate metering. Measure callback P95/P99, underruns, clocks and end-to-end latency on supported platforms/devices.

### M2: Creator end-to-end

Implement platform-specific per-app audio capture, real Broadcast and Chat Mic virtual output devices (without creating a virtual OS device per logical fader), scenes, DSP safety limiter and application grouping. Verify OBS/Discord can use independent mixes and no chat feedback is introduced.

### M3: Production and Engineering

Dynamic graph, subgroups, AUX/talkback, native plugin chains, snapshot/preset exchange, advanced patchbay and clock/performance inspector. MixSpan must keep playing even if Studio closes.

### M4: Network interoperability

Real authenticated discovery and UDP RTP/RTCP sender/receiver, jitter control, packet pacing, drift correction and WAN security. Add AES67 profiles only after interoperability testing and Dante through an authorized licensing/SDK/gateway path. dSNAKE needs a compatible hardware/vendor path.

### M5: Hardware and developer ecosystem

Stable SDK/plugin ABI, safe remote control and manufactured Pad/Deck prototypes. Develop Interface/Rack/Console only after full hardware and embedded reliability gates, not on brand mockups alone.

## 10. Nonnegotiables

1. Local-first, offline-capable open-source desktop software, no required account.
2. Real-time DSP stays out of TypeScript, Electron renderer, blocking I/O and network event loops.
3. Device capability evidence and firmware revision checks precede every vendor-specific control action.
4. Microphone capture, phantom power, device resets and firmware flashing require explicit authorized steps.
5. Source code licenses remain accurate. GPL-derived BlackHole driver files cannot silently become MIT, and vendor-licensed Dante code must meet its license.
6. First-party hardware should retain safe operation if network, UI, or account becomes unavailable.
7. Protocol discovery, routability, PCM operation and control support are represented separately.
8. Keep one public monorepo for the application, service, Engine, Virtual, Network, SDK, Plugins, Remote contracts, safe firmware examples and tests; keep separate private lab for actual QA.
9. Product website agents must not claim a feature has shipped until it passes an end-to-end signal path test.
10. Every implementation milestone needs a scope, failure modes and measurable acceptance test before engineering begins.
