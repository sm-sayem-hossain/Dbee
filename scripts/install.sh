#!/bin/bash
set -euo pipefail

DMG_URL="https://github.com/sm-sayem-hossain/Dbee/releases/latest/download/Dbee.dmg"
TMP_DIR="$(mktemp -d)"
DMG_PATH="$TMP_DIR/Dbee.dmg"
MOUNT_DIR="$TMP_DIR/mount"

cleanup() {
    if [ -d "$MOUNT_DIR" ]; then
        hdiutil detach "$MOUNT_DIR" -quiet 2>/dev/null || true
    fi
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

echo "Downloading Dbee..."
curl -fL --progress-bar "$DMG_URL" -o "$DMG_PATH"

mkdir -p "$MOUNT_DIR"
echo "Mounting Dbee.dmg..."
hdiutil attach "$DMG_PATH" -mountpoint "$MOUNT_DIR" -nobrowse -quiet

echo "Installing to /Applications/Dbee.app..."
pkill -x Dbee 2>/dev/null || true
sleep 0.3
rm -rf /Applications/Dbee.app
cp -R "$MOUNT_DIR/Dbee.app" /Applications/Dbee.app
xattr -cr /Applications/Dbee.app

echo "Launching Dbee..."
open /Applications/Dbee.app
echo "Done! Dbee is now running in your menu bar."
