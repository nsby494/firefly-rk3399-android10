#!/usr/bin/env bash
# Adapt Firefly's official RK3399 Android 10.0 SDK for rk3399_firefly_box (TV, no GMS).
# Usage: FIREFLY_DTS=rk3399-firefly-android ./build-firefly-box.sh /path/to/rk3399_Android10.0
set -euo pipefail

SDK_ROOT="${1:?Usage: $0 /path/to/rk3399_Android10.0}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PRODUCT="rk3399_firefly_box"
JOBS="${JOBS:-8}"

for required in FFTools/make.sh kernel device/rockchip/rk3399 u-boot; do
  [ -e "$SDK_ROOT/$required" ] || { echo "ERROR: missing $required under $SDK_ROOT" >&2; exit 1; }
done

DTS_DIR="$SDK_ROOT/kernel/arch/arm64/boot/dts/rockchip"
if [ -n "${FIREFLY_DTS:-}" ]; then
  DTS="$FIREFLY_DTS"
else
  for candidate in rk3399-firefly-android rk3399-firefly-box; do
    if [ -f "$DTS_DIR/$candidate.dts" ]; then DTS="$candidate"; break; fi
  done
fi
[ -n "${DTS:-}" ] || { echo "ERROR: no Firefly Android DTS found in $DTS_DIR; set FIREFLY_DTS manually" >&2; exit 1; }
echo "Using DTS: $DTS (from $DTS_DIR)"

"$ROOT/firefly-sdk/patches/apply-dts-fixes.sh" "$SDK_ROOT" "$DTS"

DEV_DIR="$SDK_ROOT/device/rockchip/rk3399"
cp "$ROOT/firefly_rk3399_box.mk" "$DEV_DIR/${PRODUCT}.mk"
mkdir -p "$DEV_DIR/${PRODUCT}"
cp "$ROOT/parameter.txt" "$DEV_DIR/${PRODUCT}/parameter.txt"

AP_MK="$DEV_DIR/AndroidProducts.mk"
if ! grep -q "${PRODUCT}.mk" "$AP_MK"; then
  cp "$AP_MK" "${AP_MK}.bak"
  python3 - "$AP_MK" "$PRODUCT" <<'PY'
import sys
path, product = sys.argv[1], sys.argv[2]
s = open(path).read()
if "PRODUCT_MAKEFILES :=" in s:
    s = s.replace("PRODUCT_MAKEFILES :=", f"PRODUCT_MAKEFILES += $(LOCAL_DIR)/{product}.mk\nPRODUCT_MAKEFILES :=", 1)
else:
    s = s.rstrip() + f"\nPRODUCT_MAKEFILES += $(LOCAL_DIR)/{product}.mk\n"
s = s.rstrip() + f"\nCOMMON_LUNCH_CHOICES += {product}-userdebug {product}-user\n"
open(path, 'w').write(s)
PY
  echo "Updated $AP_MK (backup: ${AP_MK}.bak)"
fi

cd "$SDK_ROOT"
echo "Building: ./FFTools/make.sh -d $DTS -j$JOBS -l ${PRODUCT}-userdebug"
./FFTools/make.sh -d "$DTS" -j"$JOBS" -l "${PRODUCT}-userdebug"
./FFTools/mkupdate/mkupdate.sh -l "${PRODUCT}-userdebug"

echo "Done. Firmware under: $SDK_ROOT/rockdev/Image-${PRODUCT}/"
