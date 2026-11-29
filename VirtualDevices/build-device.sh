#!/bin/bash
set -euo pipefail
KEY="$1"
TITLE="$KEY"
if [[ "$#" -ge 2 ]]; then TITLE="$2"; fi
if [[ ! "$TITLE" =~ ^[A-Za-z][A-Za-z0-9_\ -]{0,39}$ ]]; then
 echo "Bus title contains unsupported characters." >&2
 exit 2
fi
if [[ ! "$KEY" =~ ^[A-Za-z][A-Za-z0-9_-]{0,27}$ ]]; then
 echo "Use letters, numbers, hyphens, or underscores in bus names." >&2
 exit 2
fi
ID="$(printf '%s' "$KEY" | tr '[:upper:]' '[:lower:]')"
BASE="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE="$BASE/ThirdParty/BlackHole"
if [[ ! -f "$SOURCE/BlackHole.xcodeproj/project.pbxproj" ]]; then
  # Retained GPL source archive also supports fresh CI checkouts.
  ARCHIVE="$BASE/Licenses/BlackHole-source.tar.gz"
  [[ -f "$ARCHIVE" ]] || { echo "Missing retained GPL driver source archive" >&2; exit 3; }
  SOURCE="$BASE/build/ScarlettDriverSource/BlackHole"
  if [[ ! -f "$SOURCE/BlackHole.xcodeproj/project.pbxproj" ]]; then
    mkdir -p "$BASE/build/ScarlettDriverSource"
    tar -xzf "$ARCHIVE" -C "$BASE/build/ScarlettDriverSource"
  fi
fi
[[ -f "$SOURCE/BlackHole.xcodeproj/project.pbxproj" ]] || exit 3
DEST="$BASE/build/VirtualDevices/$KEY"
mkdir -p "$DEST"
DISPLAY="(Scarlett) $TITLE"
BUNDLE="com.calebmau.scarlettmixer.driver.$ID"
cat > "$DEST/config.h" <<CFG
#define kDriver_Name "$DISPLAY"
#define kDevice_Name "$DISPLAY"
#define kDevice2_Name "$DISPLAY Mirror"
#define kPlugIn_BundleID "$BUNDLE"
#define kHas_Driver_Name_Format false
#define kNumber_Of_Channels 2
#define kManufacturer_Name "Scarlett Mixer"
#define kSampleRates 44100,48000,88200,96000
CFG
xcodebuild -quiet -project "$SOURCE/BlackHole.xcodeproj" -scheme BlackHole \
  -configuration Release -derivedDataPath "$DEST/Derived" \
  CODE_SIGNING_ALLOWED=NO "PRODUCT_BUNDLE_IDENTIFIER=$BUNDLE" \
  "PRODUCT_NAME=ScarlettAudioBus" \
  "OTHER_CFLAGS=\$(inherited) -include $DEST/config.h" build \
  > "$DEST/build.log" 2>&1 || { tail -60 "$DEST/build.log" >&2; exit 4; }
FOUND="$(find "$DEST/Derived/Build/Products/Release" -maxdepth 2 -type d -name '*.driver' | head -1)"
[[ -n "$FOUND" ]] || exit 5
rm -rf "$DEST/$KEY.driver"
cp -R "$FOUND" "$DEST/$KEY.driver"
# Upstream GPL license explicitly disallows reuse of its product branding.
# The audio plugin is independently named and the upstream icon is removed.
rm -f "$DEST/$KEY.driver/Contents/Resources/BlackHole.icns"
python3 - "$DEST/$KEY.driver/Contents/Info.plist" "$BUNDLE" <<'PYPLIST'
from pathlib import Path
import plistlib,sys,uuid
path=Path(sys.argv[1])
data=plistlib.loads(path.read_bytes())
old=list(data['CFPlugInFactories'])[0]
new=str(uuid.uuid5(uuid.NAMESPACE_URL,sys.argv[2]))
factory=data['CFPlugInFactories'][old]
data['CFPlugInFactories']={new:factory}
for t in data['CFPlugInTypes']:
    data['CFPlugInTypes'][t]=[new if item==old else item
                             for item in data['CFPlugInTypes'][t]]
data['CFBundleName']='ScarlettAudioBus'
path.write_bytes(plistlib.dumps(data,fmt=plistlib.FMT_XML))
PYPLIST
SIGN_IDENTITY="$(printenv SCARLETT_CODESIGN_IDENTITY || true)"
if [[ -n "$SIGN_IDENTITY" ]]; then
  codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" "$DEST/$KEY.driver"
else
  codesign --force --sign - "$DEST/$KEY.driver"
fi
codesign --verify --deep "$DEST/$KEY.driver"
echo "DISPLAY=$DISPLAY"
echo "DRIVER=$DEST/$KEY.driver"
echo "BUNDLE_ID=$BUNDLE"
