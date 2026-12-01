# MixSpan network audio core prototype

This is original C++20 code implementing **RTP v2 packet encoding/decoding of interleaved L16 PCM** using dynamic payload type 96 and a bounded packet reordering/silence-on-loss jitter buffer. RTP headers carry version, sequence, timestamp and SSRC. Samples use network byte order.

This module contains **no socket, network interface access, peer discovery, authentication or actual device streaming**. It is a codec and isolated buffer prototype, not a functioning network-audio system. It must not be advertised as AES67 or Dante compatibility without further standards implementation and interoperability tests.

The sender and receiver must agree out of band on the 48 kHz sample rate, L16 payload mapping and channel count. RTP payload type 96 requires a matching SDP mapping. Up to 8 channels are accepted by the packet codec with fixed network-packet size limits; expected real-time packets should fit local network MTU.

JitterBuffer's push and pop operations are **single-thread confined**. Do not call push directly on a network thread and pop on an audio callback simultaneously. A bounded lock-free SPSC handoff is required and is being developed separately. Neither JitterBuffer nor packet codec performs heap allocation per audio sample, but that does not make it a complete real-time-safe network transport.

Additional requirements before real network use: authenticated peer enrollment, encryption and management, RTP/RTCP control/clock metrics, receive buffer policy, packet pacing, resampling and drift correction for independent device clocks, UDP sockets, firewall behavior, reconnects, PTP/AES67 profiles and tests with actual network hardware.

Source: Network/RtpL16.hpp. Run Network/test_rtp.cpp from the CMake native host test targets.

## Thread handoff (original SPSC queue)

Network/SpscPacketQueue.hpp implements a fixed 128-slot producer/consumer queue holding at most 1200 bytes per packet, with release/acquire atomics and no heap allocation or blocking locks in push/pop. It is designed for one network receive thread and one audio render thread. A stress test passes 10,000 ordered messages across two actual C++ threads and verifies capacity/drop handling.

The receiver audio callback would drain this queue and insert the incoming packets into JitterBuffer on that same callback thread, where the single-threaded reorder logic is safe. **The queue is not a generic MPMC data structure** and no network listener, socket or audio device is started here. Overflow is intentionally reported rather than blocking an audio callback.

This module is necessary groundwork, not evidence that end-to-end network audio is already implemented or realtime interoperable with AES67.
