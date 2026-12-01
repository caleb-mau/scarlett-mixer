# Shure ULX-D read-only control protocol foundation

ULX-D receivers document GET/REP ASCII control messages over TCP port 2202 in the published Shure third-party command-string reference:

https://www.shure.com/en-US/docs/commandstrings/ULXD

UlxdProtocol.hpp is an original, bounded C++20 streaming parser. It handles fragmented/coalesced reports, rejects unrecognized operations (including SET), rejects invalid channel ranges, strips only expected optional braces, and limits buffered data. It has no network socket or transmitter/radio access and does not run in the PCM callback.

The currently supported outgoing request primitive is the non-mutating GET MODEL identity command. Actual network connection logic, handshake validation, status polling/subscriptions, RF health normalization and persistent reconnects are separate work and require an authorized physical receiver before a VERIFIED compatibility claim.

Test from the root repository:

    cmake -S NativeHost -B build/native-host -DCMAKE_BUILD_TYPE=Release
    cmake --build build/native-host --config Release
    ctest --test-dir build/native-host -R Shure --output-on-failure

Do not use auto-discovery to apply RF power, frequency, encryption or transmitter sync changes. Keep vendor-specific command implementations outside the generic PCM engine.
