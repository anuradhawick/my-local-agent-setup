#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_DIR"

echo "==> 1. Checking prerequisites"
for cmd in node npm ollama; do
  command -v "$cmd" >/dev/null || { echo "Missing required command: $cmd" >&2; exit 1; }
done

echo "==> 2. Installing repo-local Node tools (Pi, CodeGraph, ECC, MCP servers)"
npm install --no-audit --no-fund

echo "==> 3. Creating .env if missing"
if [ ! -f "$REPO_DIR/.env" ]; then
  cp "$REPO_DIR/.env.example" "$REPO_DIR/.env"
  echo "Created .env from .env.example"
fi

echo "==> 4. Installing affaan-m/ecc (core profile) into config/opencode"
OPENCODE_CFG="$REPO_DIR/config/opencode/opencode.json"
BACKUP_CFG="$(mktemp)"
cp "$OPENCODE_CFG" "$BACKUP_CFG"

OPENCODE_CONFIG_DIR="$REPO_DIR/config/opencode" \
  "$REPO_DIR/node_modules/.bin/ecc-install" \
  --target opencode \
  --profile core \
  --no-hooks

# Keep our local Ollama + MCP opencode.json intact and copy shared AGENTS.md
cp "$BACKUP_CFG" "$OPENCODE_CFG"
rm -f "$BACKUP_CFG"
cp "$REPO_DIR/config/pi/AGENTS.md" "$REPO_DIR/config/opencode/AGENTS.md"

echo "==> 5. Setting executable permissions"
chmod +x "$REPO_DIR"/bin/* "$REPO_DIR"/scripts/*.sh

echo "==> 6. Verifying Pi MCP configuration"
PATH="$REPO_DIR/node_modules/.bin:$PATH" \
  PI_CODING_AGENT_DIR="$REPO_DIR/config/pi" \
  "$REPO_DIR/node_modules/.bin/pi" --agent-dir "$REPO_DIR/config/pi" mcp list

echo ""
echo "Setup complete! Next steps:"
echo "  just models              # Start Ollama and pull qwen3.8:27b + qwen3.6:35b"
echo "  just index <path>        # Build CodeGraph index for a repo"
echo "  just pi <path>           # Launch Pi coding agent"
echo "  just opencode <path>     # Launch OpenCode"
