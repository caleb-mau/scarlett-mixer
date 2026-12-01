# MixSpan device registry and compatibility architecture

MixSpan's device model starts with real operating system audio endpoints:

- macOS: Core Audio physical input/output devices and process taps where available.
- Windows: WASAPI and supported process loopback. ASIO integration is a separate licensing/driver-capability project.
- Linux: PipeWire nodes and links, with ALSA and JACK compatibility.

The OS driver provides PCM input/output streams. Optional vendor-control backends can expose capabilities such as hardware gain, direct monitor, physical routing, meters and phantom power.

Community device support arrives in stages:
1. A declarative registry record validated in CI, with actual USB identifiers and test evidence.
2. An independently implemented, reviewable native adapter that uses only the advertised capabilities.
3. Physical tests, firmware-revision checks, failure/reconnect tests and a trustworthy support label.
4. Signed installer integration and updates. The registry itself never executes arbitrary code.

Avoid one hardware-specific driver for every logical software fader. Game, Chat, Music and System can be internal DSP sources. Separate virtual audio devices are optional outputs when other software needs an independent capture stream.

Network audio requires its own real-time transport with jitter/clock recovery. WebSockets are for authorization, control and presence, not raw time-critical PCM. Dante is not a generic open standard: any interoperability or certification claim must be grounded in the relevant licensed capabilities; RTP/AES67 support can be developed independently.

The public registry is deliberately data-only until an isolated, audited plugin execution model exists.
