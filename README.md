# Scarlett Mixer

A native macOS mixer for the Focusrite Scarlett Solo 4th Generation.

## Experience

Plug in your Scarlett and open the app. It identifies the real USB signature automatically: Focusrite vendor ID 0x1235 and Solo fourth-generation product ID 0x8218.

There is no device selection, virtual output list, routing wizard, or driver installation. The app uses the macOS audio output already selected by the user. It does not change that default.

Six starter mixes are available: Game, Chat, Music, Browser, System and Sounds. Add a mix with one click and assign any detected app from the app list. Each mix has one fader and mute switch. Each app also has a simple independent volume slider.

Four sound pads play into the current audio playback path. Local Stream Deck commands can adjust group levels and trigger sounds.

## How it works

The real Scarlett is identified by macOS IOKit USB hardware descriptors and matched to its Core Audio device. The native SwiftUI app then adjusts application playback using macOS Core Audio process taps. The Core Audio engine is adapted from the MIT-licensed SoundRouter project. This prevents a named or persistent virtual audio driver from being necessary for basic per-application volume control.

When a group and application are both at 100%, the app restores native macOS passthrough. Lowering a fader activates process-tap processing for that app. macOS may create temporary private aggregate objects under the hood, but there is no new physical output and no persistent, separately named virtual HAL device.

The application does not modify Focusrite firmware, hardware gain, AIR mode, phantom power, or direct monitoring.

## Hardware communication

The official Focusrite Control 2 on the Mac is a native C++ app that includes libusb. Linux Scarlett2 has reverse-engineered Focusrite control protocol support for the fourth-generation Solo. Focusrite's own documentation confirms hardware direct-monitor mixing and a stereo loopback input.

**Hardware detection is implemented. Hardware control writes are not yet implemented.** Sending unverified USB commands could inadvertently change 48 V phantom power, input gain, direct monitoring, or device state. Until the Solo's vendor protocol is verified on its exact firmware, Focusrite Control 2 continues to manage those controls.

The physical XLR microphone is input 2 on Scarlett Solo 4th Gen. The Scarlett exposes a stereo loopback pair in addition to its analogue inputs. The software groups in this app are separate faders, not separate independent hardware stereo outputs.

## Install and build

On macOS 15 or newer, run:

    bash Packaging/build-app.sh

Then open the app at:

    build/Scarlett Mixer.app

Grant system audio recording permission when macOS asks to enable application-specific sound processing.

## Stream Deck API

The app runs a localhost-only HTTP API on 127.0.0.1:17861.

    GET /health
    POST /channel/game/volume?value=0.5
    POST /channel/game/mute?value=1
    POST /pad/0

It does not listen on the LAN. Browser-origin calls are rejected. Stream Deck can invoke the requests from a local script.

## Previous experimental driver cleanup

The earlier v0.1.x experimental app installed seven persistent BlackHole-derived Core Audio HAL drivers. This edition does not need them and does not install them. Maintenance/remove-previous-drivers.sh verifies their original bundle identifiers and removes only those drivers, with administrator authorization. Audio may pause; reboot if needed. Do not uninstall during an audio recording, stream, or call.

## Licensing

The audio routing engine is adapted from SoundRouter by Daniel Tien, MIT licensed. See LICENSE-ROUTING-CORE. The UI and hardware USB detector were written specifically for this project. The reused Swift sources have been cleaned of non-English comments and localized strings.

## Status

SwiftUI app builds on Apple Silicon macOS 27 and detects the Focusrite hardware through its USB signature. Hardware control beyond device detection is not yet working. Per-app tap audio performance still needs live listening and latency verification. Windows is not supported yet.

## Windows

A Windows native WASAPI session-mixer backend is planned, without virtual devices. See Platforms/Windows.md. It has not been compiled or tested.
