# Open driver and routing ecosystem references

The following projects are independent technical references, not integrations already implemented in MixSpan. Read and respect each license before porting any code.

| Project | Why inspect it | Current integration |
| --- | --- | --- |
| Linux ALSA Scarlett2 (https://github.com/torvalds/linux/blob/master/sound/usb/mixer_scarlett2.c) | Published Scarlett hardware USB protocol and model tables | Independently written Solo helper |
| Linux Focusrite FCP (https://github.com/geoffreybennett/linux-fcp) | Larger Scarlett interface control | Research only |
| Splitwave (https://github.com/Horuse/Splitwave) | Per-app capture, cross-platform graph and virtual devices | Reference only |
| cross-audio/cross (https://github.com/cross-audio/cross) | Native OS backend separation | Reference only |
| LoopCraft (https://github.com/KerpoOrg/loopcraft) | Core Audio process tap latency and aggregate clock issues | Reference only |
| GoXLR-on-Linux (https://github.com/GoXLR-on-Linux/goxlr-utility) | Hardware protocol and discovery design | Interoperability research |
| PipeWire (https://gitlab.freedesktop.org/pipewire/pipewire) | Linux audio graph and RTP modules | Backend planned |

A generic OS audio backend is higher priority than a catalog of proprietary device drivers. A physical device that macOS, Windows or Linux already recognizes should be discoverable for audio I/O without another kernel driver. Vendor-specific USB features are optional hardware-control adapters.

Code licenses are not interchangeable. The Linux kernel and related drivers are commonly GPL; MixSpan must not silently copy their code into MIT-licensed files. Independent protocol implementations and clearly isolated license-compliant components are preferable.

Dante is proprietary technology with certification and licensing requirements. MixSpan can target open RTP/AES67 interoperable audio, but a generic RTP engine is not a certified Dante implementation.
