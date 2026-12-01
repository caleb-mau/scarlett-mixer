# MixSpan: third-party device integration and developer access

Research date: November 30, 2026. This document distinguishes documented read-only control APIs, real audio interoperability, licensing and physical hardware validation. Discovery does not prove that audio or hardware controls work.

## Allen & Heath

Public integration path: Allen & Heath publishes MIDI/TCP-IP external control specifications. A&H's IT guide lists TCP port 51325 (unencrypted) and TLS/TCP 51327 (where supported/configured). Separate documents exist for dLive, Avantis, SQ, Qu and AHM; protocols and supported revisions differ. The A&H discovery mechanism uses local UDP announcements; it is not equivalent to transferring dSNAKE/DX/gigaACE audio over an IP socket.

- External control: https://support.allen-heath.com/hc/en-gb/articles/37282561723537-External-Control-integrating-A-H-systems-in-TCP-IP-environments
- Networking, UDP discovery, ports, Layer 2 stageboxes: https://support.allen-heath.com/hc/en-gb/articles/37287399691409-Allen-Heath-for-IT-managers
- SQ MIDI versioned reference: https://support.allen-heath.com/hc/en-gb/articles/47793519540497-SQ-MIDI-Protocol-Firmware-V1-6
- Bitfocus example: https://github.com/bitfocus/companion-module-allenheath-sq

Immediate work: choose one supported product family, implement typed read-only TCP/MIDI responses with synthetic fixtures, and eventually test with authorized physical hardware. Vendor offline editor or Director software may help study workflow, but its behavior is not proof that a real console supports a given network exchange. Never enable console writes by device discovery alone.

## Shure

Public integration path: Shure publishes command strings for many receiver models, including ULX-D and SLX-D. ULX-D exposes TCP control on port 2202. GET and REP messages expose receiver identity and documented status; receiver configurations may restrict third-party access.

- Shure documentation catalogue: https://www.shure.com/en-US/docs/commandstrings
- ULX-D documented command strings: https://www.shure.com/en-US/docs/commandstrings/ULXD
- Connection troubleshooting: https://service.shure.com/Service/articles/en_US/Knowledge/crestron-amx-connection-problems-to-shure-products
- Open-source Companion module: https://github.com/bitfocus/companion-module-shure-wireless

Built in this branch: an original bounded C++ ULX-D REP frame parser and synthetic tests. It currently **does not open a socket, query a receiver, receive real RF measurements, modify frequencies, or pair transmitters**. Next step is a manually authorized, read-only TCP client beginning with documented GET MODEL identity. A real receiver and authorized LAN are needed before calling support verified.

## Audinate Dante

Separate *management* from actual Dante PCM network audio. The Dante Managed API is GraphQL, available with appropriate Dante Domain Manager or Dante Director deployment and administrator-authorized API access. The API can query and control supported managed subscriptions. It does not create an unlicensed raw Dante media endpoint in MixSpan.

- Official Managed API description and access: https://www.getdante.com/products/network-management/dante-managed-api/
- Official API Postman collection: https://www.postman.com/audinate/dante-managed-api/overview
- API key guidance: https://support.getdante.com/hc/en-gb/articles/5508261931807-Can-I-use-API-Keys-to-access-data-through-the-Dante-Managed-API
- Media SDK Connect Edition (described as cloud/Linux-focused): https://www.getdante.com/products/network-management/dante-sdk-connect-edition/
- Community management integration: https://github.com/bitfocus/companion-module-audinate-dante-ddm

Immediate work: define typed GraphQL inventory/health models against a local mock server. End-to-end testing requires a legitimate DDM/Director account and API key. Ask Audinate separately about any macOS/Windows desktop media SDK, terms for proprietary dependencies in an open-source product, licensing cost, redistribution and testing. Never embed Dante management credentials in a public repository or log.

## Bitfocus Companion

Companion modules are useful protocol references and examples of discovery, connection lifecycle, feedback and actions. The project has a public TypeScript module authoring guide: https://companion.free/for-developers/module-development/home/

Check the license of each specific module before reusing any code. A module supporting a console is not proof that MixSpan has its driver, DSP or Dante audio transport. Prefer original adapters implementing published manufacturer specifications.

## Hardware-free environments

1. Synthetic TCP and MIDI responders with valid and malformed frames, delayed replies, disconnect and reconnect.
2. Version-scoped adapter manifests and test fixtures for exact models/firmware, not blanket manufacturer-wide claims.
3. Vendor offline editor applications for UI and workflow research, explicitly not hardware conformance evidence.
4. Community-owned hardware, with volunteers running opt-in sanitized read-only tests and reporting OS/model/firmware. No personal audio, passwords, serial numbers or secret network configuration in uploaded fixtures.
5. Physical device and real network tests before status changes from experimental to verified.

## Build and acceptance order

Start with Shure ULX-D read-only identity/status, then one Allen & Heath console family, then an authorized Dante Managed API read-only inventory. Add state-change subscriptions and expected-device alerts only after hardware validation. Separate privileged writes from status monitoring and never allow a contributed JSON manifest to load arbitrary machine code.

Licensing and real media transport are independent release gates. This document is research, not a guarantee of vendor partnership or approved certification.


## Actual third-party module source audit (November 30, 2026)

I cloned three public Bitfocus Companion integrations locally under ignored
build/research/companion/ and inspected their manifests, dependency lists,
entrypoints and licenses. This is an **investigation**, not third-party source
being imported into MixSpan or a claim that our adapters now work.

| Module | Reviewed revision | License | Useful implementation observations |
| --- | --- | --- | --- |
| bitfocus/companion-module-shure-wireless | 5bb6c57 | MIT (Joseph Adams copyright) | JavaScript module with explicit device setup, internal API, status variables, feedback and action groups; includes icons and a local protocol layer |
| bitfocus/companion-module-allenheath-sq | 45ec612 | MIT | TypeScript module organized by MIDI channel/transport and fader mapping, configuration, callbacks, event emitter, with existing tests |
| bitfocus/companion-module-audinate-dante-ddm | ab4f6cc | MIT | TypeScript GraphQL/Apollo client and generated GraphQL types; it depends on an actual authorized Dante Domain Manager API endpoint rather than implementing Dante PCM |

The module repos are:
- https://github.com/bitfocus/companion-module-shure-wireless
- https://github.com/bitfocus/companion-module-allenheath-sq
- https://github.com/bitfocus/companion-module-audinate-dante-ddm

The important reusable **patterns** are separate connection lifecycle, status
subscriptions, user-action handling, and bounded typed device-specific
variables. MixSpan should implement its own adapters behind the existing
native service contract. Even where MIT reuse is allowed, preserve license
and attribution; do not copy a whole Companion module into our audio callback
or equate control API access with media transport.

### Recommended hardware compatibility fixture layout

Each adapter should contain device identity, documented read-only query
samples, malformed/fragmented response tests, reconnect behavior, and a
verified-on-hardware evidence file only when it has been tested on a real
device. A manifest should never instruct MixSpan to execute arbitrary
native code on install.

Do not upload the cloned module source into the public MixSpan repo as a
single vendored copy. It remains outside tracked source in build/research.
