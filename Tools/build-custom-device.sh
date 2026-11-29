#!/bin/bash
set -euo pipefail
# Device install/uninstall packages are constructed in the user's app-support
# directory. The actual OS change is approved separately in macOS Installer.
MODE="${1:?install or uninstall}"
NAME="${2:?Driver name required}"
[[ "$MODE" == install || "$MODE" == uninstall ]] || exit 2
[[ "$NAME" =~ ^[A-Za-z][A-Za-z0-9_-]{0,28}$ ]] || exit 2
LOWER="$(printf '%s' "$NAME" | tr '[:upper:]' '[:lower:]')"
SELF_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$HOME/.cache/scarlett-mixer/device-builder"
SOURCE="$ROOT/ThirdParty/BlackHole"
OUTPUT="$HOME/Library/Application Support/ScarlettMixer/DeviceInstallers"
SCRIPTS="$ROOT/Scripts/$NAME-$MODE"
PKG="$OUTPUT/$NAME-$MODE.pkg"
BUNDLE_ID="com.calebmau.scarlettmixer.driver.$LOWER"
mkdir -p "$OUTPUT" "$SCRIPTS"
cat > "$SCRIPTS/postinstall" <<'POST'
#!/bin/bash
# Reload Core Audio once. This momentarily interrupts existing sound.
/usr/bin/killall -9 coreaudiod >/dev/null 2>&1 || /usr/bin/logger -t ScarlettMixer "Audio daemon restart blocked: reboot macOS to activate virtual devices"
exit 0
POST
chmod 755 "$SCRIPTS/postinstall"
if [[ "$MODE" == install ]]; then
  if [[ ! -f "$SOURCE/BlackHole.xcodeproj/project.pbxproj" ]]; then
    mkdir -p "$SOURCE"
    tar -xzf "$SELF_DIR/../Licenses/BlackHole-source.tar.gz" -C "$SOURCE"
  fi
  mkdir -p "$ROOT/Tools"
  cp "$SELF_DIR/build-virtual-device.sh" "$ROOT/Tools/build-virtual-device.sh"
  BLACKHOLE_SOURCE="$SOURCE" bash "$ROOT/Tools/build-virtual-device.sh" "$NAME"
  STAGE="$ROOT/Stage/$NAME"
  rm -rf "$STAGE"
  mkdir -p "$STAGE/Library/Audio/Plug-Ins/HAL"
  cp -R "$ROOT/DriverDist/$NAME/$NAME.driver" "$STAGE/Library/Audio/Plug-Ins/HAL/$NAME.driver"
  pkgbuild --root "$STAGE" --scripts "$SCRIPTS" \
    --identifier "com.calebmau.scarlettmixer.custom.$LOWER" \
    --version 0.1.0 --install-location / "$PKG"
else
  cat > "$SCRIPTS/preinstall" <<PRE
#!/bin/bash
TARGET="/Library/Audio/Plug-Ins/HAL/$NAME.driver"
if [[ -d "\$TARGET" ]]; then
  FOUND=\$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "\$TARGET/Contents/Info.plist" 2>/dev/null || true)
  if [[ "\$FOUND" != "$BUNDLE_ID" ]]; then
    echo "Refusing to remove foreign driver" >&2
    exit 1
  fi
  rm -rf "\$TARGET"
fi
exit 0
PRE
  chmod 755 "$SCRIPTS/preinstall"
  pkgbuild --nopayload --scripts "$SCRIPTS" \
    --identifier "com.calebmau.scarlettmixer.uninstall.$LOWER" \
    --version 0.1.0 "$PKG"
fi
echo "DEVICE_PACKAGE_READY=$PKG"
