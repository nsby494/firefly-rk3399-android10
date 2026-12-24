# Product definition for Firefly-RK3399 BOX (TV use, AOSP 10, GMS kept as-is)
# Base: Firefly official RK3399_Android10.0_SDK (android-10.0-mid-rkr14 / AOSP 10.0.0_r45)
# Place this file in: device/rockchip/rk3399/rk3399_firefly_box.mk

PRODUCT_SHIPPING_API_LEVEL := 29

include device/rockchip/common/build/rockchip/DynamicPartitions.mk
include device/rockchip/common/BoardConfig.mk

$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base.mk)
$(call inherit-product, device/rockchip/common/device.mk)

BOARD_USERDATAIMAGE_FILE_SYSTEM_TYPE := ext4
PRODUCT_BOOT_DEVICE := fe330000.sdhci,fe320000.dwmmc

PRODUCT_CHARACTERISTICS := tv
PRODUCT_NAME := rk3399_firefly_box
PRODUCT_DEVICE := rk3399_firefly_box
PRODUCT_BRAND := Firefly
PRODUCT_MODEL := Firefly-RK3399 BOX
PRODUCT_MANUFACTURER := Firefly
PRODUCT_AAPT_PREF_CONFIG := xhdpi

# GMS: keep official firmware / official SDK defaults (user decision: do NOT strip).
# Main route reuses official super.img verbatim; see firefly-sdk/REPACK_ROUTE.md.
# BUILD_WITH_GOOGLE_MARKET := false

# 1080p UI default (matches current 7.1.2: density=240, framebuffer=1920x1080).
# 4K video playback uses rkvdec and needs NO 4K UI. Firefly docs: 4K UI needs
# persist.vendor.framebuffer.main=3840x2160@25, caps at ~25Hz, not recommended.
# Uncomment only if 4K desktop UI is explicitly wanted:
# PRODUCT_PROPERTY_OVERRIDES += persist.vendor.framebuffer.main=3840x2160@25

PRODUCT_PROPERTY_OVERRIDES += \
    ro.sf.lcd_density=240 \
    ro.rk.hdmi_enable=true \
    sys.hwc.device.primary=HDMI-A \
    ro.adb.secure=0 \
    persist.sys.boot.check=false \
    keyguard.no_require_sim=true \
    ro.setupwizard.mode=DISABLED \
    dalvik.vm.heapsize=512m \
    window.animation_duration_scale=0.5
