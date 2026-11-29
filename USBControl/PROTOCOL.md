# Scarlett USB protocol backend

The Mac controller is independent C code built on libusb. It was developed using the public Scarlett2 protocol definitions published by the Linux kernel in sound/usb/mixer_scarlett2.c. The Linux source is GPL-2.0 and has not been copied into the controller.

Upstream Linux Scarlett2 source: https://github.com/torvalds/linux/blob/master/sound/usb/mixer_scarlett2.c

## Hardware verified on the Mac

Scarlett Solo 4th Generation, USB VID 0x1235, PID 0x8218, firmware 2452. The vendor control interface is number 3 and interrupt IN endpoint is 0x83. The Linux Scarlett2 protocol initialization sequence and the GET_DATA command returned these live values:

- Direct monitoring at offset 0x108: 0
- Instrument mode at offset 0x03d: 0
- Air mode at offset 0x03e: 0
- Phantom power at offset 0x046: 1

The native helper implements INIT, GET_DATA, SET_DATA and DATA_CMD. Sending an unchanged Direct Monitor value of 0, followed by a fresh GET_DATA, confirmed that the write and readback protocol works without changing the live configuration.

## Protocol

The request message has a 16-byte header with a little-endian command, payload size, sequence number, error and padding fields. An interface-recipient USB class control transfer writes the command; a separate interrupt endpoint reports an ACK bit of 1; a second USB control transfer reads the command reply, whose command, sequence, length and error fields are verified.

The Solo Gen 4 Linux configuration maps settings through a parameter buffer at 0x0d8:

- Direct monitor: activation command 12, values 0=Off, 1=Mono, 2=Stereo
- Instrument: activation 10, values 0 or 1
- Air: activation 11, values 0=Off, 1=Presence, 2=Presence+Drive
- +48 V: activation 9, values 0 or 1

Only the supported Solo Gen 4 firmware mapping has an enabled USB write path in the helper. A mismatched model, an out-of-range value, failed ACK or failed readback results in an error, not an unconditional success.

The software never automatically toggles +48 V phantom power. The UI requests confirmation for changing it. No firmware update, erase, reset or reboot commands are implemented.

## Other Scarlett hardware

Linux Scarlett2 supports multiple 2nd, 3rd and compact 4th generation Scarlett models but firmware maps differ. The larger 4th generation models require the separate FCP protocol. The app discovers such models and routes their standard audio, without claiming their unimplemented specialized controls are ready.
