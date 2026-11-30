# Security and safety reporting

MixSpan handles privileged audio routing and may control physical audio equipment. Please disclose vulnerabilities privately using the GitHub repository Security advisory reporting facilities when available; do not post attack instructions, raw device secrets or private firmware in public issues.

Electron runs local HTML in a sandboxed renderer with context isolation and a small allowlisted IPC bridge. The native audio engine must run independently of the renderer. Vendor USB commands require a validated adapter, explicit control permissions and safe device lifecycle handling.

Future network control should default to off, require pairing/authorization and secure remote connections. Network audio is a separate media transport. No external device-adapter entry may automatically install a kernel driver or flash device firmware.
