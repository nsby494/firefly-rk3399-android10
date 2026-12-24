#!/usr/bin/env bash
# Read-only full eMMC backup of Firefly-RK3399 BOX over ADB (root required).
# Usage: ./scripts/backup-eMMC.sh [device] [output-dir] [full|partitions]
set -euo pipefail

DEV="${1:-10.0.0.17:5555}"
OUT="${2:-./firefly-rk3399-backup}"
MODE="${3:-partitions}"
ADB="${ADB:-/Users/dell_3390/tools/platform-tools/adb}"

mkdir -p "$OUT"
"$ADB" connect "$DEV" >/dev/null 2>&1
"$ADB" -s "$DEV" root >/dev/null 2>&1 || true

"$ADB" -s "$DEV" shell 'cat /proc/partitions; echo "---CMDLINE---"; cat /proc/cmdline; echo "---PROPS---"; getprop' > "$OUT/device-info.txt"

echo "Backing up eMMC boot areas..."
for part in boot0 boot1; do
  "$ADB" -s "$DEV" shell "dd if=/dev/block/mmcblk1$part bs=1024 count=4096" > "$OUT/mmcblk1${part}.img" 2>/dev/null
done

if [ "$MODE" = "full" ]; then
  echo "Backing up entire eMMC (~14.6 GiB, this takes a while)..."
  total_kb=$(awk '$4=="mmcblk1"{print $3}' "$OUT/device-info.txt" | head -1)
  "$ADB" -s "$DEV" shell "dd if=/dev/block/mmcblk1 bs=1024 count=$total_kb" > "$OUT/mmcblk1-full.img" 2>/dev/null
else
  echo "Backing up partitions p1..p12 (bootloaders, kernel, system, metadata)..."
  for p in $(seq 1 12); do
    kb=$(awk -v n="mmcblk1p$p" '$4==n{print $3}' "$OUT/device-info.txt" | head -1)
    [ -n "$kb" ] || continue
    "$ADB" -s "$DEV" shell "dd if=/dev/block/mmcblk1p$p bs=1024 count=$kb" > "$OUT/p${p}.img" 2>/dev/null
    actual=$(stat -f %z "$OUT/p${p}.img" 2>/dev/null || stat -c %s "$OUT/p${p}.img")
    test "$actual" -eq "$((kb * 1024))" || { echo "SIZE MISMATCH on p$p" >&2; exit 1; }
    echo "  p$p: $((kb / 1024)) MB OK"
  done
fi

(cd "$OUT" && shasum -a 256 *.img > SHA256SUMS)
echo "Backup complete: $OUT"
