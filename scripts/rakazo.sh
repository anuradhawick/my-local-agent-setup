#!/usr/bin/env bash
# Rakazo control script for the local-agent setup.
#
#   ./scripts/rakazo.sh start|stop|restart|add-user [email]|status|logs [lines]
#
# The stack checkout lives in ../rakazo; runtime state (pid, log) in ../data/.
# Start runs the stack detached (survives logout); stop preserves all data
# (Postgres volume, bot homes under rakazo/data, Docker images — never -v).
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RAKAZO_DIR="$REPO_DIR/rakazo"
PID_FILE="$REPO_DIR/data/rakazo.pid"
LOG_FILE="$REPO_DIR/data/rakazo-dev.log"
WEB_URL="https://x570.taila44fae.ts.net:5173"
HEALTH_URL="http://127.0.0.1:3100/internal/health"

# The repo requires Node ^24.24.0 (nvm) and its packageManager-pinned pnpm (corepack).
node_env() {
  export NVM_DIR="$HOME/.nvm"
  # shellcheck disable=SC1091
  [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"
  nvm use 24.24.0 >/dev/null
  export COREPACK_ENABLE_DOWNLOAD_PROMPT=0
}

# Compose for the source checkout (project name comes from the compose dir, hence explicit -f).
compose() {
  ( cd "$RAKAZO_DIR" && docker compose --env-file .env \
    -f infra/compose/docker-compose.yml \
    -f infra/compose/docker-compose.postgres-host.yml "$@" )
}

# pnpm/turbo fragment the stack across several process groups, but every piece
# shares one session — so we track the session ID and stop by session.
session_pids() {
  ps -eo pid=,sid= 2>/dev/null | awk -v s="$1" '$2 == s {print $1}'
}

stack_running() {
  [ -f "$PID_FILE" ] || return 1
  local sid
  sid="$(cat "$PID_FILE" 2>/dev/null)" || return 1
  [ -n "$sid" ] || return 1
  [ -n "$(session_pids "$sid" | head -n 1)" ]
}

cmd_start() {
  mkdir -p "$REPO_DIR/data"
  if stack_running; then
    echo "Rakazo is already running (session $(cat "$PID_FILE"))."
    echo "  App   : $WEB_URL"
    echo "  Health: $HEALTH_URL"
    return 0
  fi
  rm -f "$PID_FILE"

  if [ "${RAKAZO_DETACHED:-}" != "1" ]; then
    # Re-launch ourselves detached; the detached copy records its session ID.
    setsid nohup env RAKAZO_DETACHED=1 "$REPO_DIR/scripts/rakazo.sh" start >>"$LOG_FILE" 2>&1 &
    sleep 2
    if stack_running; then
      echo "Rakazo started (detached). Log: $LOG_FILE"
      echo "  App   : $WEB_URL"
      echo "  Health: $HEALTH_URL"
      return 0
    fi
    echo "Rakazo failed to start. Recent log:" >&2
    tail -n 20 "$LOG_FILE" >&2 || true
    exit 1
  fi

  # --- detached mode: we are the session leader (setsid) ---
  echo $$ >"$PID_FILE"
  node_env
  cd "$RAKAZO_DIR"
  compose up -d postgres
  exec pnpm dev
}

cmd_stop() {
  local sid="" pids i first
  if [ -f "$PID_FILE" ]; then
    sid="$(cat "$PID_FILE" 2>/dev/null || true)"
  fi
  if [ -z "$sid" ]; then
    # Fall back to discovering the session from a running dev.mjs process.
    pids="$(pgrep -f 'node scripts/dev.mjs' 2>/dev/null || true)"
    if [ -n "$pids" ]; then
      first="$(echo "$pids" | head -n 1)"
      sid="$(ps -o sid= -p "$first" 2>/dev/null | tr -d ' ')"
    fi
  fi

  if [ -n "$sid" ] && [ -n "$(session_pids "$sid" | head -n 1)" ]; then
    echo "Stopping Rakazo stack (session $sid)..."
    pids="$(session_pids "$sid")"
    kill -TERM $pids 2>/dev/null || true
    for i in $(seq 1 30); do
      pids="$(session_pids "$sid")"
      [ -z "$pids" ] && break
      sleep 1
    done
    pids="$(session_pids "$sid")"
    if [ -n "$pids" ]; then
      echo "Forcing..."
      kill -KILL $pids 2>/dev/null || true
    fi
    echo "Rakazo stack stopped."
  else
    echo "No running Rakazo stack found."
  fi
  rm -f "$PID_FILE"

  # Stop Postgres (container kept; volume preserved — never `down -v`).
  compose stop postgres 2>/dev/null || true
  # Stop tailnet sharing (re-enabled by start).
  tailscale serve --https=5173 off >/dev/null 2>&1 || true
  echo "Data preserved (Postgres volume, $RAKAZO_DIR/data, Docker images)."
}

cmd_add_user() {
  local email="${1:-}" password password2
  node_env
  cd "$RAKAZO_DIR"
  # bootstrap-owner reads its config from the environment; every value in
  # rakazo/.env is space-free, so sourcing is safe here.
  set -a
  # shellcheck disable=SC1091
  . ./.env
  set +a

  if [ -z "$email" ]; then
    read -r -p "Account email: " email
  fi
  [ -n "$email" ] || { echo "email is required" >&2; exit 1; }

  read -r -s -p "Password (min 16 characters): " password; echo
  read -r -s -p "Confirm password: " password2; echo
  [ "$password" = "$password2" ] || { echo "Passwords do not match." >&2; exit 1; }
  [ "${#password}" -ge 16 ] || { echo "Password must be at least 16 characters." >&2; exit 1; }

  OWNER_EMAIL="$email" OWNER_PASSWORD="$password" \
    pnpm --filter @rakazo/api exec tsx src/cli/bootstrap-owner.ts
  unset OWNER_EMAIL OWNER_PASSWORD password password2

  echo
  echo "Done. $email can now sign in at $WEB_URL"
  echo "To share spaces/bots with them, invite from Settings -> Organization -> Members."
}

cmd_update() {
  node_env
  cd "$RAKAZO_DIR"
  local before after
  before="$(git rev-parse --short HEAD)"
  if ! git pull --ff-only; then
    echo "git pull --ff-only failed — resolve in $RAKAZO_DIR (git status) and re-run." >&2
    exit 1
  fi
  after="$(git rev-parse --short HEAD)"
  if [ "$before" = "$after" ]; then
    echo "Rakazo is already up to date ($before)."
    return 0
  fi
  echo "Rakazo updated: $before -> $after"
  pnpm install
  # Rebuild the bot-computer image only if upstream changed its definition.
  if ! git diff --quiet "$before" "$after" -- infra/sandboxes/computer; then
    echo "Computer image definition changed — rebuilding rakazo/computer:local..."
    pnpm sandbox:build
  fi
  cd "$REPO_DIR"
  cmd_stop
  # Fresh Vite optimizer state after dependency changes (a stale cache 504s dep
  # requests). Cleared while the stack is down: a running Vite dev server keeps
  # recreating the directory mid-delete, which makes `rm -rf` fail with
  # "Directory not empty".
  rm -rf "$RAKAZO_DIR/apps/web/node_modules/.vite"
  cmd_start
}

cmd_status() {
  echo "== API health =="
  if curl -sf -m 3 "$HEALTH_URL"; then
    echo
  else
    echo "(API not responding — try: just rakazo-up)"
  fi
  echo
  echo "== containers =="
  docker ps --filter "name=rakazo" --filter "name=compose-postgres" \
    --format "table {{.Names}}\t{{.Status}}\t{{.Image}}" 2>/dev/null || true
  echo
  echo "== stack ports =="
  ss -ltn 2>/dev/null | grep -E ':(3100|5173|7091|5433)\b' || echo "(nothing listening)"
  echo
  echo "App URL: $WEB_URL"
}

cmd_logs() {
  local lines="${1:-50}"
  if [ ! -f "$LOG_FILE" ]; then
    echo "No log file yet ($LOG_FILE)" >&2
    exit 1
  fi
  tail -n "$lines" -f "$LOG_FILE"
}

case "${1:-start}" in
  start) cmd_start ;;
  stop | down) cmd_stop ;;
  restart) cmd_stop; cmd_start ;;
  update) cmd_update ;;
  add-user | user) shift || true; cmd_add_user "${1:-}" ;;
  status) cmd_status ;;
  logs) shift || true; cmd_logs "${1:-50}" ;;
  *)
    echo "usage: rakazo.sh {start|stop|restart|update|add-user [email]|status|logs [lines]}" >&2
    exit 2
    ;;
esac