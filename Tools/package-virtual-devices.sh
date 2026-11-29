#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
NAMES=("$@")
if [[ ${#NAMES[@]} == 0 ]]; then NAMES=(Game Chat Music Browser System Mic); fi
STAGE="$PWD/DriverDist/InstallerRoot"
rm -rf "$STAGE"
mkdir -p "$STAGE/Library/Audio/Plug-Ins/HAL"
for name in "${NAMES[@]}"; do
  if [[ ! -d "DriverDist/$name/$name.driver" || "${REBUILD:-0}" == "1" ]]; then
    bash Tools/build-virtual-device.sh "$name"
  fi
  cp -R "DriverDist/$name/$name.driver" "$STAGE/Library/Audio/Plug-Ins/HAL/$name.driver"
done
mkdir -p "$PWD/build"
SCRIPTS="$PWD/DriverDist/InstallerScripts"
mkdir -p "$SCRIPTS"
cat > "$SCRIPTS/postinstall" <<'POST'
#!/bin/bash
# Core Audio must reload after HAL plugin changes. Audio playback pauses briefly.
/usr/bin/killall -9 coreaudiod >/dev/null 2>&1 || /usr/bin/logger -t ScarlettMixer "Audio daemon restart blocked: reboot macOS to activate virtual devices"
exit 0
POST
chmod 755 "$SCRIPTS/postinstall"
pkgbuild --scripts "$SCRIPTS" --root "$STAGE" \
  --identifier "com.calebmau.scarlettmixer.virtualdevices" \
  --version "0.1.0" --install-location / \
  "$PWD/build/ScarlettMixer-Devices.pkg"
echo "INSTALLER_READY=$PWD/build/ScarlettMixer-Devices.pkg"
