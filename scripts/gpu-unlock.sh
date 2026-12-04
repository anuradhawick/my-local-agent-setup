#!/usr/bin/env bash
# Optional Layer 0: Install Zagitta/gpu-unlock (DKMS + initramfs + GRUB)
# Unlocks full FP16/BF16/TF32 tensor-core issue rates on RTX 3090 (requires sudo + reboot).
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC_DIR="$REPO_DIR/data/gpu-unlock"

echo "==> Checking prerequisites"
if command -v mokutil >/dev/null 2>&1; then
  mokutil --sb-state || true
fi
command -v dkms >/dev/null || { echo "Install dkms first: sudo apt install dkms" >&2; exit 1; }

if [ ! -d "$SRC_DIR/.git" ]; then
  mkdir -p "$REPO_DIR/data"
  git clone https://github.com/Zagitta/gpu-unlock.git "$SRC_DIR"
else
  git -C "$SRC_DIR" pull --ff-only
fi

echo "==> Inspecting upstream installer in $SRC_DIR"
ls -la "$SRC_DIR"
echo ""
echo "Ready to install Zagitta/gpu-unlock (requires sudo and a reboot)."
echo "Review $SRC_DIR/README.md, then run:"
echo "  cd $SRC_DIR && sudo make install"
echo "  # Add gpu_unlock.targets=all to GRUB_CMDLINE_LINUX_DEFAULT in /etc/default/grub"
echo "  sudo update-grub && sudo update-initramfs -u && sudo reboot"
