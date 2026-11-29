# Windows audio backend

The Windows implementation is not built or tested. A working port needs a Windows Audio Session API (WASAPI) mixing backend, selectable virtual audio devices based on Microsoft's SysVAD sample, a signed WDK driver build, a Windows UI and end-to-end testing on Windows hardware. The localhost control protocol and bus configuration can be reused.

Microsoft source: https://github.com/microsoft/Windows-driver-samples/tree/main/audio/sysvad
