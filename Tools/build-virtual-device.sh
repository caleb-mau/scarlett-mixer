#!/bin/bash
set -euo pipefail
# GPL-3.0 driver derived from the upstream BlackHole project.
# The mixer is a separate application and does not link against this driver.
NAME="${1:?Usage: build-virtual-device.sh Name}"
[[ "$NAME" =~ ^[A-Za-z][A-Za-z0-9_-]{0,28}$ ]] || { echo "Invalid device name"; exit 2; }
LOWER="$(printf '%s' "$NAME" | tr '[:upper:]' '[:lower:]')"
BASE="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE="${BLACKHOLE_SOURCE:-$BASE/ThirdParty/BlackHole}"
if [[ ! -f "$SOURCE/BlackHole.xcodeproj/project.pbxproj" ]]; then
    mkdir -p "$(dirname "$SOURCE")"
    git clone --depth 1 https://github.com/ExistentialAudio/BlackHole.git "$SOURCE"
fi
DEST="$BASE/DriverDist/$NAME"
mkdir -p "$DEST"
HEADER="$DEST/driver_config.h"
BUNDLE_ID="com.calebmau.scarlettmixer.driver.$LOWER"
cat > "$HEADER" <<CFG
#define kDriver_Name "$NAME"
#define kDevice_Name "$NAME"
#define kDevice2_Name "${NAME} Mirror"
#define kPlugIn_BundleID "$BUNDLE_ID"
#define kHas_Driver_Name_Format false
#define kNumber_Of_Channels 2
#define kManufacturer_Name "Scarlett Mixer"
#define kSampleRates 44100,48000
CFG
echo "Building $NAME virtual stereo device"
xcodebuild -project "$SOURCE/BlackHole.xcodeproj" -scheme BlackHole \
    -configuration Release -derivedDataPath "$DEST/DerivedData" \
    CODE_SIGNING_ALLOWED=NO "PRODUCT_BUNDLE_IDENTIFIER=$BUNDLE_ID" \
    "OTHER_CFLAGS=\$(inherited) -include $HEADER" build \
    > "$DEST/build.log" 2>&1 || { tail -100 "$DEST/build.log"; exit 1; }
FOUND="$(find "$DEST/DerivedData/Build/Products/Release" -maxdepth 2 -type d -name '*.driver' | head -1)"
[[ -n "$FOUND" ]] || { echo "Built driver bundle not found"; exit 1; }
rm -rf "$DEST/$NAME.driver"
cp -R "$FOUND" "$DEST/$NAME.driver"
codesign --force --deep --sign - "$DEST/$NAME.driver"
codesign --verify --deep "$DEST/$NAME.driver"
echo "BUILT=$DEST/$NAME.driver"
