#!/usr/bin/env bash
# Download latest (or pinned) OpenCode Linux x64 binary repo-locally into data/opencode-bin/
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VER="${1:-latest}"
DST_DIR="$REPO_DIR/data/opencode-bin"
TMP_DIR="$REPO_DIR/data/opencode-bin.tmp"

if [ "$VER" = "latest" ]; then
  URL="https://github.com/anomalyco/opencode/releases/latest/download/opencode-linux-x64.tar.gz"
else
  URL="https://github.com/anomalyco/opencode/releases/download/${VER}/opencode-linux-x64.tar.gz"
fi

rm -rf "$TMP_DIR"
mkdir -p "$TMP_DIR"
echo "Downloading OpenCode ($VER) into $DST_DIR ..."
curl -fL "$URL" | tar -xzf - -C "$TMP_DIR"

BIN_PATH="$(find "$TMP_DIR" -maxdepth 3 -type f -name opencode | head -n 1)"
[ -n "$BIN_PATH" ] || { echo "opencode binary not found in archive" >&2; exit 1; }
chmod +x "$BIN_PATH"

rm -rf "$DST_DIR"
mkdir -p "$DST_DIR"
mv "$BIN_PATH" "$DST_DIR/opencode"
rm -rf "$TMP_DIR"

echo "Installed: $("$DST_DIR/opencode" --version)"
