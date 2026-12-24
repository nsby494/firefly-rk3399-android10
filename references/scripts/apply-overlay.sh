#!/usr/bin/env bash
# Apply Firefly-RK3399 BOX overrides onto the upstream Android 10 device repo.
# Usage: ./scripts/apply-overlay.sh [path-to-tinker-device-base] [output-dir]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BASE_DIR="${1:-$ROOT/../tinker-device-base}"
OUT_DIR="${2:-$ROOT/device-out}"

if [ ! -f "$BASE_DIR/AndroidProducts.mk" ]; then
  echo "ERROR: upstream device base not found at $BASE_DIR" >&2
  echo "Clone it first:" >&2
  echo "  git clone --depth 1 -b android10-rk3399 https://github.com/TinkerBoard-Android/rockchip-android-device-asus-tinker_board_2.git" >&2
  exit 1
fi

rm -rf "$OUT_DIR"
cp -a "$BASE_DIR" "$OUT_DIR"
cp "$ROOT/AndroidProducts.mk" "$ROOT/BoardConfig.mk" "$ROOT/firefly_rk3399_box.mk" "$OUT_DIR/"
cp "$ROOT/parameter.txt" "$OUT_DIR/parameter.txt"
cp "$ROOT/parameter.txt" "$OUT_DIR/Tinker_Board_2/parameter.txt"

echo "Overlay applied. Next: replace device/asus/tinker_board_2 with $OUT_DIR in your repo tree."
