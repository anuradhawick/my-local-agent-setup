#!/usr/bin/env bash
# Optional future upgrade: clone q8atnight/strata-dual-3090 (NVLink dual-3090 peer-expert tier for Qwen3.8-Flash-Next 125B MoE)
# Note: Requires ~100-150 GB free NVMe space for the quant pack.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC_DIR="$REPO_DIR/data/strata-dual-3090"

AVAIL_GB=$(df -BG "$REPO_DIR" | awk 'NR==2 {gsub("G","",$4); print $4}')
echo "Available disk space on $REPO_DIR: ${AVAIL_GB} GB (Strata quant pack needs ~100-120 GB)"

if [ ! -d "$SRC_DIR/.git" ]; then
  mkdir -p "$REPO_DIR/data"
  git clone https://github.com/q8atnight/strata-dual-3090.git "$SRC_DIR"
else
  git -C "$SRC_DIR" pull --ff-only
fi

echo "Cloned into $SRC_DIR."
echo "Follow $SRC_DIR/README.md and $SRC_DIR/docs/MULTI_GPU.md to build and launch on port 8080."
echo "Reminder: run './scripts/ollama.sh stop' before launching Strata so both GPUs are free."
