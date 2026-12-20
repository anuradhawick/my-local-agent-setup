#!/usr/bin/env bash
# Manage private Tailnet HTTPS access (tailscale serve) and Tailscale SSH for local-agent.
# Never uses tailscale funnel (stays strictly private to your Tailnet).
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
[ -f "$REPO_DIR/.env" ] && set -a && source "$REPO_DIR/.env" && set +a

require_ts() {
  if ! command -v tailscale >/dev/null 2>&1; then
    echo "Tailscale is not installed. Run: just ts-setup" >&2
    exit 1
  fi
}

get_fqdn() {
  require_ts
  local fqdn
  fqdn="$(tailscale status --json | python3 -c '
import json, sys
d = json.load(sys.stdin)
state = d.get("BackendState", "")
if state != "Running":
    sys.stderr.write(f"Tailscale is not running (BackendState={state!r}). Run: just ts-setup\n")
    sys.exit(1)
dns = (d.get("Self") or {}).get("DNSName", "").rstrip(".")
if not dns:
    sys.stderr.write("MagicDNS name not found. Enable MagicDNS + HTTPS in Tailscale Admin Console.\n")
    sys.exit(1)
print(dns)
')"
  echo "$fqdn"
}

cmd_setup() {
  if ! command -v tailscale >/dev/null 2>&1; then
    echo "==> Installing Tailscale (requires sudo)"
    curl -fsSL https://tailscale.com/install.sh | sh
  else
    echo "==> Tailscale already installed: $(tailscale version | head -n 1)"
  fi

  echo "==> Enabling tailscaled service"
  sudo systemctl enable --now tailscaled

  echo "==> Bringing up Tailscale with SSH enabled and operator=$USER"
  echo "    (Approve login in browser if prompted; ensure MagicDNS + HTTPS Certificates are enabled in Tailscale Admin -> DNS)"
  sudo tailscale up --ssh --operator="$USER"

  cmd_status
}

cmd_fqdn() {
  get_fqdn
}

cmd_on() {
  local port="${1:-4096}"
  local fqdn
  fqdn="$(get_fqdn)"

  # Ensure OpenCode v2 service is bound locally on the target port with password from .env
  "$REPO_DIR/bin/agent-opencode" "$REPO_DIR" service set hostname 127.0.0.1 >/dev/null
  "$REPO_DIR/bin/agent-opencode" "$REPO_DIR" service set port "$port" >/dev/null
  if [ -n "${OPENCODE_SERVER_PASSWORD:-}" ]; then
    "$REPO_DIR/bin/agent-opencode" "$REPO_DIR" service set password "$OPENCODE_SERVER_PASSWORD" >/dev/null
  fi
  "$REPO_DIR/bin/agent-opencode" "$REPO_DIR" service restart >/dev/null

  echo "==> Exposing OpenCode (127.0.0.1:${port}) on private Tailnet HTTPS :443"
  tailscale serve --bg --https=443 "http://127.0.0.1:${port}"

  echo ""
  echo "Tailnet Web URL : https://${fqdn}"
  echo "Tailscale SSH   : ssh ${USER}@$(hostname)"
  if [ -n "${OPENCODE_SERVER_PASSWORD:-}" ]; then
    echo "Fallback Login  : username 'opencode' + OPENCODE_SERVER_PASSWORD from .env"
  fi
  echo ""
  node "$REPO_DIR/scripts/pair-qr.mjs" "https://${fqdn}"
}

cmd_pair() {
  local fqdn
  fqdn="$(get_fqdn)"
  node "$REPO_DIR/scripts/pair-qr.mjs" "https://${fqdn}"
}

cmd_off() {
  require_ts
  tailscale serve --https=443 off 2>/dev/null || tailscale serve reset
  echo "Disabled Tailscale Serve HTTPS (:443)."
}

cmd_monitor_on() {
  local port="${1:-8765}"
  local fqdn
  fqdn="$(get_fqdn)"
  tailscale serve --bg --https="$port" "http://127.0.0.1:${port}"
  echo "ECC Control Pane Tailnet URL: https://${fqdn}:${port}"
  echo "Make sure 'just monitor' is running on 127.0.0.1:${port}."
}

cmd_monitor_off() {
  local port="${1:-8765}"
  require_ts
  tailscale serve --https="$port" off
  echo "Disabled Tailscale Serve HTTPS (:${port})."
}

cmd_status() {
  require_ts
  echo "=== Tailscale Node ==="
  local ssh_state="disabled (run just ts-setup)"
  if tailscale debug prefs 2>/dev/null | grep -q '"RunSSH": true'; then
    ssh_state="enabled (ssh ${USER}@$(hostname))"
  fi
  tailscale status --json | SSH_STATE="$ssh_state" python3 -c '
import json, os, sys
d = json.load(sys.stdin)
s = d.get("Self") or {}
print("State   :", d.get("BackendState"))
print("Host    :", s.get("HostName"))
print("FQDN    :", (s.get("DNSName") or "").rstrip("."))
print("IPs     :", ", ".join(s.get("TailscaleIPs") or []))
print("SSH     :", os.environ.get("SSH_STATE", "unknown"))
'
  echo ""
  echo "=== Tailscale Serve Routes ==="
  tailscale serve status || true
}

cmd_upgrade() {
  echo "==> Refreshing apt cache and upgrading Tailscale package (requires sudo)"
  sudo apt update
  sudo apt install -y tailscale
  echo "==> Tailscale now: $(tailscale version | head -n 1)"
  cmd_status
}

case "${1:-status}" in
  setup)       cmd_setup ;;
  upgrade)     cmd_upgrade ;;
  fqdn)        cmd_fqdn ;;
  on)          cmd_on "${2:-4096}" ;;
  pair)        cmd_pair ;;
  off)         cmd_off ;;
  monitor-on)  cmd_monitor_on "${2:-8765}" ;;
  monitor-off) cmd_monitor_off "${2:-8765}" ;;
  status)      cmd_status ;;
  *)
    echo "Usage: $0 {setup|upgrade|on [port]|pair|off|monitor-on [port]|monitor-off [port]|fqdn|status}" >&2
    exit 1
    ;;
esac
