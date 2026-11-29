#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product ScarlettMixer
bash USBControl/build-probe.sh
bash Bridge/build.sh
BIN="$(swift build -c release --show-bin-path)/ScarlettMixer"
APP="$PWD/build/Scarlett Mixer.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Licenses" \
         "$APP/Contents/Helpers" "$APP/Contents/Frameworks"
cp "$BIN" "$APP/Contents/MacOS/ScarlettMixer"
cp Packaging/Info.plist "$APP/Contents/Info.plist"
cp Packaging/Resources/ScarlettMixer.icns "$APP/Contents/Resources/ScarlettMixer.icns"
cp LICENSE-ROUTING-CORE "$APP/Contents/Resources/Licenses/SoundRouter-MIT.txt"
cp Licenses/libusb-LGPL-2.1.txt "$APP/Contents/Resources/Licenses/libusb-LGPL-2.1.txt"
cp build/scarlett2_probe "$APP/Contents/Helpers/scarlett2_probe"
cp build/scarlett-bridge "$APP/Contents/Helpers/scarlett-bridge"
cp Licenses/BlackHole-GPL3-LICENSE.txt "$APP/Contents/Resources/Licenses/BlackHole-GPL3.txt"
BUS_CHOICES="$PWD/build/Scarlett-Buses-Choices.pkg"
if [[ -f "$BUS_CHOICES" ]]; then
  cp "$BUS_CHOICES" "$APP/Contents/Resources/Scarlett-Buses-Choices.pkg"
fi
STREAMDECK_PLUGIN="$PWD/build/StreamDeck/com.calebmau.scarlettmixer.streamDeckPlugin"
if [[ -f "$STREAMDECK_PLUGIN" ]]; then
  cp "$STREAMDECK_PLUGIN" "$APP/Contents/Resources/Scarlett-Mixer.streamDeckPlugin"
fi
TOOLS_STAGE="$PWD/build/DeviceToolsStage"
rm -rf "$TOOLS_STAGE"
mkdir -p "$TOOLS_STAGE/ThirdParty"
cp -R VirtualDevices "$TOOLS_STAGE/VirtualDevices"
tar -xzf Licenses/BlackHole-source.tar.gz -C "$TOOLS_STAGE/ThirdParty"
tar -czf "$APP/Contents/Resources/ScarlettDeviceTools.tar.gz" \
    -C "$TOOLS_STAGE" VirtualDevices ThirdParty

LIBUSB_PATH="$(pkg-config --variable=libdir libusb-1.0)/libusb-1.0.0.dylib"
test -f "$LIBUSB_PATH"
cp "$LIBUSB_PATH" "$APP/Contents/Frameworks/libusb-1.0.dylib"
ORIGINAL_LOAD="$(otool -L "$APP/Contents/Helpers/scarlett2_probe" | awk '/libusb-1.0/ {print $1; exit}')"
test -n "$ORIGINAL_LOAD"
install_name_tool -change "$ORIGINAL_LOAD" \
    "@executable_path/../Frameworks/libusb-1.0.dylib" \
    "$APP/Contents/Helpers/scarlett2_probe"
# In CI, ad-hoc sign. For the published app, sign all nested components
# and the app with Developer ID, hardened runtime, and an Apple timestamp.
SIGN_IDENTITY="$(printenv SCARLETT_CODESIGN_IDENTITY || true)"
sign_one() {
  if [[ -n "$SIGN_IDENTITY" ]]; then
    codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" "$1"
  else
    codesign --force --sign - "$1"
  fi
}
sign_one "$APP/Contents/Frameworks/libusb-1.0.dylib"
sign_one "$APP/Contents/Helpers/scarlett2_probe"
sign_one "$APP/Contents/Helpers/scarlett-bridge"
printf 'APPL????' > "$APP/Contents/PkgInfo"
sign_one "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "build/Scarlett-Mixer-macOS-arm64.zip"
echo "APP_READY=$APP"
echo "ZIP_READY=$PWD/build/Scarlett-Mixer-macOS-arm64.zip"
