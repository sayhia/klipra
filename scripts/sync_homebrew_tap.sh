#!/usr/bin/env bash
set -euo pipefail

# Syncs dist/klipra.rb (or a GitHub Release's klipra.rb asset) into sayhia/homebrew-tap/Casks/klipra.rb
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TAP_REPO="${HOMEBREW_TAP_REPO:-sayhia/homebrew-tap}"
TAG="${1:-}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

CASK_SOURCE="$ROOT_DIR/dist/klipra.rb"
if [[ -n "$TAG" ]]; then
  echo "==> Downloading klipra.rb from GitHub Release ${TAG}..."
  gh release download "$TAG" --repo sayhia/klipra --pattern "klipra.rb" --dir "$TMP_DIR"
  CASK_SOURCE="$TMP_DIR/klipra.rb"
fi

if [[ ! -f "$CASK_SOURCE" ]]; then
  echo "Error: $CASK_SOURCE not found. Pass a release tag (e.g. ./scripts/sync_homebrew_tap.sh v1.0.0) or build dist/ first."
  exit 1
fi

VERSION="$(awk -F'"' '/^[[:space:]]*version / {print $2; exit}' "$CASK_SOURCE")"
echo "==> Syncing Klipra ${VERSION:-latest} Cask to ${TAP_REPO}..."

CONTENT_B64="$(base64 < "$CASK_SOURCE" | tr -d '\n')"
EXISTING_SHA="$(gh api "repos/${TAP_REPO}/contents/Casks/klipra.rb" --jq '.sha' 2>/dev/null || true)"

if [[ -n "$EXISTING_SHA" ]]; then
  gh api --method PUT "repos/${TAP_REPO}/contents/Casks/klipra.rb" \
    -f message="klipra ${VERSION:-update}" \
    -f content="$CONTENT_B64" \
    -f sha="$EXISTING_SHA" >/dev/null
else
  gh api --method PUT "repos/${TAP_REPO}/contents/Casks/klipra.rb" \
    -f message="klipra ${VERSION:-initial}" \
    -f content="$CONTENT_B64" >/dev/null
fi

echo "✓ Updated https://github.com/${TAP_REPO}/blob/main/Casks/klipra.rb"
echo "Install with: brew install --cask sayhia/tap/klipra"
