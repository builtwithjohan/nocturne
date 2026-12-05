#!/bin/bash
# Builds Nocturne.app from the Swift package (no Xcode required) and ad-hoc signs it.
# Usage: ./build.sh [debug|release]   (default: release)
set -euo pipefail
cd "$(dirname "$0")"

CONFIG="${1:-release}"
APP="Nocturne.app"

# Build a universal binary so the app runs on both Apple Silicon and Intel Macs.
echo "→ swift build -c $CONFIG (universal: arm64 + x86_64)"
swift build -c "$CONFIG" --arch arm64 --arch x86_64

case "$CONFIG" in
  debug) PROD=Debug ;;
  *)     PROD=Release ;;
esac
BIN=".build/apple/Products/$PROD/Nocturne"
[ -f "$BIN" ] || BIN=".build/$CONFIG/Nocturne"   # fallback (single-arch layout)
[ -f "$BIN" ] || { echo "build failed: Nocturne binary missing"; exit 1; }

echo "→ assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Nocturne"
cp Resources/Info.plist "$APP/Contents/Info.plist"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"

echo "→ codesign (ad-hoc)"
codesign --force --sign - --identifier xyz.nocturne.lyrics "$APP" >/dev/null 2>&1 || \
  codesign --force --sign - "$APP"

echo "✓ Built $APP"
echo "  Run with:  open ./$APP     (or: ./$APP/Contents/MacOS/Nocturne for console logs)"
