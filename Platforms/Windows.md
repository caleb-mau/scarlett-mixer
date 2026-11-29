# Windows backend plan

This edition has no Windows executable yet.

Windows does not need a set of new virtual endpoints to implement simple app faders.
A native implementation can use Windows Core Audio APIs:

- IMMDeviceEnumerator to select the user's existing playback device without changing it.
- IAudioSessionManager2 and IAudioSessionEnumerator to discover running audio sessions.
- IAudioSessionControl2 to associate each session with an application.
- ISimpleAudioVolume for per-session mute and volume.
- The same named-group, application-assignment and soundboard model as macOS.
- WASAPI for playback, and native WinUSB/libusb where a verified Focusrite control protocol is available.

The Scarlett Solo fourth-generation USB signature is vendor 0x1235, product 0x8218. Native Focusrite vendor-control messages must be validated independently from audio routing.

Driver signing or SysVAD is only necessary if independent virtual recording endpoints are explicitly needed in a future version. This is deliberately excluded from the simplified UI.
