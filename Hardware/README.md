# MixSpan capability-based hardware control adapter SDK

This is the initial original C++20 adapter selector for the universal audio workspace. Host OS backends provide capture/playback. Extra device controls such as hardware monitor, physical routing, gain and phantom power require a vetted implementation per device and firmware.

DeviceAdapterRegistry.hpp keeps generic class-compliant audio available while choosing an optional registered vendor controller only when the USB vendor ID, product ID **and known compatible firmware version** match. Unknown firmware, unsupported models and registration conflicts fall back to a generic OS audio descriptor with only capture/playback capabilities. It does not load dynamic libraries from the public JSON registry or send any USB commands.

The bundled MockSoloControl is a synthetic test object. It does not implement actual Solo hardware controls, use a real USB handle, or perform writes.

CI tests ensure: generic unknown devices preserve OS audio capabilities, unchecked hardware permissions are dropped, overlapping model/firmware ranges are rejected, a correct mock adapter is selected, and an older or unknown firmware version does not inherit newer hardware commands.

The public JSON registry is a contribution intake mechanism; its records are **not** executable drivers. Real independently implemented hardware adapters require separate review, versioned vendor protocol tests, and physical device testing. Never permit an unreviewed registry file to request firmware flashing, kernel driver installation, or physical phantom power changes.

Build: cmake -S Hardware -B build/device-registry && cmake --build build/device-registry --config Release && ctest --test-dir build/device-registry -C Release --output-on-failure
