#!/bin/bash
set -euo pipefail
# Only uninstall devices installed by Scarlett Mixer (requires administrator privileges).
if [[ "$(id -u)" != 0 ]]; then echo "Run with sudo to uninstall"; exit 1; fi
for name in Game Chat Music Browser System Effects Mic; do
  driver="/Library/Audio/Plug-Ins/HAL/$name.driver"
  if [[ -d "$driver" ]]; then
    bid=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$driver/Contents/Info.plist" 2>/dev/null || true)
    if [[ "$bid" == "com.calebmau.scarlettmixer.driver."* ]]; then
      rm -rf "$driver"
      echo "Removed $name"
    else
      echo "SKIPPED $driver because bundle identifier does not match"
    fi
  fi
done
pkgutil --forget com.calebmau.scarlettmixer.virtualdevices >/dev/null 2>&1 || true
/usr/bin/killall -9 coreaudiod >/dev/null 2>&1 || /usr/bin/logger -t ScarlettMixer "Reboot macOS to finish audio device removal"
