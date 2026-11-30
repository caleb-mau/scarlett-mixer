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
