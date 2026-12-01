# MixSpan desktop (Electron)

Cross-platform control/UI shell, currently based on Electron 45.5.0.

Run npm ci, npm run check and npm start.

Actual fader, mute, scene, pad and existing single-destination routing controls communicate with the legacy Scarlett Mixer service at http://127.0.0.1:17861. Only the Electron main process accesses the localhost API, behind an allowlisted IPC bridge. The sandboxed renderer never receives Node.js or raw HTTP access and cannot navigate to arbitrary remote pages.

Without the legacy backend running, the UI displays an offline state. The independent C++ matrix engine exists in the repository but has not yet been connected to real-time PCM or virtual capture endpoints. On Windows and Linux this release is a UI shell until host-specific audio backends are implemented.

Packaging scripts:
- npm run pack:mac makes a macOS app directory.
- npm run pack:win makes a Windows NSIS installer on Windows.
- npm run pack:linux makes an AppImage on Linux.

These are packaging capabilities, not claims that native audio routing works on every OS. Complete releases will need native backends, signal-path tests and signing.

## Opt-in native monitor

The real-time native host includes a duplex microphone-monitor proof of concept using miniaudio, with the original MatrixEngine processing its first physical PCM stream. The Electron GUI has capture device, playback device and physical channel selectors plus a confirmation gate before enabling output.

Live monitoring is disabled by default. Code builds and device enumeration have been tested, but real microphone listening and performance tests remain pending. Only the Monitor bus is currently rendered to hardware. Other graph buses exist as state but are not yet published as independent virtual capture endpoints.

## Repeatable desktop distributions

The CMS GitHub workflow mixspan-packages.yml packages unsigned experimental installers on macOS, Windows, and Linux, with native C++ host builds and tests before packaging. It can be triggered manually or on a version tag.

Successful packages are not proof of fully working hardware routing. Windows installers are unsigned, and CI Mac packages are neither Developer ID signed nor notarized. Treat CI artifacts as experimental until testing and signing are complete.

The native service caches physical and virtual device discovery for about 15 seconds between UI status refreshes, avoiding repeated full Core Audio/WASAPI/ALSA scans. The Devices screen provides a manual Refresh button. No additional USB interface claim is made by refresh.

## Alpha 3 change

The native C++ graph is now the primary mixer's control source when the old Scarlett compatibility service is offline. Independent fader gain/mute, the graph send matrix, native device inventory, and mic monitor selection work without SwiftUI.

Native graph settings persist across app restarts in a validated userData JSON file. Graph restoration never starts a microphone, changes phantom power, flashes firmware or opens an audio stream. Physical capture remains explicit opt-in, and app PCM capture / independent virtual outputs are still unfinished.


## Modular TypeScript main process and official Framer brand

Electron's privileged control plane and its sandbox preload are now authored in strict TypeScript under apps/desktop/ts. See docs/architecture/ELECTRON-NATIVE-BOUNDARY.md for module responsibilities and the IPC security model. Compiled dist output is generated at build time and is not committed; the existing CJS entrypoints are short compatibility loaders.

Run npm run build:ts before starting Electron, and npm run check for TypeScript plus regression tests. Packaging first builds TypeScript and then the C++ audio host. The actual UI in src/index.html / src/renderer.js was intentionally left unchanged during this migration so ongoing design work is not overwritten.

The actual Framer double-M mark and palette tokens are mirrored in assets/brand with source notes. A downloaded MixSpan brand kit archive was not found on the Mac, so the Framer design remains the authoritative visual reference.

For real developer-program and hardware testing paths, see docs/integrations/DEVELOPER-ACCESS.md.

### Unified system inventory (backend only)

The new typed SystemInventory stores device observations and expected-installation checks, and exposes an authenticated read-only systemState IPC call. It does not contact RF devices or Dante, and it does not modify hardware. Unknown health and clocks remain unknown. Expected devices, venue configuration and physical preflight validation still need product/workflow implementation.
