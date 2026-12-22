#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

"$ROOT_DIR/scripts/build_app.sh"

APP_DIR="$ROOT_DIR/build/Dbee.app"
STAGE_DIR="$ROOT_DIR/build/dmg_stage"
DMG_PATH="$ROOT_DIR/build/Dbee.dmg"

rm -rf "$STAGE_DIR" "$DMG_PATH"
mkdir -p "$STAGE_DIR"

cp -R "$APP_DIR" "$STAGE_DIR/Dbee.app"
ln -s /Applications "$STAGE_DIR/Applications"

echo "Creating Dbee.dmg..."
hdiutil create \
    -volname "Dbee" \
    -srcfolder "$STAGE_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH"

rm -rf "$STAGE_DIR"
echo "Created: $DMG_PATH"
