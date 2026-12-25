# 二次打包路线（保留 GMS，跳过 AOSP 全量编译）

**策略确定：保留 GMS 不动，super.img 原样复用；只替换 boot.img 中的 DTB（必要时替换 kernel），再用官方分区表重打包。**

## 1. 官方成品固件（已下载并解包实测）

- 文件：`firmware-official/ROC-RK3399-PC-PLUS_Android10_HDMI_210301.img.7z`（477,255,717 字节）
- 直链：`https://download.t-firefly.com/product/Board/RK3399/Firmware/ROC-RK3399-PC-PLUS/Android/Android10.0/Public/ROC-RK3399-PC-PLUS_Android10_HDMI_210301/ROC-RK3399-PC-PLUS_Android10_HDMI_210301.img.7z`
- 解压后：`ROC-RK3399-PC-PLUS_Android10_HDMI_210301.img`（1,581,380,056 字节，SHA256 `d6bfdfb56576cc22399dc1f28803ba251af3da985a775def81e6cab6af9a49c6`）
- RKFW 头：rom version 10.0，build time 2021-03-01 09:44:39，chip `0x33333043`（RK3399）
- RKAF CRC 校验：`Check file...OK`

### 解包分区一览（13 项）

| 分区 | 文件 | 大小 | 说明 |
|---|---|---|---|
| bootloader | `MiniLoaderAll.bin` | 391,502 | 第一级 Loader |
| parameter | `parameter.txt` | 864 | GPT 分区表 |
| trust / uboot | `trust.img` / `uboot.img` | 4 MiB / 4 MiB | ATF + U-Boot |
| misc / dtbo / vbmeta | — | 48 KiB / 623 / 4096 | — |
| **boot** | `boot.img` | 26.3 MiB | kernel + ramdisk + **RSCE(second)** |
| recovery | `recovery.img` | 35.9 MiB | — |
| **super** | `super.img` | **1,426.9 MiB**（sparse，raw 3.54 GiB） | system/vendor/product，**含 GMS、原样保留** |
| oem | `oem.img` | 10.2 MiB | — |

## 2. 核对结论（决定「只换 DTB」即可）

| 核对项 | 官方固件实测 | 你的 10.0.0.17 BOX | 处理 |
|---|---|---|---|
| GMS | `GmsCore`、`GooglePlayServices`、`com.google.android.gms` 均在 super 内 | 用户要求保留 | **不动 super.img** |
| Wi-Fi 固件 | 固件目录含 `nvram_ap6356s.txt`、`fw_bcm40181a2.bin`、`fw_bcm40181a2_apsta.bin`，且有 `#AP6356S_NVRAM_V1.2` 内容 | AP6356S | **无需注入固件** |
| 音频 HAL | `rt5640` 与 `es8323` 配置均存在 | RT5640 | 靠 DTB 切换 |
| PMIC / 显示 / 硬解 | RK808、HDMI/VOP、rkvdec 均在 | 一致 | 主干可用 |
| **DTB（关键差异）** | `compatible=rockchip,roc-rk3399-pc`，`wifi_chip_type=rtl8723du`，`es8323@10=okay`、`rt5640@1c=disabled` | `compatible=rockchip,rk3399-firefly`，AP6356S，RT5640 | **必须替换 `rk-kernel.dtb`** |
| 分区表 | `parameter.repack.txt`（从官方-img 解出） | 16 GB eMMC（14.56 GiB 可用） | **直接沿用官方**，super 3.54 GiB / oem 1 GiB / userdata ≈ 9.95 GiB |

`boot.img` 结构实测：`ANDROID!` v0，page=0x800，kernel=0x192f008，ramdisk=0xc4243，`second=0x59c00` 即 `RSCE` resource.img，内含 `rk-kernel.dtb`(109,297 B，SHA1 `f2191155…`)、`logo.bmp`、`logo_kernel.bmp`。

## 3. 本机工具链（全部已实测通过）

`firefly-sdk/rk-tools/`（纯 Python，无第三方依赖，macOS 可直接跑）：

- `rk_update_image.py unpack|pack`：RKFW 外壳（`loader.img` + `rom.img` + `rkfw.meta`）
- `rk_afptool.py unpack|pack`：RKAF 复合包（已修正 NUL 后残留字节与纯 Python RKCRC）
- `rk_resource_rk3399.py unpack|pack`：RK3399 RSCE 资源包（SHA1 校验通过）
- `repack-boot.py unpack|pack|replace-dtb`：Android boot.img 与 DTB 替换
- `fdt_dump.py`：DTB 节点查看器（用于适配核对）
- `inspect-super.py`：sparse super.img 检查

原样自测全部通过：
- `replace-dtb` 用官方 DTB 重打包后，DTB SHA1 一致、kernel 一致、boot.img 大小完全一致（27,583,488 B）
- `rk_afptool.py pack` → `unpack` 全链路 CRC OK，13 个分区名/偏移/大小与官方逐项一致（仅 `RESERVED` 空项 pos 字段不同，size=0 不影响烧写）

一键脚本：`firefly-sdk/repack-update.sh <new.dtb> [output_dir]`（自动替换 boot.img DTB → RKAF pack → RKFW pack → 解包回验并 `cmp` DTB）。

DTB 编译：`.github/workflows/build-dtb.yml` 在 GitHub 免费 runner 上用同版本内核 4.19.111（TinkerBoard `android10-rk3399` 分支，实测官方 boot.img 内核同为 `4.19.111`）编译 `rk3399-firefly-android.dtb`，无需重编内核。

## 4. 执行结果（已完成，2026-12-24）

GitHub 仓库：`https://github.com/nsby494/firefly-rk3399-android10`（SSH 推送，Actions 全绿）

`build-dtb.yml` 在 ubuntu-22.04 runner 上编译 `rk3399-firefly-android.dtb`，并将产物回传到仓库 `dist/rk-kernel.dtb`（98,420 B，SHA1 `dcad065602673efb4ce478d56de974eb78f34cb0`）。期间修复了三个上游/环境问题：

1. TinkerBoard 内核分支无 `firefly_defconfig` → 自动选择 `tinker_board_2_defconfig`（`kernel/configs/android-10.config` 与 `rk3399.config` 由 make 自动合并）。
2. GCC 10+ 默认 `-fno-common` 导致 4.19 自带 `scripts/dtc` 链接报 `yylloc` 重复定义 → `HOSTCFLAGS=-fcommon`。
3. `rk3399-firefly-android.dts` 未列入上游 `Makefile`，引用了未定义的 `sdio0_bus4` → 按 7.1.2 实测 DTB 在 `apply-dts-fixes.sh` 中补齐 `sdio0-bus4 (2:24..27)` / `sdio0-cmd (2:30)` / `sdio0-clk (2:31)`，并将 `wifi_chip_type` 改为 `ap6356s`。内核 make 目标为 `rockchip/rk3399-firefly-android.dtb`。

最终固件：`output/update.img`（1,581,369,816 B，SHA256 `7fab3f6ac7dd2d4909bfcbde6eaf8799258a49088a1e0e5beb2abd21623fe21b`），由 `./firefly-sdk/repack-update.sh dist/rk-kernel.dtb output` 一键生成。

回验结果：
- RKFW `Check file...OK`，RKAF `UnPack OK!`，13 个分区名/偏移/大小与官方一致
- `super.img` SHA256 `cf130be0…` 与官方完全一致（GMS 原样保留）
- `boot.img` 内核主体（0x800..0x192f008）与官方逐字节一致，仅头部 `second_size` 变化 1 字节（0x59c00 → 0x57200）
- 解包出的 `rk-kernel.dtb` 与 `dist/rk-kernel.dtb` `cmp` 相同：`compatible=rockchip,rk3399-firefly-android`、`wifi_chip_type=ap6356s`、`rt5640@1c=okay`、无 `es8323`
- `rk_afptool.py` 增加可选 C 加速 CRC（约 60 倍），1.4GB 全链路重打包约 1 分钟

## 5. 刷机边界（尚未执行）

- 刷机前保留 `firefly-rk3399-backup/`（2.5 GB 关键分区 + SHA256SUMS），备 TTL 串口线
- 从 7.1.2 跨代到 Android 10 GPT 必须 AndroidTool v2.71 / upgrade_tool v1.49 先 `Erase Flash` 再升级；数据会清空
- 若首轮 Wi-Fi 不工作，可先用离线/有线验证 HDMI、4K 输出、红外与 1080p UI，再迭代 DTB
- 10.0.0.17 目前仍为原厂 7.1.2，未做任何写操作

## 6. 本地手工编译 DTB 的关键约束（2026-12-25 踩坑）

本地用 `clang -E` + `dtc` 手工编译 DTB 时，**必须给 dtc 加 `-@`**（生成 `__symbols__`），否则 U-Boot 给 `dtbo.img` 打 overlay 会失败：

```
ANDROID: fdt overlay failed, ret=-1
...
ERROR: Did not find a cmdline Flattened Device Tree
Android boot failed, error -1.
```

正确命令：
```
clang -E -nostdinc -I arch/arm64/boot/dts/rockchip -I scripts/dtc/include-prefixes \
  -undef -D__DTS__ -x assembler-with-cpp -o /tmp/dtb.pre arch/arm64/boot/dts/rockchip/rk3399-firefly-android.dts
dtc -O dtb -b 0 -@ -i arch/arm64/boot/dts/rockchip -i scripts/dtc/include-prefixes \
  -o rk-kernel.dtb /tmp/dtb.pre
```
内核 `make rockchip/rk3399-firefly-android.dtb` 自带 `-@`，CI 产物（`dist/rk-kernel.dtb`）不受影响。

v3 固件（带 `__symbols__`，DTB 98,637 B，SHA1 `fa91b955…`）：`output/update_v3_20261225.img`（1,581,369,816 B，SHA256 `3fa9c95c8840662b567591e7881a1e44adde6e377def5565278b7152a00fad34`）。

## 7. v4：修正 SDIO0 引脚组（Wi-Fi AP6356S 不出卡的根因）

v3 首启成功（Android 10 桌面、HDMI 1080p、ADB、root 均正常），但 Wi-Fi 打不开：`dhd_wlan_init_gpio: WL_REG_ON=-1` → `failed to power up DHD generic adapter` → `dhd_module_init: Exit err=-19`，`mmc0` 扫描只有 400k→100k 降速、始终无卡。

排查（TTL root shell + `/sys/kernel/debug/pinctrl/*/pinmux-pins`）发现 `fe310000.dwmmc` 把 GPIO2 24/25 复用成了 `sdio0-bus4`（D0/D1），而 GPIO2 20..23 全部 `MUX UNCLAIMED`。对照 7.1.2 DTB（十六进制单元 `0x14..0x17/0x18/0x19`）与 `rk3399-box-rev1.dts`：

| 组 | 正确引脚 | 旧补丁错误值 |
|---|---|---|
| sdio0-bus4 | GPIO2 20..23 (0x14..0x17) | 24..27 |
| sdio0-cmd | GPIO2 24 (0x18) | 30 |
| sdio0-clk | GPIO2 25 (0x19) | 31 |

`apply-dts-fixes.sh` 已修正（含对已生成错误块的自动替换），pinconf 同步为 20mA（`pcfg_pull_up_20ma` / `pcfg_pull_none_20ma`，框体同 rk3399-box-rev1）。WL_REG_ON 仍由 `sdio-pwrseq` 的 `reset-gpios = <&gpio0 10 GPIO_ACTIVE_LOW>` 控制（rfkill 无 poweren gpio 属正常，参考板同样如此）。

v4 固件：`output/update_v4_20261225.img`（= `output/update.img`，1,581,369,816 B，SHA256 `2c35b9342df50a34178764dfebe53bdb1b2d4c1939c8fc7026db930469419e10`），DTB 98,637 B SHA1 `1ddbeac23d9ff37668ab3ad9d33c8e26ec6c0306`（含 `__symbols__`），super SHA256 `cf130be0…` 与官方一致，misc 全 0。单刷 boot：`output/boot_v4_20261225.img`。

另注：当前显示器 EDID 型号 “2491W”，仅通告到 1920x1080@60（256 B EDID 无 4K VIC），所以 `/sys/class/drm/card0-HDMI-A-1/modes` 无 3840x2160 属正常，4K 需换 4K 电视验证。

## 8. v5：补回 gpio-leds（电源指示灯）+ 有线网卡排查结论

### 8.1 电源/用户指示灯（已修）
`rk3399-firefly-android.dts` 完全没有 `gpio-leds` 节点，所以前面板蓝色电源灯不亮。7.1.2 DTB 的 `leds` 节点：`firefly:blue:power` = GPIO2_D3（gpio2 27，高有效，default on），`firefly:yellow:user` = GPIO0_B5（gpio0 13，高有效，default off）。已在 `apply-dts-fixes.sh` 追加 `&pinctrl/leds { led-power(2:27) led-user(0:13) pull_none }` 与 `/ { leds { compatible="gpio-leds" ... } }`，trigger 用通用 `default-on`/`none`（该内核无 Firefly 的 ir-power-click 驱动）。v5 DTB 99,240 B SHA1 `dccfd774…`。

v5 固件：`output/update_v5_20261225.img`（= `update.img`，1,581,369,816 B，SHA256 `e30e17cf3379d9edd923252491dbe94389ca921c4c25ae9b143c5e81b150afe5`），super 哈希 `cf130be0…` 不变，misc 全 0，DTB `cmp` 一致；单刷 boot：`output/boot_v5_20261225.img`。v5 同时包含 v4 的 SDIO 引脚修正。

### 8.2 有线网卡（Ethernet）排查：驱动侧无异常，未检测到 link partner
- `eth0` 存在且 UP，但 `carrier=0` / `NO-CARRIER`；`ip -s link` RX/TX 全 0。
- MDIO 正常：`stmmac-0:00` 与 `:01` 读到 PHY ID `0x001cc915`（Realtek RTL8211x GbE），复位脚 GPIO3_15（gpio-111 `mdio-reset`）out hi 已释放，pinmux rgmii 组 16 个引脚全部归属 `fe300000.ethernet`，外部 125MHz `external-gmac-clock` 与 7.1.2 一致。
- `/proc/config.gz`：`CONFIG_STMMAC_ETH=y`、`CONFIG_DWMAC_ROCKCHIP=y`、**`# CONFIG_REALTEK_PHY is not set`** → 只有 Generic PHY 驱动（24.4s `Generic PHY ... attached`，可用）。
- gmac 节点与 7.1.2 DTB 仅 `rx_delay` 不同（0x11 vs 0x1b，只影响时序余量不影响 link）；官方 PC-PLUS 另有 `snps,force_thresh_dma_mode;` 未加。
- 结论：软件侧 PHY 已识别、复位已释放、链路协商未完成 → 优先怀疑网线/对端交换机端口/PHY 硬件；若确认线和对端正常仍不亮，下一步需在 TinkerBoard 内核打开 `CONFIG_REALTEK_PHY=y` 编一版 boot.img 验证（尚未做）。
- Wi-Fi/蓝牙：用户已更换无线模块、状态未知，暂不处理（v4 的 SDIO 修复仍保留在 v5 中）。

## 9. v6：修正关机变重启（rk808 power-hold gpios）+ 休眠问题定位

### 9.1 关机后自动重启（已修，DTB 级）
现象：菜单 Power off / sys.powerctl=shutdown → 屏幕熄灭 1~2 秒又开机。串口/pstore 日志：
- 有一次关机时内核崩：`kernel BUG at lib/list_debug.c:56!`（list_del corruption in exit_mmap→release_pages，Comm: Binder:212_5，4.19.111 官方内核偶发 bug）→ panic → U-Boot `boot mode: panic` 重启；
- 另外两次关机是干净下电：`rk808 0-001b: System power off` 后 1~2 秒 U-Boot 又启动（`boot mode: None`，冷启动）→ 说明 PMIC 下电后板子被 RK808 重新上电。

根因：Firefly BOX 的 RK808 电源保持电路用 GPIO1_D0 / GPIO1_B5。7.1.2 原厂 DTB 的 rk808 节点有：
`pmic,stby-gpio = <&gpio1 24 GPIO_ACTIVE_LOW>;`（GPIO1_D0）
`pmic,hold-gpio = <&gpio1 13 GPIO_ACTIVE_HIGH>;`（GPIO1_B5）
以及 pinctrl 组 pmic-stby / pmic-hold；官方 Android 10 内核驱动仍读这两个属性（dmesg: `rk808 0-001b: Can not read property pmic,hold-gpio` / `pmic,stby-gpio`），而 TinkerBoard/firefly-android DTS 和官方 PC-PLUS DTB 都没有，导致关机前未释放 hold 线，PMIC 下电后电路把板子重新拉起来。
（同类问题 Linux 主线 2026 有补丁系列 “arm64: dts: rockchip: fix power-off on Firefly-RK3399”，描述完全一致：poweroff drops rails and immediately brings them back up。）

修复：`apply-dts-fixes.sh` 新增 Fix 4 —— rk808 节点补 `pmic,stby-gpio`/`pmic,hold-gpio`，`pinctrl-0 = <&pmic_int_l &pmic_dvs2 &pmic_stby &pmic_hold>`，并追加 `&pinctrl/pmic { pmic-stby(1:24 pull_none) pmic-hold(1:13 pull_none) }`。GPIO1 13/24 在 v5 DTB 里无其它占用，backlight 无 enable-gpios。

v6 固件：`output/update_v6_20261225.img`（= update.img，1,581,369,816 B，SHA256 `3a483801f9eb3137fc88b1b6a7368e9f12b3b89019cab5fbf4222098b7d49dd6`），boot 单刷 `output/boot_v6_20261225.img`（27,573,760 B，SHA256 `a5d8c921baa685512961ce96a2aad2a68443563af22263c5aeebfc29d0f4fdb5`）；DTB 99,546 B SHA1 `0ef91023d3bb9ba02c20612dfeca4e03ba9cb454`（含 __symbols__ 398 项）；super `cf130be0…` 未变、misc 全 0、包内 DTB cmp 一致。

### 9.2 短按电源键“不休眠”（非 DTB，属内核/外设行为）
短按后 Android 层 `mWakefulness=Asleep`、Wake Locks 清空、system_suspend HAL 已 `automatic system suspend enabled`，但 dmesg 无 `PM: suspend entry`、`/sys/power/suspend_stats/success` 不涨。原因链：
- `/sys/kernel/debug/wakeup_sources` 里内核 wakelock `rockchip_otg` 一直 active（active_since 持续增长）；来源 drivers/phy/rockchip/phy-rockchip-inno-usb2.c：检测到 USB SDP/CDP 线（接电脑）就 `wake_lock(&rport->wakelock)`，断开才 unlock —— 为保持 ADB 连接不被休眠掐断的设计。
- SystemSuspend HAL 的自动挂起线程阻塞在 read(`/sys/power/wakeup_count`)（内核 `pm_get_wakeup_count`），因为仍有 wakeup event in progress（inpr>0）→ 永远写不到 `mem` 到 `/sys/power/state`。
- 手动 `echo mem > /sys/power/state` 能进 suspend（`PM: suspend entry (deep)` → 关 CPU1-5），但 40ms 后即 resume（同一 active wake 源导致），`pm_wakeup_irq=79`(gpio0 5)。
- 结论：**USB 线接电脑（ADB）时不会真休眠**；拔掉 USB OTG 线后短按应可正常 suspend（待用户验证）。休眠时 `firefly:blue:power`（default-on）和以太网 PHY 链路灯本来就不会灭，不能以灯判断休眠。另：强行 unbind usb2phy 会触发内核 Oops（otg_sm_work 空指针，panic_on_oops→重启），勿再试。
