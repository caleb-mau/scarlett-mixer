#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/Scarlett Mixer.app"
PKG="build/Scarlett-Mixer-Setup.pkg"
PLUGIN="build/StreamDeck/com.calebmau.scarlettmixer.streamDeckPlugin"
DMG="build/Scarlett-Mixer-macOS-arm64.dmg"
STAGING="$PWD/build/Scarlett-DMG-Staging"
VERSION=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")

for path in "$APP" "$PKG" "$PLUGIN"; do
  if [[ ! -e "$path" ]]; then
    echo "Missing $path. Build the app, installer, and Stream Deck plugin first." >&2
    exit 2
  fi
done
rm -rf "$STAGING"
mkdir -p "$STAGING"
ditto "$APP" "$STAGING/Scarlett Mixer.app"
cp "$PKG" "$STAGING/1 - Install Scarlett Mixer.pkg"
cp "$PLUGIN" "$STAGING/3 - Scarlett Mixer.streamDeckPlugin"
ln -s /Applications "$STAGING/Applications"

cat > "$STAGING/START HERE.txt" <<EOF
SCARLETT MIXER $VERSION
==================

RECOMMENDED: Open "1 - Install Scarlett Mixer.pkg".

This uses macOS Installer and asks for administrator approval once.
Choose which audio devices to install. Defaults: Game, Chat and Mic.
Music, Browser, System and Sounds are optional.
The installer also offers cleanup of old generic Scarlett Mixer
alpha audio devices. The physical Scarlett USB interface is not removed.

ADVANCED: Drag "Scarlett Mixer.app" to Applications instead if you only
want the application and prefer to set up audio devices separately.
Do not do both installations unless you're updating an existing app.

STREAM DECK: Double-click "3 - Scarlett Mixer.streamDeckPlugin"
after installing Elgato Stream Deck 7.1 or newer, or open the
Scarlett Mixer Settings screen and choose Install Stream Deck Plugin.

A macOS restart may be needed for new audio devices to appear.
Save any active recording before installing audio devices.

This pre-release is Developer ID Application signed but has not yet
been notarized by Apple. Mac Gatekeeper may prompt for approval;
you may need System Settings > Privacy & Security > Open Anyway
for this independently developed app. Do not disable System
Integrity Protection.

Official project source and releases:
https://github.com/caleb-media-studio/mixspan
EOF

# Reproducible compressed read-only DMG. Signing an image does not
# substitute for Apple's separate notarization and stapling process.
hdiutil create -volname "Scarlett Mixer $VERSION" \
  -srcfolder "$STAGING" -fs HFS+ -format UDZO \
  -ov "$DMG" -quiet
hdiutil verify "$DMG" -quiet

SIGN_IDENTITY="$(printenv SCARLETT_CODESIGN_IDENTITY || true)"
if [[ -n "$SIGN_IDENTITY" ]]; then
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
  codesign --verify --verbose=2 "$DMG"
fi

echo "DMG_READY=$PWD/$DMG"
echo "VERSION=$VERSION"
shasum -a 256 "$DMG"
