#!/usr/bin/env bash
# Optional GPU tuning: enable persistence mode and cap dual RTX 3090 power draw for cooler/quieter sustained loads.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
[ -f "$REPO_DIR/.env" ] && set -a && source "$REPO_DIR/.env" && set +a

LIMIT="${GPU_POWER_LIMIT_W:-300}"
echo "Applying nvidia-smi persistence mode and ${LIMIT}W power limit to both RTX 3090s (requires sudo)..."
sudo nvidia-smi -pm 1
sudo nvidia-smi -i 0 -pl "$LIMIT"
sudo nvidia-smi -i 1 -pl "$LIMIT"
nvidia-smi --query-gpu=index,name,persistence_mode,power.limit,temperature.gpu --format=csv
