# miniaudio 0.11.26

Source: https://github.com/mackron/miniaudio
Pinned upstream commit: 877ea4a7c2601c7b0f2a44e83dfac42e6470fea6
Upstream tag: 0.11.26 (October 31, 2026)

Original code by David Reid, licensed under the alternative MIT No Attribution (MIT-0) or public domain terms in LICENSE. MixSpan elects the permissive MIT-0 terms. The source is copied unmodified into this directory.

Purpose: platform-neutral native audio device capture and playback for opt-in monitoring. Third-party miniaudio is independent from MixSpan's own MatrixEngine routing graph. It does not include any proprietary Focusrite firmware or GoXLR code.

Miniaudio's full-duplex mode may resample audio when capture/playback device clocks or rates differ. It does NOT eliminate the need for clock-drift testing, buffering, low-latency measurement, or separate OBS virtual capture endpoint drivers.
