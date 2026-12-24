#!/usr/bin/env bash
# Rebuild Firefly-RK3399 BOX Android 10 update.img from the verified official
# ROC-RK3399-PC-PLUS firmware, replacing ONLY rk-kernel.dtb inside boot.img.
# GMS / super.img / parameter.txt are kept verbatim.
#
# Usage: ./repack-update.sh /path/to/rk3399-firefly-android.dtb [output_dir]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOLS="$ROOT/firefly-sdk/rk-tools"
ANDROID="$ROOT/unpacked/android"
RKFW="$ROOT/unpacked/rkfw"
DTB="${1:?Usage: $0 <rk3399-firefly-android.dtb> [output_dir]}"
OUT="${2:-$ROOT/output}"

[ -f "$DTB" ] || { echo "ERROR: DTB not found: $DTB" >&2; exit 1; }
[ -f "$ANDROID/Image/boot.img" ] || { echo "ERROR: official boot.img missing; run unpack first" >&2; exit 1; }
python3 "$TOOLS/fdt_dump.py" "$DTB" wifi_chip_type rt5640@1c | grep -q 'ap6356s' || {
  echo "ERROR: DTB does not contain wifi_chip_type=ap6356s (run apply-dts-fixes.sh first)" >&2
  exit 1
}

mkdir -p "$OUT"
echo "=== 1. Replace DTB in boot.img (RSCE second) ==="
python3 "$TOOLS/repack-boot.py" replace-dtb \
  "$ANDROID/Image/boot.img" "$DTB" "$OUT/boot-new.img"

# Keep the original as backup, then put the new boot.img in place
cp -n "$ANDROID/Image/boot.img" "$ANDROID/Image/boot.img.official"
cp "$OUT/boot-new.img" "$ANDROID/Image/boot.img"

echo "=== 2. Repack RKAF (rom.img) with official parameter.txt ==="
cp "$ANDROID/Image/parameter.txt" "$ANDROID/parameter.txt"
python3 "$TOOLS/rk_afptool.py" pack "$ANDROID" "$OUT/rom-new.img"

echo "=== 3. Repack RKFW (update.img) ==="
cp -n "$RKFW/loader.img" "$OUT/loader.img"
cp -n "$RKFW/rkfw.meta" "$OUT/rkfw.meta"
cp "$OUT/rom-new.img" "$OUT/rom.img"
python3 "$TOOLS/rk_update_image.py" pack "$OUT" "$OUT/update.img"

echo "=== 4. Verification ==="
python3 "$TOOLS/rk_update_image.py" unpack "$OUT/update.img" "$OUT/verify-rkfw"
python3 "$TOOLS/rk_afptool.py" unpack "$OUT/verify-rkfw/rom.img" "$OUT/verify-android"
python3 "$TOOLS/repack-boot.py" unpack "$OUT/verify-android/Image/boot.img" "$OUT/verify-boot"
python3 "$TOOLS/rk_resource_rk3399.py" unpack "$OUT/verify-boot/resource.img" "$OUT/verify-rsce"
cmp "$DTB" "$OUT/verify-rsce/rk-kernel.dtb"
echo "=== PASS: update.img ready at $OUT/update.img ==="
ls -lh "$OUT/update.img"
