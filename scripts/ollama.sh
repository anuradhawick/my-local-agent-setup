#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
[ -f "$REPO_DIR/.env" ] && set -a && source "$REPO_DIR/.env" && set +a

OLLAMA_HOST="${OLLAMA_HOST:-127.0.0.1:11434}"
OLLAMA_MODELS_RAW="${OLLAMA_MODELS:-./data/ollama/models}"
if [[ "$OLLAMA_MODELS_RAW" = /* ]]; then
  OLLAMA_MODELS="$OLLAMA_MODELS_RAW"
else
  OLLAMA_MODELS="$REPO_DIR/${OLLAMA_MODELS_RAW#./}"
fi

export OLLAMA_HOST
export OLLAMA_MODELS
export OLLAMA_CONTEXT_LENGTH="${OLLAMA_CONTEXT_LENGTH:-131072}"
export OLLAMA_FLASH_ATTENTION="${OLLAMA_FLASH_ATTENTION:-1}"
export OLLAMA_KV_CACHE_TYPE="${OLLAMA_KV_CACHE_TYPE:-q8_0}"
export OLLAMA_KEEP_ALIVE="${OLLAMA_KEEP_ALIVE:-30m}"
export OLLAMA_NUM_PARALLEL="${OLLAMA_NUM_PARALLEL:-2}"
export OLLAMA_MAX_LOADED_MODELS="${OLLAMA_MAX_LOADED_MODELS:-1}"
export CUDA_VISIBLE_DEVICES="${CUDA_VISIBLE_DEVICES:-0,1}"

PRIMARY_MODEL="${PRIMARY_MODEL:-qwen4:35b-a3b}"
SECONDARY_MODEL="${SECONDARY_MODEL:-qwen3.8:27b}"

LOCAL_OLLAMA="$REPO_DIR/data/ollama-bin/bin/ollama"
if [ -x "$LOCAL_OLLAMA" ]; then
  OLLAMA_BIN="$LOCAL_OLLAMA"
else
  OLLAMA_BIN="$(command -v ollama)"
fi

PID_FILE="$REPO_DIR/data/ollama.pid"
LOG_FILE="$REPO_DIR/data/ollama.log"

is_running() {
  if [ -f "$PID_FILE" ]; then
    local pid
    pid="$(cat "$PID_FILE")"
    if kill -0 "$pid" 2>/dev/null; then
      return 0
    fi
  fi
  curl -sf "http://$OLLAMA_HOST/api/tags" >/dev/null 2>&1
}

cmd_start() {
  mkdir -p "$OLLAMA_MODELS" "$REPO_DIR/data"
  if is_running; then
    echo "Ollama is already running on http://$OLLAMA_HOST"
    return 0
  fi

  echo "Starting repo-contained Ollama ($("$OLLAMA_BIN" --version 2>&1 | head -n1)) on http://$OLLAMA_HOST"
  echo "  Binary     : $OLLAMA_BIN"
  echo "  Models dir : $OLLAMA_MODELS"
  echo "  GPUs       : CUDA_VISIBLE_DEVICES=$CUDA_VISIBLE_DEVICES"
  echo "  Context    : $OLLAMA_CONTEXT_LENGTH (KV=$OLLAMA_KV_CACHE_TYPE, FlashAttn=$OLLAMA_FLASH_ATTENTION)"

  nohup "$OLLAMA_BIN" serve </dev/null >>"$LOG_FILE" 2>&1 &
  echo $! >"$PID_FILE"

  for _ in $(seq 1 30); do
    if curl -sf "http://$OLLAMA_HOST/api/tags" >/dev/null 2>&1; then
      echo "Ollama ready (PID $(cat "$PID_FILE"))."
      return 0
    fi
    sleep 0.5
  done

  echo "Ollama failed to start. Recent logs:" >&2
  tail -n 30 "$LOG_FILE" >&2 || true
  return 1
}

cmd_stop() {
  if [ -f "$PID_FILE" ]; then
    local pid
    pid="$(cat "$PID_FILE")"
    if kill -0 "$pid" 2>/dev/null; then
      kill "$pid"
      for _ in $(seq 1 20); do
        kill -0 "$pid" 2>/dev/null || break
        sleep 0.25
      done
      echo "Stopped repo Ollama (PID $pid)."
    fi
    rm -f "$PID_FILE"
  else
    echo "No repo-managed Ollama PID file found."
  fi
}

cmd_status() {
  if is_running; then
    echo "Ollama: RUNNING on http://$OLLAMA_HOST ($("$OLLAMA_BIN" --version 2>&1 | head -n1))"
    "$OLLAMA_BIN" ps || true
    echo "--- Installed Models ---"
    "$OLLAMA_BIN" list || true
  else
    echo "Ollama: STOPPED"
    return 1
  fi
}

cmd_pull() {
  cmd_start
  echo "Pulling coding models: $PRIMARY_MODEL, $SECONDARY_MODEL"
  "$OLLAMA_BIN" pull "$PRIMARY_MODEL"
  "$OLLAMA_BIN" pull "$SECONDARY_MODEL"
  "$OLLAMA_BIN" list
}

cmd_serve() {
  mkdir -p "$OLLAMA_MODELS" "$REPO_DIR/data"
  exec "$OLLAMA_BIN" serve
}

cmd_upgrade() {
  local ver="${1:-latest}"
  local url
  if [ "$ver" = "latest" ]; then
    url="https://github.com/ollama/ollama/releases/latest/download/ollama-linux-amd64.tar.zst"
  else
    url="https://github.com/ollama/ollama/releases/download/${ver}/ollama-linux-amd64.tar.zst"
  fi
  local tmp_dir="$REPO_DIR/data/ollama-bin.tmp"
  rm -rf "$tmp_dir"
  mkdir -p "$tmp_dir"
  echo "Downloading Ollama ($ver) into $REPO_DIR/data/ollama-bin ..."
  curl -fL "$url" | tar --zstd -xf - -C "$tmp_dir"
  cmd_stop
  rm -rf "$REPO_DIR/data/ollama-bin"
  mv "$tmp_dir" "$REPO_DIR/data/ollama-bin"
  OLLAMA_BIN="$LOCAL_OLLAMA"
  echo "Installed: $("$OLLAMA_BIN" --version)"
}

cmd_logs() {
  tail -n "${1:-50}" -f "$LOG_FILE"
}

case "${1:-status}" in
  start)   cmd_start ;;
  serve)   cmd_serve ;;
  stop)    cmd_stop ;;
  restart) cmd_stop; cmd_start ;;
  status)  cmd_status ;;
  pull)    cmd_pull ;;
  upgrade) cmd_upgrade "${2:-latest}" ;;
  logs)    cmd_logs "${2:-50}" ;;
  *)
    echo "Usage: $0 {start|serve|stop|restart|status|pull|upgrade|logs}" >&2
    exit 1
    ;;
esac
