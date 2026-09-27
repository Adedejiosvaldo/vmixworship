#!/bin/bash
set -e

echo "=== Building AetherCast Studio (vMix + EasyWorship Unified) ==="
swift build -c release

echo "=== Packaging AetherCast.app ==="
mkdir -p AetherCast.app/Contents/MacOS AetherCast.app/Contents/Resources
cp .build/release/AetherCast AetherCast.app/Contents/MacOS/AetherCast
chmod +x AetherCast.app/Contents/MacOS/AetherCast

if [ -f "Sources/AetherCast/Resources/bible.sqlite" ]; then
    cp Sources/AetherCast/Resources/bible.sqlite AetherCast.app/Contents/Resources/bible.sqlite
fi

codesign --force --deep --sign - AetherCast.app

echo "=== Build Complete! You can open AetherCast.app or run: open AetherCast.app ==="
