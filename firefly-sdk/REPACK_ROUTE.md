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

## 4. 执行顺序（下一步）

1. 编译/生成适配 `rk3399_firefly_box` 的 `rk-kernel.dtb`（基于 `references/rk3399-firefly-android.dts` + `apply-dts-fixes.sh` 的 AP6356S 补丁；可由 GitHub Actions 内核编译或群晖完成）
2. `repack-boot.py replace-dtb unpacked/android/Image/boot.img <new.dtb> unpacked/android/Image/boot.img`
3. `cp unpacked/android/Image/parameter.txt unpacked/android/parameter.txt`，用 `rk_afptool.py pack unpacked/android unpacked/rkfw/rom.img` 重打包
4. `rk_update_image.py pack unpacked/rkfw <out>/update.img`
5. 校验：`rk_update_image.py unpack` → `rk_afptool.py unpack`  CRC OK、分区列表完整、DTB 兼容串为 `rockchip,rk3399-firefly`

## 5. 刷机边界（尚未执行）

- 刷机前保留 `firefly-rk3399-backup/`（2.5 GB 关键分区 + SHA256SUMS），备 TTL 串口线
- 从 7.1.2 跨代到 Android 10 GPT 必须 AndroidTool v2.71 / upgrade_tool v1.49 先 `Erase Flash` 再升级；数据会清空
- 若首轮 rtl8723du 与 AP6356S 差异导致 Wi-Fi 不工作，可先用离线/有线验证 HDMI、4K 输出、红外与 1080p UI，再迭代 DTB
- 10.0.0.17 目前仍为原厂 7.1.2，未做任何写操作
