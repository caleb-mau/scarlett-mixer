#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
echo "Building native Stream Deck plugin..."
(
  cd StreamDeck
  npm ci
  npm test
  npm run typecheck
  npm run build
  npm run validate
  npm run pack -- --force -o ../build/StreamDeck
)
echo "Building Scarlett Mixer macOS app..."
bash Packaging/build-app.sh
echo "Building selectable bus installers..."
bash Packaging/build-installer.sh
echo "Bundling current bus choices in app..."
bash Packaging/build-app.sh
echo "Rebuilding installer with final app..."
bash Packaging/build-installer.sh
echo "Creating and verifying Scarlett Mixer DMG..."
bash Packaging/build-dmg.sh
echo "Generating SHA-256 checksums..."
(
  cd build
  shasum -a 256 \
    Scarlett-Mixer-macOS-arm64.dmg \
    Scarlett-Mixer-Setup.pkg \
    Scarlett-Buses-Choices.pkg \
    Scarlett-Mixer-macOS-arm64.zip \
    StreamDeck/com.calebmau.scarlettmixer.streamDeckPlugin \
    > RELEASE-CHECKSUMS.txt
)
echo "Release artifacts:"
ls -lh build/Scarlett-Mixer-macOS-arm64.dmg \
  build/Scarlett-Mixer-Setup.pkg \
  build/Scarlett-Buses-Choices.pkg \
  build/Scarlett-Mixer-macOS-arm64.zip \
  build/StreamDeck/com.calebmau.scarlettmixer.streamDeckPlugin \
  build/RELEASE-CHECKSUMS.txt
