#!/bin/bash
# Signs AetherCast.app with a Developer ID, rebuilds the disk image, and
# notarizes + staples it so it opens on any Mac with a normal double-click.
# Run after ./build_app.sh. Used by the release workflow when signing secrets exist.
#
# Needs: a "Developer ID Application" identity in the keychain and
#   APPLE_ID, APPLE_TEAM_ID, APPLE_APP_PASSWORD (app-specific password)
set -euo pipefail
cd "$(dirname "$0")/.."

APP=AetherCast.app
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
DMG="dist/AetherCast-$VERSION.dmg"
IDENTITY=$(security find-identity -v -p codesigning | grep "Developer ID Application" | head -1 | sed -E 's/.*"(.*)"/\1/')
[ -n "$IDENTITY" ] || { echo "No Developer ID Application identity found"; exit 1; }

echo "=== Signing with $IDENTITY ==="
codesign --force --deep --options runtime --timestamp \
    --entitlements Support/AetherCast.entitlements --sign "$IDENTITY" "$APP"
codesign --verify --strict --verbose=2 "$APP"

echo "=== Rebuilding $DMG ==="
STAGING=$(mktemp -d)
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
rm -f "$DMG"
hdiutil create -volname "AetherCast $VERSION" -srcfolder "$STAGING" -ov -format UDZO "$DMG" > /dev/null
rm -rf "$STAGING"
codesign --force --timestamp --sign "$IDENTITY" "$DMG"

echo "=== Notarizing (this can take a few minutes) ==="
xcrun notarytool submit "$DMG" --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" \
    --password "$APPLE_APP_PASSWORD" --wait
xcrun stapler staple "$DMG"
echo "=== Signed and notarized: $DMG ==="
