#!/usr/bin/env bash
# Apply board-specific DTS fixes for original Firefly-RK3399 BOX on Firefly Android 10 SDK.
# Cross-check source: references/CROSSCHECK.md
# Usage: ./apply-dts-fixes.sh /path/to/rk3399_Android10.0 [dts-name]
set -euo pipefail

SDK_ROOT="${1:?Usage: $0 /path/to/rk3399_Android10.0 [dts-name]}"
DTS="${2:-rk3399-firefly-android}"
DTS_FILE="$SDK_ROOT/kernel/arch/arm64/boot/dts/rockchip/${DTS}.dts"

[ -f "$DTS_FILE" ] || { echo "ERROR: DTS not found: $DTS_FILE" >&2; exit 1; }

if [ ! -f "${DTS_FILE}.orig" ]; then
  cp "$DTS_FILE" "${DTS_FILE}.orig"
  echo "Backup: ${DTS_FILE}.orig"
fi

# 10.0.0.17 uses AP6356S Wi-Fi, while Rockchip/Firefly Android 10 Firefly DTS defaults to AP6354.
python3 - "$DTS_FILE" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
new, n = re.subn(r'(wifi_chip_type\s*=\s*)"ap6354"', r'\1"ap6356s"', s)
if n:
    open(p, 'w', encoding='utf-8').write(new)
    print('Patched wifi_chip_type: ap6354 -> ap6356s')
elif '"ap6356s"' in s:
    print('wifi_chip_type already ap6356s (idempotent)')
else:
    print('WARNING: no wifi_chip_type=ap6354 found; inspect DTS manually', file=sys.stderr)
PY

# Install AP6356S firmware extracted from the running 7.1.2 system (read-only pull)
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LOCAL_FW="$ROOT/firefly-sdk/firmware-ap6356s"
for FW_DIR in "$SDK_ROOT/vendor/rockchip/common/wifi/firmware" \
              "$SDK_ROOT/device/rockchip/common/wifi/firmware" \
              "$SDK_ROOT/vendor/rockchip/common/wifi/fw"; do
  if [ -d "$FW_DIR" ] && [ -d "$LOCAL_FW" ]; then
    cp -n "$LOCAL_FW"/* "$FW_DIR"/ 2>/dev/null || true
    echo "AP6356S firmware synced to $FW_DIR"
  fi
done

echo "DTS fixes applied to $DTS_FILE"
