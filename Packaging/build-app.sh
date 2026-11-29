#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product ScarlettMixer
BIN="$(swift build -c release --show-bin-path)/ScarlettMixer"
APP="$PWD/build/Scarlett Mixer.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Licenses"
cp "$BIN" "$APP/Contents/MacOS/ScarlettMixer"
cp Packaging/Info.plist "$APP/Contents/Info.plist"
cp LICENSE-ROUTING-CORE "$APP/Contents/Resources/Licenses/SoundRouter-MIT.txt"
printf 'APPL????' > "$APP/Contents/PkgInfo"
codesign --force --sign "-" "$APP"
codesign --verify --strict --verbose=2 "$APP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "build/Scarlett-Mixer-macOS-arm64.zip"
echo "APP_READY=$APP"
echo "ZIP_READY=$PWD/build/Scarlett-Mixer-macOS-arm64.zip"
