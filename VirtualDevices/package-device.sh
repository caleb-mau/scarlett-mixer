#!/bin/bash
set -euo pipefail
MODE="$1"
KEY="$2"
TITLE="$KEY"
if [[ "$#" -ge 3 ]]; then TITLE="$3"; fi
[[ "$MODE" == install || "$MODE" == uninstall ]] || exit 2
[[ "$KEY" =~ ^[A-Za-z][A-Za-z0-9_-]{0,27}$ ]] || exit 2
BASE="$(cd "$(dirname "$0")/.." && pwd)"
LOWER="$(printf '%s' "$KEY" | tr '[:upper:]' '[:lower:]')"
BUNDLE_ID="com.calebmau.scarlettmixer.driver.$LOWER"
OUT="$HOME/Library/Application Support/ScarlettMixer/DeviceInstallers"
WORK="$BASE/build/VirtualDevices/packages/$KEY-$MODE"
PKG="$OUT/$KEY-$MODE.pkg"
rm -rf "$WORK"
mkdir -p "$WORK/Scripts" "$OUT"
cat > "$WORK/Scripts/postinstall" <<'POST'
#!/bin/bash
# macOS audio service may be SIP-protected; reboot when reload is refused.
/usr/bin/killall -9 coreaudiod >/dev/null 2>&1 || \
  /usr/bin/logger -t ScarlettMixer "Restart Mac to activate updated Scarlett buses"
exit 0
POST
chmod 755 "$WORK/Scripts/postinstall"
if [[ "$MODE" == install ]]; then
  bash "$BASE/VirtualDevices/build-device.sh" "$KEY" "$TITLE"
  mkdir -p "$WORK/Root/Library/Audio/Plug-Ins/HAL"
  cp -R "$BASE/build/VirtualDevices/$KEY/$KEY.driver" \
    "$WORK/Root/Library/Audio/Plug-Ins/HAL/$KEY.driver"
  pkgbuild --root "$WORK/Root" --scripts "$WORK/Scripts" \
    --identifier "com.calebmau.scarlettmixer.endpoint.$LOWER" \
    --version 0.3.0 --install-location / "$PKG" >/dev/null
else
  {
    printf '#!/bin/bash\nTARGET="/Library/Audio/Plug-Ins/HAL/%s.driver"\nEXPECTED="%s"\n' \
      "$KEY" "$BUNDLE_ID"
    cat <<'PRE'
if [[ -d "$TARGET" ]]; then
  FOUND="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$TARGET/Contents/Info.plist" 2>/dev/null || true)"
  if [[ "$EXPECTED" != "$FOUND" ]]; then
    echo "Refusing to remove a driver we do not own." >&2
    exit 1
  fi
  /bin/rm -rf "$TARGET"
fi
exit 0
PRE
  } > "$WORK/Scripts/preinstall"
  chmod 755 "$WORK/Scripts/preinstall"
  pkgbuild --nopayload --scripts "$WORK/Scripts" \
    --identifier "com.calebmau.scarlettmixer.remove.$LOWER" \
    --version 0.3.0 "$PKG" >/dev/null
fi
echo "DEVICE_PACKAGE_READY=$PKG"
echo "DISPLAY=(Scarlett) $TITLE"
