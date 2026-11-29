#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
PROFILE="$(printenv SCARLETT_NOTARY_KEYCHAIN_PROFILE || true)"
if [[ -z "$PROFILE" ]]; then
  echo "Set SCARLETT_NOTARY_KEYCHAIN_PROFILE to an existing Apple notarytool keychain profile." >&2
  echo "Notarization has not been performed." >&2
  exit 2
fi
DMG="$PWD/build/Scarlett-Mixer-macOS-arm64.dmg"
[[ -f "$DMG" ]] || { echo "Build the DMG first." >&2; exit 3; }
xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"
echo "NOTARIZED_DMG_READY=$DMG"
