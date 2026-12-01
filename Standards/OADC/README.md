# Open Audio Device Control (OADC), proposed profile

This is a draft prototype, not a formally recognized industry standard.
The goal is to give firmware vendors discoverable typed controls while
reusing USB Audio Class, AES70 and MIDI-CI where appropriate.

- Draft specification: SPEC.md
- Example manifest: examples/example-manifest.json
- JSON schema: manifest.schema.json
- C++20 frame reference: reference/OadcFrame.hpp
- Frame conformance tests: reference/test_oadc_frame.cpp

The reference codec builds offline without drivers or third-party libraries.
It does not issue audio or firmware commands and requires no proprietary code.

To test, compile reference/test_oadc_frame.cpp with g++ -std=c++20 -Wall -Wextra -Werror.
