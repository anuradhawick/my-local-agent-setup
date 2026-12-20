set shell := ["bash", "-euo", "pipefail", "-c"]
set dotenv-load

# Show available recipes
[private]
default:
    @just --list --unsorted

# Install repo-local tools, ECC core, and verify MCP servers
setup:
    ./scripts/setup.sh

# Start repo-contained Ollama server
start:
    ./scripts/ollama.sh start

# Stop repo-contained Ollama server
stop:
    ./scripts/ollama.sh stop

# Restart repo-contained Ollama server
restart:
    ./scripts/ollama.sh restart

# Show Ollama status and loaded/installed models
status:
    ./scripts/ollama.sh status

# Tail Ollama server logs
logs lines="50":
    ./scripts/ollama.sh logs "{{lines}}"

# Start Ollama and pull both local coding models
models:
    ./scripts/ollama.sh pull

# Download latest Ollama binary repo-locally into data/ollama-bin (no sudo)
upgrade-ollama version="latest":
    ./scripts/ollama.sh upgrade "{{version}}"

# Download latest OpenCode binary repo-locally into data/opencode-bin (no sudo)
upgrade-opencode version="latest":
    ./scripts/install-opencode.sh "{{version}}"

# Upgrade the Tailscale apt package (sudo); serve routes & SSH state survive the daemon restart
upgrade-tailscale:
    ./scripts/tailscale.sh upgrade

# Build/update CodeGraph AST index (--local-only keeps target repo git-clean)
index dir=".":
    cd "{{dir}}" && "{{justfile_directory()}}/bin/codegraph" init -y --local-only

# Launch Pi coding agent against a project directory
pi dir="." *args:
    ./bin/agent-pi "{{dir}}" {{args}}

# Launch OpenCode against a project directory
opencode dir="." *args:
    ./bin/agent-opencode "{{dir}}" {{args}}

# Start/configure OpenCode v2 web & API background service (defaults to localhost; pass host="0.0.0.0" for LAN)
web port="4096" host="127.0.0.1":
    #!/usr/bin/env bash
    set -euo pipefail
    [ -f .env ] && set -a && source .env && set +a
    ./bin/agent-opencode . service set hostname "{{host}}"
    ./bin/agent-opencode . service set port "{{port}}"
    if [ -n "${OPENCODE_SERVER_PASSWORD:-}" ]; then
      ./bin/agent-opencode . service set password "$OPENCODE_SERVER_PASSWORD"
    fi
    ./bin/agent-opencode . service restart
    if [ "{{host}}" = "127.0.0.1" ]; then
      url="http://127.0.0.1:{{port}}"
    else
      url="http://$(hostname -I | awk '{print $1}'):{{port}}"
    fi
    echo "Web URL : ${url}"
    echo "Login   : username 'opencode' (OpenCode v2 fixed username) + OPENCODE_SERVER_PASSWORD from .env"
    node ./scripts/pair-qr.mjs "${url}"

# Print the active OpenCode v2 web service password
web-password:
    @python3 -c 'import json; print("username: opencode\npassword:", json.load(open("data/opencode-state/opencode/service.json"))["password"])'

# Stop OpenCode v2 web & API background service
web-stop:
    ./bin/agent-opencode . service stop

# Print a one-time pairing link to connect desktop/phone browser to OpenCode v2 (LAN)
pair port="4096":
    node ./scripts/pair-qr.mjs "http://$(hostname -I | awk '{print $1}'):{{port}}"

# [One-time, sudo] Install Tailscale, enable Tailscale SSH, and grant user operator access
ts-setup:
    ./scripts/tailscale.sh setup

# Expose OpenCode v2 over private Tailnet HTTPS (https://<host>.<tailnet>.ts.net) and print a pairing link
ts-on port="4096":
    ./scripts/tailscale.sh on "{{port}}"

# Print a one-time OpenCode pairing link + QR code for your Tailscale HTTPS URL
pair-ts:
    ./scripts/tailscale.sh pair

# Disable Tailscale HTTPS reverse proxy for OpenCode (:443)
ts-off:
    ./scripts/tailscale.sh off

# Expose ECC Control Pane (:8765) over private Tailnet HTTPS
ts-monitor-on port="8765":
    ./scripts/tailscale.sh monitor-on "{{port}}"

# Disable Tailscale HTTPS reverse proxy for ECC Control Pane
ts-monitor-off port="8765":
    ./scripts/tailscale.sh monitor-off "{{port}}"

# Show Tailscale FQDN, SSH status, and active HTTPS serve routes
ts-status:
    ./scripts/tailscale.sh status

# Launch live ECC Control Pane web UI synced with Pi sessions (http://127.0.0.1:8765)
monitor port="8765":
    ./scripts/monitor.py --port "{{port}}"

# List saved Pi sessions (newest first)
sessions:
    @ls -lt data/pi-sessions/*.jsonl 2>/dev/null || echo "No Pi sessions saved yet."

# Export latest (or specified) Pi session to an interactive HTML report
export-session file="":
    #!/usr/bin/env bash
    set -euo pipefail
    src="{{file}}"
    if [ -z "$src" ]; then
      src="$(ls -t data/pi-sessions/*.jsonl 2>/dev/null | head -n 1 || true)"
    fi
    [ -n "$src" ] || { echo "No Pi sessions found in data/pi-sessions/" >&2; exit 1; }
    out="data/session-report.html"
    ./node_modules/.bin/pi --agent-dir config/pi --export "$src" "$out"
    echo "Exported $src -> $out"

# Launch live dual-GPU monitor (nvtop)
gpu:
    nvtop

# Run end-to-end GPU, Ollama, tool-calling, MCP, and CodeGraph checks
verify:
    ./scripts/verify.sh

# Check Linux desktop readiness (Wayland portals, AT-SPI2, window targeting, input)
computer-use-doctor:
    ./node_modules/.bin/computer-use-linux doctor

# Enable GNOME AT-SPI2 accessibility and install the GNOME Shell window-targeting extension (no sudo)
computer-use-setup:
    ./node_modules/.bin/computer-use-linux setup
    ./node_modules/.bin/computer-use-linux setup-window-targeting

# [Optional, sudo] Enable GPU persistence mode and power cap on both 3090s
gpu-tuning:
    ./scripts/gpu-tuning.sh

# [Optional, sudo + reboot] Clone and prepare Zagitta/gpu-unlock
gpu-unlock:
    ./scripts/gpu-unlock.sh

# [Optional, ~120 GB disk] Clone q8atnight/strata-dual-3090 for 125B MoE
strata:
    ./scripts/install-strata.sh

# --- Rakazo (self-hosted AI teammates; checkout: ./rakazo) ---

# Start the Rakazo stack (Postgres + API + worker + web + bot-computer supervisor), detached
rakazo-up:
    ./scripts/rakazo.sh start

# Stop the Rakazo stack without deleting data (Postgres volume, bot homes, images survive)
rakazo-down:
    ./scripts/rakazo.sh stop

# Restart the Rakazo stack
rakazo-restart:
    ./scripts/rakazo.sh restart

# Create a Rakazo account privately (public signups are off); prompts for email + password
rakazo-add-user email="":
    ./scripts/rakazo.sh add-user "{{email}}"

# Show Rakazo stack status (API health, containers, listening ports)
rakazo-status:
    ./scripts/rakazo.sh status

# Tail Rakazo stack logs
rakazo-logs lines="50":
    ./scripts/rakazo.sh logs "{{lines}}"

# Update Rakazo to latest upstream (pull + install + restart; DB migrations run automatically on boot)
rakazo-update:
    ./scripts/rakazo.sh update
