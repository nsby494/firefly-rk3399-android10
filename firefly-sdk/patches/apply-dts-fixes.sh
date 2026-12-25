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
changed = False

new, n = re.subn(r'(wifi_chip_type\s*=\s*)"ap6354"', r'\1"ap6356s"', s)
if n:
    s = new
    changed = True
    print('Patched wifi_chip_type: ap6354 -> ap6356s')
elif '"ap6356s"' in s:
    print('wifi_chip_type already ap6356s (idempotent)')
else:
    print('WARNING: no wifi_chip_type=ap6354 found; inspect DTS manually', file=sys.stderr)

# Upstream rk3399-firefly-android.dts references &sdio0_bus4 but never defines it
# (the DTS is not in arch/arm64/boot/dts/rockchip/Makefile, so it was never built).
# Pin mapping below is taken verbatim from the running 7.1.2 DTB dump:
#   sdio0-bus4 = 2:24..27 func1 pcfg_pull_up
#   sdio0-cmd  = 2:30     func1 pcfg_pull_up
#   sdio0-clk  = 2:31     func1 pcfg_pull_none
if '&sdio0_bus4' in s and 'sdio0_bus4:' not in s:
    idx = s.find('&pinctrl {')
    if idx == -1:
        raise SystemExit('ERROR: &pinctrl { not found in DTS')
    end = s.find('\n', idx) + 1
    sdio0 = """\tsdio0 {
\t\tsdio0_bus4: sdio0-bus4 {
\t\t\trockchip,pins =
\t\t\t\t<2 24 RK_FUNC_1 &pcfg_pull_up>,
\t\t\t\t<2 25 RK_FUNC_1 &pcfg_pull_up>,
\t\t\t\t<2 26 RK_FUNC_1 &pcfg_pull_up>,
\t\t\t\t<2 27 RK_FUNC_1 &pcfg_pull_up>;
\t\t};

\t\tsdio0_cmd: sdio0-cmd {
\t\t\trockchip,pins = <2 30 RK_FUNC_1 &pcfg_pull_up>;
\t\t};

\t\tsdio0_clk: sdio0-clk {
\t\t\trockchip,pins = <2 31 RK_FUNC_1 &pcfg_pull_none>;
\t\t};
\t};

"""
    s = s[:end] + sdio0 + s[end:]
    changed = True
    print('Added sdio0_bus4/cmd/clk pinctrl from 7.1.2 DTB dump')
elif 'sdio0_bus4:' in s:
    print('sdio0_bus4 pinctrl already present (idempotent)')

# ---------------------------------------------------------------
# Fix 1: TTL / fiq-debugger. rk_fiq_debugger refuses to probe
# ("probe failed with error -22") when the serial node it wants
# (serial2 = uart2, the debug UART) is enabled. TinkerBoard's DTS
# enables &uart2, which also turns it into a plain 8250 ttyS2 and
# kills the ttyFIQ0 console. Keep it disabled (7.1.2 / official DTB do).
# Fix 2: HDMI output path. TinkerBoard DTS routes HDMI through vopl
# (lit VOP, 1080p only), while 7.1.2 and the official PC-PLUS DTB route
# HDMI through vopb (big VOP, 4K) with the dclk source parent set.
# ---------------------------------------------------------------
new, n = re.subn(r'(&uart2\s*\{[^}]*?status\s*=\s*)"okay"', r'\1"disabled"', s)
if n:
    s = new
    changed = True
    print('Patched &uart2 status: okay -> disabled (restores ttyFIQ0 console)')
elif re.search(r'&uart2\s*\{[^}]*?status\s*=\s*"disabled"', s):
    print('&uart2 already disabled (idempotent)')
else:
    print('WARNING: no &uart2 status found; inspect DTS manually', file=sys.stderr)

if 'connect = <&vopl_out_hdmi>;' in s:
    s = s.replace('connect = <&vopl_out_hdmi>;', 'connect = <&vopb_out_hdmi>;')
    changed = True
    print('Patched route-hdmi connect: vopl_out_hdmi -> vopb_out_hdmi (4K-capable VOP big)')
elif 'connect = <&vopb_out_hdmi>;' in s:
    print('route-hdmi already on vopb (idempotent)')
else:
    print('WARNING: no route-hdmi connect found; inspect DTS manually', file=sys.stderr)

MARK = '/* ==== Firefly RK3399 BOX adaptation: fiq console + HDMI on vopb ==== */'
if MARK not in s:
    s += """

%s
&uart2 {
	status = "disabled";
};

&hdmi {
	ddc-i2c-scl-high-time-ns = <9625>;
	ddc-i2c-scl-low-time-ns = <10000>;
};

&hdmi_in_vopb {
	status = "okay";
};

&hdmi_in_vopl {
	status = "disabled";
};

&route_edp {
	status = "disabled";
};

&edp {
	status = "disabled";
};

&vopb {
	assigned-clocks = <&cru DCLK_VOP0_DIV>;
	assigned-clock-parents = <&cru PLL_VPLL>;
};

&vopl {
	assigned-clocks = <&cru DCLK_VOP1_DIV>;
	assigned-clock-parents = <&cru PLL_CPLL>;
};
""" % MARK
    changed = True
    print('Appended board adaptation block (uart2/hdmi/vop/edp)')
else:
    print('board adaptation block already present (idempotent)')

if changed:
    open(p, 'w', encoding='utf-8').write(s)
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
