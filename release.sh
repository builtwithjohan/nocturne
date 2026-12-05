#!/bin/bash
# One-shot publish: build the universal app, zip it, create/refresh the GitHub
# repo and release so friends can install with the curl one-liner.
# Run this yourself in Terminal:  ./release.sh
set -euo pipefail
cd "$(dirname "$0")"

REPO="builtwithjohan/nocturne"
TAG="v1.0"

echo "→ Building universal Nocturne.app"
./build.sh

echo "→ Zipping Nocturne.app"
rm -f Nocturne.zip
ditto -c -k --keepParent Nocturne.app Nocturne.zip

echo "→ Ensuring repo + push"
if git remote get-url origin >/dev/null 2>&1; then
  git push -u origin main
elif gh repo view "$REPO" >/dev/null 2>&1; then
  git remote add origin "https://github.com/$REPO.git"
  git push -u origin main
else
  gh repo create "$REPO" --public --source=. --remote=origin --push \
    --description "Word-by-word synced lyrics overlay for macOS (Spotify / Apple Music), powered by open LRCLIB data. An open-source take on Verci."
fi

echo "→ Publishing release $TAG with the prebuilt app"
if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
  gh release upload "$TAG" Nocturne.zip --repo "$REPO" --clobber
else
  gh release create "$TAG" Nocturne.zip --repo "$REPO" \
    --title "Nocturne $TAG" \
    --notes "Prebuilt universal app (Apple Silicon + Intel). Install with:

    curl -fsSL https://raw.githubusercontent.com/$REPO/main/install.sh | bash"
fi

echo ""
echo "✓ Done. Share this one line with your friend:"
echo "  curl -fsSL https://raw.githubusercontent.com/$REPO/main/install.sh | bash"
