#!/bin/bash
set -euo pipefail
BASE="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$HOME/Library/Application Support/ScarlettMixer/DeviceInstallers"
WORK="$BASE/build/VirtualDevices/packages/starter"
PKG="$OUT/Scarlett-Buses-install.pkg"
[[ "$#" -gt 0 ]] || { echo "Specify mix names" >&2; exit 2; }
rm -rf "$WORK"
mkdir -p "$WORK/Root/Library/Audio/Plug-Ins/HAL" "$WORK/Scripts" "$OUT"
for NAME in "$@"; do
  KEY="$(printf '%s' "$NAME" | tr -cd 'A-Za-z0-9_-')"
  [[ "$KEY" =~ ^[A-Za-z][A-Za-z0-9_-]{0,27}$ ]] || exit 2
  bash "$BASE/VirtualDevices/build-device.sh" "$KEY" "$NAME"
  cp -R "$BASE/build/VirtualDevices/$KEY/$KEY.driver" \
    "$WORK/Root/Library/Audio/Plug-Ins/HAL/$KEY.driver"
done
cat > "$WORK/Scripts/postinstall" <<'POST'
#!/bin/bash
# Audio reload interrupts calls; run only after Installer approval.
# SIP may block restart, so reboot the Mac if endpoints do not appear.
/usr/bin/killall -9 coreaudiod >/dev/null 2>&1 || \
  /usr/bin/logger -t ScarlettMixer "Restart Mac to activate Scarlett audio buses"
exit 0
POST
chmod 755 "$WORK/Scripts/postinstall"
pkgbuild --root "$WORK/Root" --scripts "$WORK/Scripts" \
  --identifier "com.calebmau.scarlettmixer.buses" --version 0.3.0 \
  --install-location / "$PKG" >/dev/null
echo "DEVICE_PACKAGE_READY=$PKG"
