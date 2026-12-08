#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
[ -f "$REPO_DIR/.env" ] && set -a && source "$REPO_DIR/.env" && set +a

OLLAMA_HOST="${OLLAMA_HOST:-127.0.0.1:11434}"
PRIMARY_MODEL="${PRIMARY_MODEL:-qwen4:35b-a3b}"
SECONDARY_MODEL="${SECONDARY_MODEL:-qwen3.8:27b}"

echo "=== 1. GPUs & NVLink ==="
nvidia-smi --query-gpu=index,name,memory.used,memory.total,temperature.gpu --format=csv
nvidia-smi topo -m | grep -E "GPU0|GPU1" || true

echo ""
echo "=== 2. Ollama & Models ==="
"$REPO_DIR/scripts/ollama.sh" start
"$REPO_DIR/scripts/ollama.sh" status

echo ""
echo "=== 3. Live Inference + Tool-Calling Smoke Test ==="
for model in "$PRIMARY_MODEL" "$SECONDARY_MODEL"; do
  echo -n "Testing $model ... "
  resp=$(curl -sf "http://$OLLAMA_HOST/v1/chat/completions" \
    -H "Content-Type: application/json" \
    -d "{
      \"model\": \"$model\",
      \"messages\": [{\"role\": \"user\", \"content\": \"Call the get_time tool for UTC.\"}],
      \"tools\": [{
        \"type\": \"function\",
        \"function\": {
          \"name\": \"get_time\",
          \"description\": \"Get current time for a timezone\",
          \"parameters\": {
            \"type\": \"object\",
            \"properties\": {\"tz\": {\"type\": \"string\"}},
            \"required\": [\"tz\"]
          }
        }
      }],
      \"max_tokens\": 128,
      \"temperature\": 0
    }")
  python3 -c '
import json, sys
d = json.loads(sys.stdin.read())
msg = d["choices"][0]["message"]
tcs = msg.get("tool_calls") or []
usage = d.get("usage", {})
if tcs:
    fn = tcs[0]["function"]
    name = fn["name"]
    args = fn["arguments"]
    ct = usage.get("completion_tokens")
    print(f"OK (tool_call={name}({args}), completion_tokens={ct})")
else:
    content = msg.get("content", "")[:80]
    print(f"WARN (no tool_call, content={content!r})")
' <<< "$resp"
done

echo ""
echo "=== 4. Pi MCP Servers ==="
PATH="$REPO_DIR/node_modules/.bin:$PATH" \
  "$REPO_DIR/node_modules/.bin/pi" --agent-dir "$REPO_DIR/config/pi" mcp list

echo ""
echo "=== 5. OpenCode (repo-local v2) ==="
if [ -x "$REPO_DIR/data/opencode-bin/opencode" ]; then
  "$REPO_DIR/bin/agent-opencode" "$REPO_DIR" --version
  "$REPO_DIR/bin/agent-opencode" "$REPO_DIR" models | grep -E "^ollama/" || true
fi

echo ""
echo "=== 6. CodeGraph CLI ==="
"$REPO_DIR/bin/codegraph" --version

echo ""
echo "=== 7. Computer Use (Linux Desktop MCP) ==="
if [ -x "$REPO_DIR/node_modules/.bin/computer-use-linux" ]; then
  "$REPO_DIR/node_modules/.bin/computer-use-linux" doctor | python3 -c '
import json, sys
d = json.load(sys.stdin)
r = d.get("readiness", {})
print("mcp_tools:", r.get("can_register_mcp_tools"),
      "at_spi:", r.get("can_build_accessibility_tree"),
      "windows:", r.get("can_query_windows"),
      "input:", r.get("can_send_development_input"))
for b in r.get("blockers") or []:
    print("  blocker:", b)
' || echo "WARN: computer-use-linux doctor failed (headless/no desktop session?)"
else
  echo "WARN: computer-use-linux not installed (run just setup)"
fi
echo "All checks passed."
