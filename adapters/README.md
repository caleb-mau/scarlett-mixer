# MixSpan device compatibility registry

This public registry holds descriptions of audio interfaces. It does not contain executable device drivers.

A record declares its manufacturer, model, transport, optional USB VID/PID, targeted platforms, known capabilities, control adapter, reference, and verification status.

Status meanings:
- verified: all declared platform and feature claims have been tested on real hardware
- experimental: at least one feature tested, but others remain unverified
- community-reported: claimed by a contributor without a reproduced MixSpan test
- planned: research or protocol reference exists but integration is not functional

The default path for an audio interface is the operating system's existing audio driver. Native USB vendor controls are supplemental and require explicit, tested adapter implementations. A community manifest must never cause a kernel driver, firmware update, or arbitrary executable plugin to be downloaded and run.

To submit a device, add a JSON manifest in registry and describe how you obtained the capability evidence. Do not submit private serial numbers, personal recordings, firmware blobs, decrypted proprietary material, or device secrets.
