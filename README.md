# Scarlett Mixer

Native software audio routing and a GoXLR-like mixer for macOS, built around the Focusrite Scarlett Solo 4th Gen.

## Features in the macOS prototype

- Native SwiftUI mixer with Game, Chat, Music, Browser, System, Effects and Mic channel strips.
- Individual faders, mute, separate per-application faders, assignable channels and persistent settings.
- Per-application routing via Core Audio process taps (based on MIT-licensed SoundRouter).
- Custom software categories can be created and removed. New devices can be built and packaged through the app, with separate macOS administrator approval to install or uninstall their HAL drivers.
- Seven standalone, selectable stereo virtual audio devices built from the GPL-3.0 BlackHole driver.
- C++20 Core Audio bridge monitors virtual devices through the Scarlett physical output.
- Scarlett XLR microphone input channel 1 to independent stereo Mic virtual input.
- Soundboard pads with effects mix into virtual Mic.
- No proprietary Focusrite driver reverse engineering or replacement.

## Installation

1. Run: bash Tools/package-virtual-devices.sh Game Chat Music Browser System Effects Mic
2. Run: bash Packaging/build-app.sh
3. Open: build/Scarlett Mixer.app
4. When OBS, streams, calls, or recordings are stopped, use Virtual Devices > Open Device Installer. Grant macOS administrator authorization. The installer attempts to restart Core Audio and interrupts sound briefly. If the new devices do not appear, reboot macOS; do not disable SIP.
5. Open or relaunch Scarlett Mixer. Start the audio bridge in Virtual Devices if needed.
6. Use App Sources to route Minecraft to Game, Chrome to Browser, etc. Apps that allow selecting a sound device can also choose those virtual devices directly.
7. OBS can add Game, Chat, Music, Browser, System, Effects or Mic as an independent audio input.

## Advanced

- bash Tools/build-virtual-device.sh Podcast builds a separate 2-channel selectable Podcast driver. Installing it requires admin authorization and a Core Audio restart.
- The virtual-device bridge is Bridge/main.cpp, compiled with bash Bridge/build.sh.
- A custom channel does not automatically become a visible virtual audio device until its driver is built and installed.
- sudo Tools/remove-virtual-devices.sh uninstalls only device bundles with the expected identifier.
- Scarlett Solo still has only two physical playback output channels.
- The Core Audio bridge is fixed at 48 kHz; drivers support 44.1 and 48 kHz.
- Independent monitor/stream mixes, a Stream Deck extension and Windows builds need additional engineering and testing.
- Microphone bridging may require macOS microphone permission. It uses Scarlett Solo physical input channel 1.
- Avoid simultaneous direct Scarlett playback and virtual monitoring that might duplicate a source.
- Soundboard starts with four empty pads; import local audio files.
- This is an early prototype, not yet validated for production.

## Licensing

AudioRouterCore is derived from SoundRouter by Daniel Tien under MIT License. License in LICENSE-ROUTING-CORE.

Virtual audio drivers are generated from BlackHole by Existential Audio Inc. under the GPL-3.0. They are separate Core Audio HAL plugins, not linked to the Swift application. Modified driver binary redistribution requires corresponding GPL-3.0 source and license. Upstream source: https://github.com/ExistentialAudio/BlackHole

The C++ bridge is original source for this project.

## Status

Mac app source, C++ bridge and seven HAL drivers compile on Apple Silicon macOS 27 / Xcode 27. Full live signal-flow and microphone validation are pending safe installation. Windows would require a separate WASAPI and WDK SysVAD backend, which is not built or tested.

## Local Stream Deck HTTP API

Local-only server on 127.0.0.1:17861 while the app runs.

- GET /health
- POST /channel/game/volume?value=0.73
- POST /channel/game/mute?value=1
- POST /pad/0
- POST /effects-to-mic?value=0.25

Example command: curl -X POST 'http://127.0.0.1:17861/channel/game/volume?value=0.5'

Use a Stream Deck HTTP action or a script command. The API listens only on the loopback interface, not on the network.

## Windows

See Windows/README.md. Mac version builds; Windows port requires separate WASAPI and virtual-device driver implementation.


## Custom device workflow

In Mixer, choose New Channel, type a name such as Podcast, and create. The app builds a real standalone stereo Core Audio driver from included GPL source and launches its install package. Approve the Installer only when no recording or stream is active. After Core Audio restarts, reopen the app and assign an audio application to that new device. Use the Virtual Devices panel to build/rebuild or uninstall a custom device. This is not an instant hot-plug operation.

## Test coverage

- SwiftUI app builds and runs on the owner's Mac.
- Seven named HAL driver bundles compile and pass codesign verification.
- A custom Podcast driver install and uninstall package was built and inspected, not installed.
- C++ StereoRing audio buffer self-test passes.
- Local Stream Deck HTTP health, Game fader and mute changes verified on 127.0.0.1.
- Cross-origin web requests are rejected with HTTP 403.
- Real audio transmission, Mic capture, OBS separation, and low-latency testing require installing drivers while OBS is idle.


## macOS 27 Core Audio reload

On the owner's Mac, the first test installer completed, but the audio daemon did not restart and the devices had not appeared in Core Audio. macOS rejected launchctl kickstart due to System Integrity Protection. The installer now attempts the established coreaudiod termination/relaunch technique, while preserving SIP. If it cannot reload the devices, reboot macOS after saving work. Never disable SIP to fix a virtual audio driver.
