#!/bin/bash
# Installs AetherCast from a disk image and opens it, as a church would. Used by CI.
#   ./Support/check_app.sh dist/AetherCast-Studio-1.3.0-macOS-AppleSilicon.dmg
set -euo pipefail
DMG="$1"
WORK=$(mktemp -d)
hdiutil attach "$DMG" -nobrowse -readonly -mountpoint "$WORK/dmg" >/dev/null
ditto "$WORK/dmg/AetherCast.app" "$WORK/AetherCast.app"
hdiutil detach "$WORK/dmg" >/dev/null
APP="$WORK/AetherCast.app"

codesign --verify --deep --strict "$APP"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
case "$DMG" in *"-$VERSION-"*) ;; *) echo "The disk image is $DMG but the app inside says $VERSION"; exit 1 ;; esac

open -n "$APP"
trap 'pkill -f "$APP/Contents/MacOS" || true' EXIT
# A window at least as big as the desk, still there after a while.
cat > "$WORK/windows.swift" <<'SWIFT'
import CoreGraphics
let pid = Int32(CommandLine.arguments[1])!
let all = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
let big = all.filter {
    let b = $0[kCGWindowBounds as String] as? [String: Double] ?? [:]
    return $0[kCGWindowOwnerPID as String] as? Int32 == pid && (b["Width"] ?? 0) >= 800 && (b["Height"] ?? 0) >= 500
}
print(big.count)
SWIFT
PID=""
SEEN=0
for _ in $(seq 1 30); do
    sleep 2
    PID=$(pgrep -f "$APP/Contents/MacOS" | head -1 || true)
    [ -n "$PID" ] || continue
    SEEN=$(swift "$WORK/windows.swift" "$PID")
    [ "$SEEN" -gt 0 ] && break
done
[ -n "$PID" ] || { echo "AetherCast didn't start"; exit 1; }
[ "$SEEN" -gt 0 ] || { echo "AetherCast started but showed no window"; exit 1; }
sleep 20
kill -0 "$PID" 2>/dev/null || { echo "AetherCast closed by itself"; exit 1; }
[ -z "${CI:-}" ] || screencapture -x opened-mac.png || true
echo "AetherCast $VERSION installs, opens and stays open."
