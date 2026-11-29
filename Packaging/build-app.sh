#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash Bridge/build.sh
swift build -c release --product ScarlettMixer
BIN="$(swift build -c release --show-bin-path)/ScarlettMixer"
APP="$PWD/build/Scarlett Mixer.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ScarlettMixer"
cp build/scarlett-bridge "$APP/Contents/MacOS/scarlett-bridge"
cp Packaging/Info.plist "$APP/Contents/Info.plist"
if [[ -f build/ScarlettMixer-Devices.pkg ]]; then
  cp build/ScarlettMixer-Devices.pkg "$APP/Contents/Resources/ScarlettMixer-Devices.pkg"
fi
mkdir -p "$APP/Contents/Resources/Licenses"
cp LICENSE-ROUTING-CORE "$APP/Contents/Resources/Licenses/SoundRouter-MIT.txt"
cp ThirdParty/BlackHole/LICENSE "$APP/Contents/Resources/Licenses/BlackHole-GPL-3.0.txt" || true
git -C ThirdParty/BlackHole archive --format=tar HEAD | gzip > "$APP/Contents/Resources/Licenses/BlackHole-source.tar.gz"
cp Tools/build-virtual-device.sh "$APP/Contents/Resources/Licenses/driver-build-script.sh"
mkdir -p "$APP/Contents/Resources/DeviceTools"
cp Tools/build-custom-device.sh "$APP/Contents/Resources/DeviceTools/build-custom-device.sh"
cp Tools/build-virtual-device.sh "$APP/Contents/Resources/DeviceTools/build-virtual-device.sh"
printf 'APPL????' > "$APP/Contents/PkgInfo"
codesign --force --deep --sign "-" "$APP"
codesign --verify --deep "$APP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "build/Scarlett-Mixer-macOS-arm64.zip"
echo "APP_READY=$APP"
echo "ZIP_READY=$PWD/build/Scarlett-Mixer-macOS-arm64.zip"
