# Scarlett Mixer

A native macOS audio workstation built around Focusrite Scarlett hardware. Independent of the manufacturer's control application. Mix, monitor, record, and route audio using software-created endpoints that connect to the real Scarlett interface.

## Physical USB Scarlett plus real selectable Mac audio devices

The Scarlett is the physical USB audio interface. The mixer discovers connected Scarlett hardware and determines whether the product uses Scarlett2, FCP, legacy, or standard USB Audio control paths.

The app can create a genuine macOS Core Audio stereo input/output device for every mix. Device names look like:

- (Scarlett) Game
- (Scarlett) Chat
- (Scarlett) Music
- (Scarlett) Browser
- (Scarlett) System
- (Scarlett) Sounds
- (Scarlett) Mic
- (Scarlett) My Game

These named devices are virtual Core Audio endpoints, not new physical USB ports. They appear in macOS device selection and in the audio settings of games, OBS and other applications only after their drivers have been installed and successfully loaded by macOS.

A native C++ audio bridge captures all active named buses and mixes them into the selected Scarlett physical output. The bridge also has a path to route a physical mic into the independently selectable Mic device. The Scarlett Solo 4th Gen XLR microphone is physical input 2.

## Screens

- Inputs: physical channel meters and native Scarlett2 USB controls when mapped. The Solo 4th Gen supports reading Direct Monitor, Instrument, Air and +48V. Direct Monitor writes have been tested and read back. +48V changes require confirmation.
- Mixer: named group faders, per-app levels, per-app group selection, soundboard.
- Routing: choose the default Mac audio device, selected physical Scarlett output, or the named Scarlett bus corresponding to each group.
- Audio Devices: install one device or all starter devices via macOS Installer, view active and installed status, remove unused devices.
- Scenes: save and recall software mix levels and routes for uses such as podcasts, gaming and worship services. Never auto-change 48V phantom power when recalling.
- Network: local Stream Deck control foundation, with network audio streaming still to be implemented.
- Settings: device USB model identification, protocol type, channel counts and sample rate.

## Installation

Build on macOS with Xcode, Swift 6, libusb and pkg-config:

    brew install libusb pkg-config
    bash Packaging/build-app.sh
    open "build/Scarlett Mixer.app"

Choose Audio Devices and click Install All, or run:

    bash VirtualDevices/package-device.sh install Game
    bash VirtualDevices/package-device.sh install MyGame "My Game"
    bash VirtualDevices/package-set.sh Game Chat Music Browser System Sounds Mic

The resulting package files are in the user's Library/Application Support/ScarlettMixer/DeviceInstallers directory. Installation needs an administrator password and may interrupt audio. A Mac restart can be necessary to activate HAL devices on newer macOS versions. Never disable SIP.

The compiled app includes the custom driver build tools and their complete source so users can create more named devices from the interface, provided Xcode command line tools are installed.

The C++ bridge checks the physical Scarlett sample rate and currently requires 48 kHz. It does not silently change the hardware sample rate. Other rates require a resampling bridge.

## Supported Scarlett products

The app discovers all USB Scarlett models through IOKit and Core Audio and offers basic routing through the native Mac audio interfaces. Vendor control support depends on the model:

- Scarlett2: the Solo 4th Gen (firmware 2452) is tested. Linux also documents many 2nd/3rd and compact 4th Gen interfaces.
- FCP: later, larger 4th Gen units need a separate Focusrite Control Protocol client, not Scarlett2 commands.
- Legacy or class-compliant audio devices: usable as physical Core Audio inputs and outputs even without specialized vendor control access.

Full hardware control for every model is a goal, not completed functionality.

## Stream Deck control

Local-only API on 127.0.0.1:17861. Examples:

    GET /health
    POST /channel/game/volume?value=0.65
    POST /channel/game/mute?value=1
    POST /route/game?destination=bus
    POST /route/chat?destination=scarlett
    POST /pad/0
    POST /scene/name?name=Sunday%20Service

This app does not expose control to the public internet.

## Limitations

The new renamed HAL device bundles and installers compile and validate. The actual drivers have not yet been loaded by this Mac, because installation/reloading Core Audio requires administrator approval. Therefore, end-to-end device-to-Scarlett audio capture has not yet been physically validated. Do not describe the whole system as production-ready.

Independent OBS recording outputs can capture the named buses once installed, but the current bridge plays all named buses through one Scarlett physical stereo pair. Advanced routing to many hardware output pairs, per-destination independent mixes, sample-rate conversion, hardware clock-domain drift control, multi-machine network audio, and Windows virtual audio drivers remain future work.

## Licenses and references

The UI and native bridge are our own code. Per-app process routing adapts the MIT-licensed SoundRouter project (LICENSE-ROUTING-CORE). The USB helper links dynamically to LGPL-2.1-or-later libusb (Licenses/libusb-LGPL-2.1.txt). The endpoint drivers are GPL-3.0 software derived from BlackHole, with corresponding source in Licenses/BlackHole-source.tar.gz, required license in Licenses/BlackHole-GPL3-LICENSE.txt, and modified compilation scripts in VirtualDevices/. The downstream driver is independently branded ScarlettAudioBus, not BlackHole.

The Scarlett2 hardware command format comes from the Linux kernel driver (sound/usb/mixer_scarlett2.c). See USBControl/PROTOCOL.md for commands and hardware testing details.

Unofficial project, not affiliated with or endorsed by Focusrite.

## Easy installation, fewer audio devices

The recommended download is Scarlett-Mixer-Setup.pkg. It installs the native app and the Scarlett buses you choose through the normal macOS Installer, requiring administrator authorization only once for that installation. The choice screen defaults to Game, Chat and Mic. Music, Browser, System and Sounds are optional. Another choice safely removes legacy generic Scarlett Mixer alpha drivers after validating their original bundle ID and brand. Other manufacturers' audio devices are never touched.

Once the app is installed, Audio Devices > Manage Audio Devices opens a bundled installer to modify the built-in bus selection. The installer does not require Xcode or executing shell commands. Additional custom-named buses currently use a per-device installer: a single dynamically configurable HAL driver is not implemented yet, so arbitrary new names cannot be created without macOS system authorization.

The Scarlett USB hardware continues to appear as its real Core Audio input/output device. It cannot be safely hidden from all macOS applications without interfering with physical playback and recording. Only the optional virtual Scarlett Mixer buses should be installed as needed.

## Persistent USB control

The Solo 4th Gen USB control client now runs in a persistent helper process. It claims the vendor control interface once, exchanges updates through stdin/stdout, and does not reopen the device during normal refreshes. A missing/disconnected Scarlett triggers a delayed reconnection attempt, not a new USB handshake on each UI refresh.

## Native Stream Deck plugin

The Scarlett Mixer Stream Deck plugin is built using Elgato SDK v3. It includes volume buttons and encoders, mute, sound pads, scene recall and routing actions, with status feedback. The app bundles the plugin, and the Settings panel has an Install Stream Deck Plugin action. A standalone .streamDeckPlugin package is also available in the release. Stream Deck software 7.1 or newer is required. Physical key/encoder integration awaits testing with Stream Deck installed.

## Installable macOS DMG (v0.3.3)

A distributable signed disk image is built and available in the GitHub releases. Open Scarlett-Mixer-macOS-arm64.dmg, then open the recommended package inside to select the audio devices you need. Alternatively, drag the app to Applications and manage audio devices from the app later. The same DMG includes the Stream Deck plugin and a quick-start guide.

The application, USB helpers and DMG use Caleb Media Studio LLC's Apple Developer ID Application signature with hardened runtime and Apple timestamp. The pkg installer remains unsigned because a separate Developer ID Installer certificate is not installed. The release has not been notarized and Mac Gatekeeper may request manual approval. No System Integrity Protection changes are recommended.

Packaging scripts in the Packaging folder can reproduce the app bundle, optional-driver installer, signed disk image, Stream Deck package and SHA-256 manifests.

## Universal software audio workstation (prototype)

The existing Scarlett Mixer app is growing into an independent hardware-agnostic workstation. Any physical audio device recognized by macOS, Windows or Linux can become a source or destination through a platform-specific backend. Scarlett and Focusrite devices receive optional extra control features via validated USB protocol adapters; the standard class-compliant audio driver remains the physical PCM path.

A GoXLR-inspired SwiftUI Studio workspace is on the feature/goxlr-software-mixer branch. The new original C++20 Engine/MatrixEngine.hpp core implements true many-to-many software sends for Monitor, Broadcast, Chat Mic and Recorder, and its independent unit tests pass. **This matrix is not yet wired to the app's live Core Audio bridge or OBS capture endpoints.** Do not confuse the tested DSP algorithm with a complete released system.

- Full architecture: docs/UNIVERSAL-AUDIO-WORKSTATION.md
- GoXLR Ghidra evidence: docs/GOXLR-GHIDRA-RESEARCH.md
- Focusrite firmware metadata and safety: docs/FOCUSRITE-FIRMWARE-RESEARCH.md
- Native hardware adapter contract: Hardware/DeviceAdapter.hpp
- Original standalone matrix test: Engine/test.sh
- Read-only public firmware-header inspector: Research/firmware_metadata.py

Local network control will use an authenticated event API. Network audio must use a real-time transport with timestamps, jitter handling and clock conversion, not UI WebSocket messages. Firmware images are not needed for normal software routing and are not bundled or decompiled by this project.


## Reverse-engineering and real firmware USB readback (Nov 30, 2026)

This project now has research and a real read-only firmware extraction
implementation from a physical Scarlett Solo 4th Gen running firmware 2452.
The retrieved App_Upgrade segment is 262144 bytes. Two direct USB reads
matched SHA-256 exactly. The user's local file is under Downloads; **no
proprietary firmware image or vendor decompiled code is tracked in Git**.

- Full read-only procedure: USBControl/FIRMWARE-READBACK.md
- Focusrite official Control 2 decomp, release feeds and embedded images:
  docs/FOCUSRITE-CONTROL-2-APP-RESEARCH.md
- Flash partition mapping, validation and license:
  docs/FOCUSRITE-FIRMWARE-RESEARCH.md
- Original testable embedded firmware manifest checker:
  Research/focusrite_app_firmware_inventory.py
- Read-only physical USB descriptor tool: Research/usb_descriptors.c

To dump a supported Solo App_Upgrade partition, use the explicitly opt-in
scarlett2_probe --list-flash or --dump-firmware commands. The firmware
investigation does not add any automatic flash operations to the mixer
application and does not make the real-time DSP graph depend on firmware.
