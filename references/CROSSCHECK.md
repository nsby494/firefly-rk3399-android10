# TinkerBoard Android 10 vs Firefly 官方 Android 10 SDK — 交叉核对报告

核对对象：目标板 `10.0.0.17`（初代 Firefly-RK3399 BOX，4GB RAM / 16GB eMMC，Android 7.1.2）
核对时间：2026-12-24
基线 A：Firefly 官方 `Firefly-RK3399_Android10.0_git_20211222.7z` + `TeeFirefly/rk3399-android10.0-bundle`（主线）
基线 B：`TinkerBoard-Android/rockchip-android-manifest @ android10-rk3399`（交叉参考）

## 1. 总体结论

**两套基线差异不大，属于同一代 Rockchip RK3399 Android 10 MID SDK 的不同发行版与板级封装，不是架构或驱动代差。**

- 两者 AOSP 同为 `android-10.0.0_r45`（API 29，代号 Q），内核同为 Linux 4.19，U-Boot 同为 Rockchip 2017.09 系列。
- TinkerBoard 的 `BoardConfig.mk` 明确写着 `CURRENT_SDK_VERSION := RK3399_ANDROID10.0_MID_V1.0`（首发版）；Firefly 官方 SDK 为 `RK: android-10.0-mid-rkr14`（2021-12-27 更新版），主要是 Rockchip 后续对 OTA、camera、Wi-Fi firmware、PMU、HDMI、sensor 的优化与 bugfix（见 Firefly 论坛 topic/9750、topic/9497）。
- 最重要的交叉核对收获：**TinkerBoard 内核自带 4 个 Firefly DTS，其中 `rk3399-firefly-android.dts` 的硬件节点与 10.0.0.17 实测 `/proc/device-tree` 几乎逐项吻合**，可作为等待官方 SDK 下载期间的可信硬件参照和补丁基准。

## 2. 分层差异对照

| 层面 | Firefly 官方 Android 10 SDK（主线） | TinkerBoard Android 10（参考） | 差异评估 |
|---|---|---|---|
| AOSP | `android-10.0.0_r45` | `android-10.0.0_r45`（`QP1A`，API 29） | **一致** |
| Rockchip SDK | `android-10.0-mid-rkr14`（2021-12） | `RK3399_ANDROID10.0_MID_V1.0`（2021 上半年） | 小版本差，rkr14 更新 |
| 内核 | Linux 4.19；`firefly_defconfig android-10.config rk3399.config` | Linux 4.19.111；`tinker_board_2_defconfig android-10.config rk3399.config`（最后提交 2021-11-05） | 同源，defconfig 不同 |
| U-Boot | `./make.sh rk3399` | `./make.sh tinker_board_2`；仓库同时含 `firefly-rk3399_defconfig` | 同源，配置名不同 |
| 源码分发 | 5 个 7z 分卷（Google Drive / 百度网盘，提取码 1234）+ 1.4GB GitLab bundle（`0~9.bundle` + `update`） | GitHub 组织下 723 个仓库，单 remote，`repo sync` 直取 | **分发方式差异最大**；内容同源 |
| 板级目录 | `device/rockchip/rk3399/`、`device/rockchip/common/` | `device/asus/tinker_board_2/`、`device/rockchip/common`(=`rockchip-android-device-rockchip-rksdk`) | 板级目录不同，公共层同源 |
| 编译打包 | `./FFTools/make.sh -d <dts> -l <product>-userdebug` + `./FFTools/mkupdate/mkupdate.sh`；改内核后需 `./mkimage.sh` | `build.sh` 调 `make ARCH=arm64 $KERNEL_DTS.img` + AOSP `make` | 同套 Rockchip 工具链思路 |
| 官方支持板型 | ROC-RK3399-PC-PLUS/Pro、AIO-3399J、AIO-3399C（**不含初代 BOX 成品固件**；但文档列出 `PRODUCT_TYPE: rk3399_firefly`） | Tinker Board 2/2S（**不含 Firefly 成品固件**） | 都需新增 `rk3399_firefly_box` 产品 |
| 分区表 | 官方 GPT 布局，`super` 约 3.1GB（含 GMS） | `parameter.txt` 同样 GPT，`super = 0x00614000`（约 3.05GB） | 分区偏移一致；本适配为无 GMS 缩至 `0x00500000`（约 2.5GB） |

## 3. 内核 DTS 与实测硬件逐项核对

设备实测（ADB 只读）：
- `compatible = rockchip,rk3399-firefly, rockchip,rk3399`
- `model = Firefly-RK3399 Board BOX (Android)`

TinkerBoard 内核 `android10-rk3399` 分支中共有 4 个 Firefly DTS：
1. `rk3399-firefly-android.dts`（1099 行，`compatible = rockchip,rk3399-firefly-android`）—— **Android 10 对应板型，硬件高度吻合**
2. `rk3399-firefly.dts`（771 行，`compatible = firefly,firefly-rk3399`）—— Linux/主线风格，无 Android wlan-platdata/BT 节点，**不适用于 Android 10**
3. `rk3399-firefly-linux.dts`
4. U-Boot 侧 `arch/arm/dts/rk3399-firefly.dts` + `configs/firefly-rk3399_defconfig`

| 硬件项 | 设备 `/proc/device-tree` 实测 | `rk3399-firefly-android.dts` | 核对 |
|---|---|---|---|
| PMIC | `i2c@ff3c0000/pmic@1b` = `rockchip,rk808` | `&i2c0` → `rk808: pmic@1b` | ✅ 一致 |
| VDD_CPU_B / VDD_GPU | `i2c@ff3c0000/syr827@40`、`syr828@41` | `&i2c0` → `syr827@40`、`syr828@41` | ✅ 一致 |
| 音频 Codec | `i2c@ff110000/rt5640@1c` = `realtek,rt5640` | `&i2c1` → `rt5640@1c` | ✅ 一致 |
| USB PD / 触摸 / 传感器 | `i2c@ff3d0000`：`fusb302@22`、`gsl3680@41`(`gslX680`)、`mpu@68`(`mpu6050`) | `&i2c4`：fusb302、gsl3680(`gslX680-pad`)、mpu6050 | ✅ 基本一致，触摸 compatible 字符串需留意 |
| 以太网 | `phy-mode = rgmii` | `phy-mode = "rgmii"` | ✅ 一致 |
| VDD_LOG | `vdd-log` = `pwm-regulator` | `vdd_log: vdd-log` = `pwm-regulator`，min 800mV / max 1000mV | ✅ 一致 |
| HDMI / VOP | `hdmi@ff940000` = `rockchip,rk3399-dw-hdmi`；`vop@ff8f0000`、`vop@ff900000`；`display-subsystem/route/route-hdmi` = okay | `&hdmi` = okay；`&vopb`/`&vopl`；`route_hdmi` | ✅ 一致 |
| 硬解 / 缩放 | `rkvdec@ff660000`、`vpu_service@ff650000`、`rga@ff680000`、`iep@ff670000` | 内核 4.19 公版驱动支持 | ✅ 一致（4K H.265/VP9 硬解基础具备） |
| **Wi-Fi** | `wireless-wlan/wifi_chip_type = ap6356s` | `wifi_chip_type = "ap6354"` | ❌ **必须修正为 ap6356s** |
| root compatible | `rockchip,rk3399-firefly` | `rockchip,rk3399-firefly-android` | ⚠️ 字符串不同，不影响启动；U-Boot 传 dtb 名需与所选 DTS 一致 |

另外设备实测输入设备含 `Compx 2.4G Receiver`（USB 无线键鼠，电视遥控/键鼠输入），以及 `rockchip,rt5640-codec Headphone Jack`、`rk29-keypad`，均属标准驱动，无需额外 DTS 改动。

## 4. 交叉核对产出的修正项

1. **DTS 选择**：`BoardConfig.mk` 与 `build-firefly-box.sh` 统一优先 `rk3399-firefly-android`（Android 板型），**不要选 `rk3399-firefly`**（那是 Linux 版 DTS，缺 Android wlan/BT 节点）。
2. **Wi-Fi 补丁**：将 `wifi_chip_type = "ap6354"` 改为 `"ap6356s"`；已从 10.0.0.17 的 `/system/etc/firmware/` 只读提取 `nvram_ap6356s.txt`、`fw_bcm40181a2.bin`、`fw_bcm40181a2_apsta.bin`、`bcm40183b2.hcd` 到 `firefly-sdk/firmware-ap6356s/`（附 SHA256），补丁脚本 `firefly-sdk/patches/apply-dts-fixes.sh` 会自动改 DTS 并同步固件到 SDK 目录。实测脚本幂等、可重复运行。
3. **分区表**：沿用 TinkerBoard/官方 GPT 分区偏移，仅将 `super` 从 `0x00614000` 缩为 `0x00500000`（无 GMS），userdata 起点 `0x00660c00`（约 11.4GB）。
4. **无需从 TinkerBoard 移植任何驱动或框架**：仅作 DTS 硬件节点与编译参数核对，主线仍为 Firefly 官方 SDK。

## 5. 风险与边界

- 本次核对仅比较了公开源码、Firefly 官方文档与设备只读属性；**尚未拿到官方 7z 分卷，无法逐文件 diff 官方 SDK 与 TinkerBoard 的 723 个仓库**。待 SDK 下载后，应重点比对 `kernel/arch/arm64/boot/dts/rockchip/rk3399-firefly-android.dts` 与 `device/rockchip/rk3399/AndroidProducts.mk`。
- 官方 Android 10 与 7.1 的显示驱动有改动（Firefly 论坛 topic/9497 明确指出 7.1 的 DTS 不能直接拷到 Android 10），因此**不可把 7.1.2 备份里的 DTS 直接搬来**，只能以 Android 10 内核 DTS 为起点按上表微调。
