#!/bin/bash
# Builds AetherCast.app (with icon) and a drag-to-Applications disk image in dist/.
set -euo pipefail
cd "$(dirname "$0")"

APP=AetherCast.app
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Support/Info.plist)

echo "=== Building AetherCast $VERSION (release) ==="
swift build -c release

echo "=== Packaging $APP ==="
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/AetherCast "$APP/Contents/MacOS/AetherCast"
cp Support/Info.plist "$APP/Contents/Info.plist"
cp Sources/AetherCast/Resources/bible.sqlite "$APP/Contents/Resources/bible.sqlite"
cp Sources/AetherCast/Resources/remote.html "$APP/Contents/Resources/remote.html"

# App icon: draw at 1024 px, then scale to every size macOS wants.
ICONSET=$(mktemp -d)/AppIcon.iconset
mkdir -p "$ICONSET"
swift Support/make_icon.swift "$ICONSET/icon_512x512@2x.png" > /dev/null
for size in 16 32 128 256 512; do
    sips -z $size $size "$ICONSET/icon_512x512@2x.png" --out "$ICONSET/icon_${size}x${size}.png" > /dev/null
    double=$((size * 2))
    [ $double -le 1024 ] && [ $size -ne 512 ] && \
        sips -z $double $double "$ICONSET/icon_512x512@2x.png" --out "$ICONSET/icon_${size}x${size}@2x.png" > /dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# Ad-hoc signature: runs on this Mac. Other Macs: right-click → Open the first time,
# or sign with a Developer ID for normal double-click opening.
codesign --force --deep --sign - "$APP"

echo "=== Creating disk image ==="
mkdir -p dist
STAGING=$(mktemp -d)
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
rm -f "dist/AetherCast-$VERSION.dmg"
hdiutil create -volname "AetherCast $VERSION" -srcfolder "$STAGING" -ov -format UDZO \
    "dist/AetherCast-$VERSION.dmg" > /dev/null
rm -rf "$STAGING"

echo "=== Done ==="
echo "Run now:      open $APP"
echo "Install:      open dist/AetherCast-$VERSION.dmg  (drag AetherCast to Applications)"
