#!/bin/bash
# Nocturne installer — downloads the prebuilt app and launches it.
# No Xcode, no compiler, no account needed. Just run:
#   curl -fsSL https://raw.githubusercontent.com/builtwithjohan/nocturne/main/install.sh | bash
set -euo pipefail

REPO="builtwithjohan/nocturne"
URL="https://github.com/$REPO/releases/latest/download/Nocturne.zip"

echo "Downloading Nocturne…"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
curl -fL# "$URL" -o "$TMP/Nocturne.zip"

# Install into /Applications if writable, otherwise into ~/Applications.
DEST="/Applications"
if ! ( touch "$DEST/.nocturne_write_test" ) 2>/dev/null; then
  DEST="$HOME/Applications"; mkdir -p "$DEST"
else
  rm -f "$DEST/.nocturne_write_test"
fi

echo "Installing to $DEST …"
rm -rf "$DEST/Nocturne.app"
ditto -x -k "$TMP/Nocturne.zip" "$DEST"
# Remove the "downloaded from the internet" flag so macOS opens it without fuss.
xattr -dr com.apple.quarantine "$DEST/Nocturne.app" 2>/dev/null || true

echo "Launching…"
open "$DEST/Nocturne.app"
echo ""
echo "✓ Nocturne is running — look for the ♪ icon in your menu bar (top-right)."
echo "  Play a song in Spotify or Apple Music, then click OK when macOS asks"
echo "  to let Nocturne read what's playing."
