#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

echo "Building Dbee (release)..."
swift build -c release

APP_DIR="$ROOT_DIR/build/Dbee.app"
ICONSET_DIR="$ROOT_DIR/build/AppIcon.iconset"
ICNS_FILE="$ROOT_DIR/build/AppIcon.icns"

rm -rf "$APP_DIR" "$ICONSET_DIR" "$ICNS_FILE"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

echo "Generating AppIcon.icns..."
swift "$ROOT_DIR/scripts/generate_icon.swift" "$ICONSET_DIR"
iconutil -c icns "$ICONSET_DIR" -o "$ICNS_FILE"
rm -rf "$ICONSET_DIR"

cp "$ROOT_DIR/.build/release/Dbee" "$APP_DIR/Contents/MacOS/Dbee"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
cp "$ICNS_FILE" "$APP_DIR/Contents/Resources/AppIcon.icns"

codesign --force --deep --sign - "$APP_DIR"

echo "Built: $APP_DIR"
