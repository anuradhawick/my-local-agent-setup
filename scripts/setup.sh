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

if [ ! -x "$REPO_DIR/data/opencode-bin/opencode" ]; then
  echo "==> 2b. Installing repo-local OpenCode binary"
  "$REPO_DIR/scripts/install-opencode.sh"
fi

echo "==> 3. Creating .env if missing"
if [ ! -f "$REPO_DIR/.env" ]; then
  cp "$REPO_DIR/.env.example" "$REPO_DIR/.env"
  echo "Created .env from .env.example"
fi

echo "==> 4. Installing affaan-m/ecc (core profile) into config/opencode"
OPENCODE_CONFIG_DIR="$REPO_DIR/config/opencode" \
  "$REPO_DIR/node_modules/.bin/ecc-install" \
  --target opencode \
  --profile core \
  --no-hooks

# ecc-install --no-hooks writes OpenCode v1 no-op stubs (`export default async () => ({});`)
# that fail OpenCode v2's plugin loader; remove the stubs while keeping plugins/lib/.
rm -f "$REPO_DIR/config/opencode/plugins/ecc-hooks.ts" \
      "$REPO_DIR/config/opencode/plugins/index.ts"

# Merge ECC agents & commands (translated from ECC v1 schema to OpenCode v2 schema)
node -e '
const fs = require("fs");
const ecc = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
const base = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));

const agents = {};
for (const [name, a] of Object.entries(ecc.agent || {})) {
  const entry = {};
  if (a.description) entry.description = a.description;
  if (a.mode) entry.mode = a.mode;
  if (a.prompt) entry.system = a.prompt;
  if (a.model) entry.model = a.model;
  if (a.tools && typeof a.tools === "object") {
    const perms = Object.entries(a.tools)
      .filter(([, enabled]) => enabled === false)
      .map(([tool]) => ({ action: tool, resource: "*", effect: "deny" }));
    if (perms.length) entry.permissions = perms;
  }
  agents[name] = entry;
}

const commands = {};
for (const [name, c] of Object.entries(ecc.command || {})) {
  const entry = { template: c.template };
  if (c.description) entry.description = c.description;
  if (c.agent) entry.agent = c.agent;
  if (c.model) entry.model = c.model;
  if (typeof c.subagent === "boolean") entry.subagent = c.subagent;
  else if (typeof c.subtask === "boolean") entry.subagent = c.subtask;
  commands[name] = entry;
}

const merged = {
  ...base,
  agents: { ...agents, ...(base.agents || {}) },
  commands: { ...commands, ...(base.commands || {}) },
};
fs.writeFileSync(process.argv[3], JSON.stringify(merged, null, 2) + "\n");
' "$REPO_DIR/node_modules/ecc-universal/.opencode/opencode.json" \
  "$REPO_DIR/config/opencode/opencode.base.json" \
  "$REPO_DIR/config/opencode/opencode.json"

echo "==> 5. Setting executable permissions"
chmod +x "$REPO_DIR"/bin/* "$REPO_DIR"/scripts/*.sh

echo "==> 6. Verifying Pi MCP configuration"
PATH="$REPO_DIR/node_modules/.bin:$PATH" \
  PI_CODING_AGENT_DIR="$REPO_DIR/config/pi" \
  "$REPO_DIR/node_modules/.bin/pi" --agent-dir "$REPO_DIR/config/pi" mcp list

echo ""
echo "Setup complete! Next steps:"
echo "  just models              # Start Ollama and pull qwen4:35b-a3b + qwen3.8:27b"
echo "  just index <path>        # Build CodeGraph index for a repo"
echo "  just pi <path>           # Launch Pi coding agent"
echo "  just opencode <path>     # Launch OpenCode"
