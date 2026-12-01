# Read-only Scarlett USB transport research

Device target: Focusrite Scarlett Solo 4th Generation, VID 1235 and PID 8218.
This is an independently reconstructed Focusrite Control 2 host protocol
adapter, not a standard USB Audio Class controller. No other Scarlett models
are claimed supported or tested.

## Build with libusb 1.0

    cmake -S USBControl -B build/focusrite-usb -DCMAKE_BUILD_TYPE=Release
    cmake --build build/focusrite-usb --config Release
    ctest --test-dir build/focusrite-usb --output-on-failure

If the libusb development files are not installed, only the offline tests
are compiled. On macOS install libusb with Homebrew. On Ubuntu use the
libusb-1.0-0-dev package. Linux, macOS and Windows use different driver
permission models; these are not abstracted away by the codec.

### Operations

    build/focusrite-usb/mixspan-focusrite-usb-probe --list
    build/focusrite-usb/mixspan-focusrite-usb-probe --global-info

The first operation enumerates all Focusrite devices without opening or
claiming an interface. The second operation is **opt-in**, opens only PID
8218, and issues the Focusrite 24-byte vendor-interface IN GET request.
If the interface is in use, the adapter exits with an error and refuses
to detach the OS kernel audio driver.

For an explicit, locally saved, semantically read-only NVM read:

    build/focusrite-usb/mixspan-focusrite-usb-probe --read-nvm 1 1024 /tmp/solo-read.bin

This uses an OUT control transfer to submit a read-only DCP command 0x4005,
waits for the interrupt ACK, and reads the corresponding IN response.
The argument BYTES is capped at 262144; segment is capped at 16.
There is **no support** for DCP writeRoutes, flashErase, flashProgram,
reset, reboot, or arbitrary vendor commands. Every submitted command
is checked against the typed read-only allowlist.

Important limitations:

- The physical Scarlett has NOT been live-tested with this new adapter.
  The Mac agent is currently offline and the Linux build host has no
  attached Scarlett. Offline protocol tests and libusb compilation
  cannot establish a successful real hardware transaction.
- On some OS/device configurations, USB permission and interface ownership
  prevent controlling the vendor interface while Focusrite Control 2 is
  active. Do NOT forcibly detach the kernel audio interface.
- Read-only here describes the vendor operation, not the USB direction:
  USB requires an OUT setup frame to request a read.
- The NVM response sequence and exact per-model response semantics still
  require live confirmation. A mismatch will cause an explicit failure,
  not be silently accepted.
- Firmware image data remains local. Do not publish vendor firmware dumps.
