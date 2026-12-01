# Universal software audio routing core

MatrixEngine is an original, self-contained C++20 prototype for a GoXLR-style many-to-many software routing matrix. It is not coupled to Scarlett USB transport or proprietary GoXLR source code.

Features currently implemented:
- 8 logical audio sources and 4 independent output buses.
- Per-source/target send gain, per-source gain and mute, per-bus gain and mute.
- Planar stereo float32 rendering; unconnected output buses are optional.
- A single-producer/single-consumer preallocated command ring for control updates at the audio callback boundary.
- Real-time loop with no allocations, blocking locks, logging, or device I/O.
- Per-bus post-mix peak measurement.
- Direct Chat playback to Chat Mic feedback guard.
- Hard clipping as a temporary safety bound (NOT a proper output limiter).

Run Engine/test.sh on macOS or Linux with clang++.

This is only an isolated test core. It has not been connected to the Core Audio bridge, device HAL virtual capture channels, full scene transitions, mic FX DSP or network. It has no clock drift correction and cannot publish audio to OBS by itself.

Important constraints: the command queue has ONE control-thread writer; multiple producers require serialization. The callback is the only reader. All source/output buffers must remain live and include the requested frame count. The callback max is 8192 frames. The feedback guard must be expanded beyond channel names when integrating real process captures. Audio thread processing should be measured on hardware before calling this engine low latency.
