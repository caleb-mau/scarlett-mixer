#!/bin/bash
set -euo pipefail
# One authenticated Installer workflow with optional Scarlett audio buses.
# No audio service restart or USB device change is performed by this builder.
BASE="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$BASE/build/Scarlett-Mixer-Setup.pkg"
STAGE="$BASE/build/Installer"
COMPONENTS="$STAGE/Components"
rm -rf "$STAGE"
mkdir -p "$COMPONENTS" "$STAGE/AppRoot/Applications" "$STAGE/LegacyScripts"
[[ -d "$BASE/build/Scarlett Mixer.app" ]] || {
  echo "First run Packaging/build-app.sh" >&2; exit 2;
}
cp -R "$BASE/build/Scarlett Mixer.app" "$STAGE/AppRoot/Applications/Scarlett Mixer.app"
pkgbuild --root "$STAGE/AppRoot" --install-location / \
  --identifier com.calebmau.scarlettmixer.setup.application \
  --version 0.3.3 "$COMPONENTS/application.pkg" >/dev/null

# Remove only the old 0.1.x blackhole-named drivers from Scarlett Mixer.
# Never remove unrelated drivers or the newer '(Scarlett)' named drivers.
cat > "$STAGE/LegacyScripts/postinstall" <<'POST'
#!/bin/bash
set -eu
for key in Game Chat Music Browser System Effects Mic; do
  target="/Library/Audio/Plug-Ins/HAL/$key.driver"
  [ -d "$target" ] || continue
  plist="$target/Contents/Info.plist"
  expected="com.calebmau.scarlettmixer.driver.$(echo "$key" | tr '[:upper:]' '[:lower:]')"
  actual=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$plist" 2>/dev/null || true)
  brand=$(/usr/libexec/PlistBuddy -c 'Print CFBundleName' "$plist" 2>/dev/null || true)
  if [ "$actual" = "$expected" ] && [ "$brand" = "BlackHole" ]; then
    /bin/rm -rf "$target"
    /usr/bin/logger -t ScarlettMixer "Removed verified old driver: $key"
  fi
done
exit 0
POST
chmod 755 "$STAGE/LegacyScripts/postinstall"
pkgbuild --nopayload --scripts "$STAGE/LegacyScripts" \
  --identifier com.calebmau.scarlettmixer.setup.legacy \
  --version 0.3.3 "$COMPONENTS/legacy.pkg" >/dev/null

for name in Game Chat Mic Music Browser System Sounds; do
  bash "$BASE/VirtualDevices/build-device.sh" "$name" > "$STAGE/build-$name.log"
  mkdir -p "$STAGE/Root-$name/Library/Audio/Plug-Ins/HAL"
  cp -R "$BASE/build/VirtualDevices/$name/$name.driver" \
    "$STAGE/Root-$name/Library/Audio/Plug-Ins/HAL/$name.driver"
  lower="$(echo "$name" | tr '[:upper:]' '[:lower:]')"
  pkgbuild --root "$STAGE/Root-$name" --install-location / \
    --identifier "com.calebmau.scarlettmixer.setup.bus.$lower" \
    --version 0.3.3 "$COMPONENTS/bus-$lower.pkg" >/dev/null
done

python3 - "$STAGE/distribution.xml" <<'PY'
from pathlib import Path
from xml.sax.saxutils import escape
import sys
p=Path(sys.argv[1])
items=[
    ("game","Game",True), ("chat","Chat",True), ("mic","Mic",True),
    ("music","Music",False), ("browser","Browser",False),
    ("system","System",False), ("sounds","Sounds",False)
]
lines=[
'<?xml version="1.0" encoding="utf-8"?>',
'<installer-gui-script minSpecVersion="2">',
'<title>Scarlett Mixer</title>',
'<options customize="always" require-scripts="true" hostArchitectures="arm64"/>',
'<domains enable_anywhere="false" enable_currentUserHome="false" enable_localSystem="true"/>',
'<choices-outline>',
'<line choice="application"/><line choice="removelegacy"/>'
]
for key,_,_ in items: lines.append('<line choice="bus-'+key+'"/>')
lines += [
'</choices-outline>',
'<choice id="application" title="Scarlett Mixer Application" start_selected="true" start_enabled="false" description="Native Scarlett hardware controller, mixer, routing and Stream Deck plugin."><pkg-ref id="com.calebmau.scarlettmixer.setup.application"/></choice>',
'<choice id="removelegacy" title="Remove obsolete Scarlett Mixer alpha drivers" start_selected="true" description="Clean up old generic Game, Chat, Music, Browser, System, Effects and Mic drivers only when their original identity is verified."><pkg-ref id="com.calebmau.scarlettmixer.setup.legacy"/></choice>'
]
for key,label,default in items:
  selected="true" if default else "false"
  desc=escape("Make (Scarlett) "+label+" selectable in other apps, including OBS.")
  lines.append('<choice id="bus-'+key+'" title="(Scarlett) '+label+'" start_selected="'+selected+'" description="'+desc+'"><pkg-ref id="com.calebmau.scarlettmixer.setup.bus.'+key+'"/></choice>')
lines += [
'<pkg-ref id="com.calebmau.scarlettmixer.setup.application" version="0.3.3">application.pkg</pkg-ref>',
'<pkg-ref id="com.calebmau.scarlettmixer.setup.legacy" version="0.3.3">legacy.pkg</pkg-ref>'
]
for key,_,_ in items:
  lines.append('<pkg-ref id="com.calebmau.scarlettmixer.setup.bus.'+key+'" version="0.3.3">bus-'+key+'.pkg</pkg-ref>')
lines.append('</installer-gui-script>')
p.write_text('\n'.join(lines)+'\n')
PY
INSTALLER_IDENTITY="$(printenv SCARLETT_INSTALLER_IDENTITY || true)"
if [[ -n "$INSTALLER_IDENTITY" ]]; then
  productbuild --distribution "$STAGE/distribution.xml" \
    --package-path "$COMPONENTS" --sign "$INSTALLER_IDENTITY" "$OUT" >/dev/null
else
  productbuild --distribution "$STAGE/distribution.xml" \
    --package-path "$COMPONENTS" "$OUT" >/dev/null
fi
# Also offer the same optional buses as a standalone manager from within
# the app. This does NOT include the app or require a developer toolchain.
python3 - "$STAGE/distribution.xml" "$STAGE/buses-distribution.xml" <<'PYCHOICES'
from pathlib import Path
import sys
s=Path(sys.argv[1]).read_text()
s=s.replace('<line choice="application"/>','')
s='\n'.join(line for line in s.splitlines()
   if not line.startswith('<choice id="application"')
   and not line.startswith('<pkg-ref id="com.calebmau.scarlettmixer.setup.application"'))
Path(sys.argv[2]).write_text(s+'\n')
PYCHOICES
if [[ -n "$INSTALLER_IDENTITY" ]]; then
  productbuild --distribution "$STAGE/buses-distribution.xml" \
    --package-path "$COMPONENTS" --sign "$INSTALLER_IDENTITY" \
    "$BASE/build/Scarlett-Buses-Choices.pkg" >/dev/null
else
  productbuild --distribution "$STAGE/buses-distribution.xml" \
    --package-path "$COMPONENTS" "$BASE/build/Scarlett-Buses-Choices.pkg" >/dev/null
fi
echo "BUSES_CHOICES_READY=$BASE/build/Scarlett-Buses-Choices.pkg"
echo "SETUP_READY=$OUT"
