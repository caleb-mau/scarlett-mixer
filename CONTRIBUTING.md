# Contributing to MixSpan

MixSpan is an open, cross-platform audio workspace for creators, gamers, worship, broadcasting, live production and general-purpose computer audio.

Contributions are welcome in the Electron UI, DSP engine, Core Audio/WASAPI/PipeWire integration, network protocols, documentation, validation, and device compatibility metadata.

Open an issue or draft PR with a clear description, test results, platform, exact device model and public references. Device entries belong in adapters/registry and should not be marked verified without real device test evidence.

Do not upload proprietary Focusrite/GoXLR programs or decompiler outputs, unlicensed third-party driver source, user microphone audio, private identifiers, serial numbers, recovery flash images, or firmware binaries. Respect the license of every borrowed component; the existing virtual HAL driver has GPL source and obligations separate from the MIT control and UI code.

USB interface discovery should begin with read-only descriptors and public protocols. Firmware writes, hardware resets, phantom power changes and privileged driver installation must have explicit user confirmation and safety tests. Never run those actions automatically as part of discovery.

For the Electron UI, run npm ci and npm run check under apps/desktop. For the native C++ engine, run Engine/test.sh. Hardware functionality must be validated separately.
