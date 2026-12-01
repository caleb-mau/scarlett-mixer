# MixSpan native audio host, C++20

NativeHost is a cross-platform OS audio device discovery and software graph control process. Electron starts it and communicates through private JSON-lines stdio, not an open network socket.

## Present capabilities
- macOS Core Audio enumerates actual input/output endpoints, channel count, nominal sample rate and default device. Tested on 16 endpoints including Scarlett Solo.
- Windows WASAPI enumerates multimedia audio endpoints and current OS mix format. Hardware capture/render is not yet implemented or tested.
- Linux ALSA detects card identities via procfs. Channel count and rate remain unknown until real stream queries exist.
- The standalone MatrixEngine maintains sends between eight sources and four buses, gain/mute, and feedback safeguards. Graph settings can be changed from Electron now, but actual PCM is not processed.

## Build
    cmake -S NativeHost -B build/native-host -DCMAKE_BUILD_TYPE=Release
    cmake --build build/native-host --config Release
    ctest --test-dir build/native-host -C Release --output-on-failure

Or use npm run build:native from apps/desktop to build, test and stage the native executable for packaging.

## Command protocol
Start the executable with --serve, then send one line per command:
    PING
    DEVICES
    STATE
    SEND Game Broadcast 0.5
    SOURCE_GAIN Mic - 0.75
    SOURCE_MUTE Chat - 1
    BUS_GAIN - Broadcast 0.6
    BUS_MUTE - ChatMic 0
    QUIT

Responses are JSON on stdout. Valid sources: Mic, Game, Chat, Music, Browser, System, Sampler, Line. Valid buses: Monitor, Broadcast, ChatMic, Recorder. Valid gain range: 0 to 1. The Chat to ChatMic direct feedback route is rejected.

Use --list for actual OS audio device JSON and --self-test for the isolated software engine test.

No vendor USB interface is claimed and no firmware, phantom power or hardware configuration writes are issued by this service. It does not yet handle PCM capture, physical output rendering, DSP effects or network audio.

## Experimental live mic-to-hardware monitor (opt-in)

MixSpan includes a native real-time full-duplex monitor based on miniaudio 0.11.26 and the original C++ MatrixEngine. It does **not** run when the desktop app starts.

The native STREAM_DEVICES request enumerates actual capture and playback interfaces for the device picker. The native MONITOR_START capture-index playback-index input-channel request opens only the selected physical capture/playback pair, with float32 audio and nominal 48 kHz processing. Microphone input is routed through the Mic logical source and the Monitor bus. MONITOR_STOP closes the duplex hardware stream.

The UI requires a specific manual Start action and an explicit feedback warning. If Mic to Monitor is disabled, it can set a conservative 15% send after user confirmation. Default monitoring is OFF.

Example hardware setup: select Scarlett Solo 4th Gen as capture and playback and choose the channel carrying the XLR microphone (usually physical channel 2, zero-based index 1). The device may provide more channels than the shown microphone pair.

Important limitations: the stream implementation has compiled and passed offline tests, but **no live microphone listening test has been performed on the user's machine yet**. It does not implement independent Broadcast/ChatMic virtual capture devices, process taps, microphone DSP effects, network audio, or the full hardware clock/latency test suite. Enabling a live microphone to speaker route can cause feedback: use headphones and keep hardware direct monitoring off when testing software monitoring. Do not assume the current hard clipping is a production-safe limiter.

The implementation does not flash firmware or change Focusrite hardware configuration; all audio data is handled through the OS audio interface. The miniaudio source is included under its MIT-0 license in ThirdParty/miniaudio.
