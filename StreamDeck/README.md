# MixSpan Stream Deck compatibility plugin

Native Elgato Stream Deck plugin using official SDK 3.0.6. Requires Stream Deck 7.1 or newer and Scarlett Mixer v0.3.2 or newer running on the same Mac.

Actions:
- Mix Volume: press a key to raise, lower, set or toggle mute for a mix. On Stream Deck +, rotate a dial to adjust and press to mute.
- Mute / Unmute: toggle a named mix with live mute feedback.
- Soundboard Pad: trigger a numbered pad.
- Recall Scene: recall a saved mix scene by name.
- Route Mix: switch a mix between Mac default, Scarlett hardware, or its named Scarlett Core Audio bus.

The property inspector offers a menu for mixers, saved scenes, pads and destinations, provided the Scarlett Mixer app is running.

The plugin communicates only with http://127.0.0.1:17861. No network or cloud account required.

## Installation

With Elgato Stream Deck software installed, double-click the Scarlett plugin package from the release. Alternatively, in Scarlett Mixer open Settings and click Install Stream Deck Plugin. The plugin is bundled in the app.

## Build and test

From the StreamDeck directory:
- npm ci
- npm test
- npm run typecheck
- npm run build
- npm run validate
- npm run pack -- --force -o ../build/StreamDeck

On the development Mac, the official Elgato SDK compiler, manifest validator, package packer, API unit tests and Scarlett Mixer local state endpoint have been tested. The physical Stream Deck application is not installed there, so actual key and dial hardware interaction remains unverified.

The plugin retains its original UUID to preserve existing installations while the new MixSpan control service is developed.
