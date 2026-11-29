# Scarlett Mixer macOS release packaging

The recommended distribution is Scarlett-Mixer-macOS-arm64.dmg.

Opening it reveals:
1. A recommended macOS Installer package for installing Scarlett Mixer and the selected Core Audio buses. The installer defaults to Game, Chat, and Mic, and offers optional Music, Browser, System, and Sounds buses.
2. The application itself, for users who prefer dragging it to Applications without system audio-driver installation.
3. The native Elgato Stream Deck plugin.
4. A link to Applications and a setup guide.

The physical Scarlett USB audio device is never disabled. The installer may offer to remove legacy Scarlett Mixer alpha-created devices after verifying their exact identities. It never removes unrelated drivers.

Additional files include the standalone customizable installer, app-only ZIP, built-in device installer, separate Stream Deck plugin and a SHA-256 checksums manifest.

## Build

macOS and Xcode are required. The release workflow can be reproduced with a single command:

    bash Packaging/build-release.sh

The app, USB helper, bridge, libusb dylib, and HAL drivers may be signed with the Developer ID Application certificate by supplying the SCARLETT_CODESIGN_IDENTITY environment variable.

The .pkg installer requires a separate Developer ID Installer certificate to sign. Supply SCARLETT_INSTALLER_IDENTITY only if this certificate exists. Without this certificate, the installer is generated but not signed.

Apple notarization is independent from code signing. The Developer ID Application signature on the v0.3.3 DMG has been validated and timestamped, but Apple notarization has not yet been performed.

If an Apple notarytool keychain profile becomes available, set SCARLETT_NOTARY_KEYCHAIN_PROFILE and run:

    bash Packaging/notarize-release.sh

This submits the DMG to Apple, then staples and validates Apple's ticket if Apple accepts it.

## Validation

Test the image by mounting it read-only with hdiutil and verifying the internal application signature using codesign. Inspect Installer choice defaults with installer -showChoicesXML. Verify the plugin with the Elgato Stream Deck validator, and test hardware connectivity using the existing native USB client.

Do not install or restart macOS audio drivers during a packaging-only build. System driver installation interrupts audio sessions and requires the user's administrator authorization.

The application icon is generated from original native macOS vector artwork with Packaging/generate-icon.swift. The driver source remains available under its GPL license.
