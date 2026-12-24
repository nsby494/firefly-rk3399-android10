# BoardConfig for Firefly-RK3399 BOX (rk3399_firefly_box, 4GB RAM / 16GB eMMC)
# Base: Firefly official RK3399_Android10.0_SDK (Firefly-RK3399_Android10.0_git_20211222.7z)
# [Reference only] TinkerBoard-Android/rockchip-android-device-asus-tinker_board_2 @ android10-rk3399

-include vendor/rockchip/rk3399/BoardConfigVendor.mk

CURRENT_SDK_VERSION := android-10.0-mid-rkr14

TARGET_ARCH := arm64
TARGET_ARCH_VARIANT := armv8-a
TARGET_CPU_ABI := arm64-v8a
TARGET_CPU_ABI2 :=
TARGET_CPU_VARIANT := cortex-a53
TARGET_CPU_SMP := true

TARGET_2ND_ARCH := arm
TARGET_2ND_ARCH_VARIANT := armv7-a-neon
TARGET_2ND_CPU_ABI := armeabi-v7a
TARGET_2ND_CPU_ABI2 := armeabi
TARGET_2ND_CPU_VARIANT := cortex-a15

PRODUCT_KERNEL_ARCH := arm64
TARGET_PREBUILT_KERNEL := kernel/arch/arm64/boot/Image
BOARD_PREBUILT_DTBIMAGE_DIR := kernel/arch/arm64/boot/dts/rockchip

# Firefly official Android 10 SDK uses firefly_defconfig + android-10.config + rk3399.config
# and u-boot ./make.sh rk3399. Cross-check (references/CROSSCHECK.md) confirms that
# rk3399-firefly-android is the Android 10 DTS matching this board's hardware;
# rk3399-firefly is the Linux/mainline variant and lacks Android wlan/BT nodes.
PRODUCT_KERNEL_DTS ?= rk3399-firefly-android
PRODUCT_KERNEL_CONFIG ?= firefly_defconfig android-10.config rk3399.config
PRODUCT_UBOOT_CONFIG ?= rk3399

DISPLAY_BUILD_NUMBER := true
SF_PRIMARY_DISPLAY_ORIENTATION := 0
BOARD_AVB_ENABLE := false
BUILD_EMULATOR := false

TARGET_BOARD_PLATFORM := rk3399
TARGET_BOARD_PLATFORM_GPU := mali-t860
BOARD_USE_DRM := true
BOARD_OVERRIDE_RS_CPU_VARIANT_32 := cortex-a53
BOARD_OVERRIDE_RS_CPU_VARIANT_64 := cortex-a53

TARGET_USES_64_BIT_BCMDHD := true
TARGET_USES_64_BIT_BINDER := true

# Product name ends with "_box" -> upstream selects TARGET_BOARD_PLATFORM_PRODUCT=box
BOARD_SENSOR_ST := false
BOARD_SENSOR_MPU_VR := false
BOARD_SENSOR_MPU_PAD := false
BOARD_NFC_SUPPORT := false
BOARD_HAS_GPS := false
BOARD_GRAVITY_SENSOR_SUPPORT := false
BOARD_COMPASS_SENSOR_SUPPORT := false
BOARD_GYROSCOPE_SENSOR_SUPPORT := false
BOARD_PROXIMITY_SENSOR_SUPPORT := false
BOARD_LIGHT_SENSOR_SUPPORT := false
BOARD_PRESSURE_SENSOR_SUPPORT := false
BOARD_TEMPERATURE_SENSOR_SUPPORT := false
BOARD_USB_HOST_SUPPORT := true

# GMS: KEEP AS-IS on the main repack route.
# Official ROC-RK3399-PC-PLUS Android 10 super.img already contains GMS and AP6356S
# firmware; see firefly-sdk/REPACK_ROUTE.md. Do NOT set these to false when using
# the repack route (super.img is reused verbatim). They are only toggles for the
# optional full-source-build route.
# BUILD_WITH_GOOGLE_MARKET := false
# BOARD_USES_GMS := false

# Video: rkvdec + rga for 4K H.265/VP9/H.264 playback, 1080p UI default
BOARD_WIDEVINE_OEMCRYPTO_LEVEL := 3
BOARD_CAMERA_SUPPORT := false
BOARD_SUPPORT_VP9 := true
BOARD_SUPPORT_VP6 := false
BOARD_SHOW_HDMI_SETTING := true
BOARD_HS_ETHERNET := true

DEVICE_MANIFEST_FILE := device/rockchip/$(TARGET_BOARD_PLATFORM)/manifest.xml
ifeq ($(strip $(BOARD_SHOW_HDMI_SETTING)), true)
DEVICE_MANIFEST_FILE := device/rockchip/$(TARGET_BOARD_PLATFORM)/manifest_hdmi.xml
endif

BOARD_USE_SPARSE_SYSTEM_IMAGE := true
ENABLE_CPUSETS := true
WITH_DEXPREOPT := true
ALLOW_MISSING_DEPENDENCIES := true
