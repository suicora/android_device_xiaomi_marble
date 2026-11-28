#
# Suicora: POCO F5 (marble) board config. DRAFT, never built.
# Derived from MIRACLO-Project/android_device_xiaomi_marble@61e96181d1 (SPDX Apache-2.0,
# SPDX-FileCopyrightText: MIRACLO). Modified: features, release-key block and branding removed.
# Architecture: stock vendor/odm/vendor_dlkm/vendor_boot/dtbo + stock GKI boot image, built system/system_ext/product.
#
#
# SPDX-FileCopyrightText: Suicora
# SPDX-License-Identifier: Apache-2.0
#

DEVICE_PATH := device/xiaomi/marble

# Xiaomi's stock images, fetched by fetch-stock.sh (not kept in git)
MARBLE_STOCK := $(DEVICE_PATH)/stock

# Architecture
TARGET_ARCH := arm64
TARGET_ARCH_VARIANT := armv8-2a-dotprod
TARGET_CPU_ABI := arm64-v8a
TARGET_CPU_VARIANT := generic

TARGET_2ND_ARCH := arm
TARGET_2ND_ARCH_VARIANT := armv8-2a
TARGET_2ND_CPU_ABI := armeabi-v7a
TARGET_2ND_CPU_ABI2 := armeabi
TARGET_2ND_CPU_VARIANT := generic

# Platform
TARGET_BOARD_PLATFORM := taro
TARGET_BOOTLOADER_BOARD_NAME := taro
TARGET_NO_BOOTLOADER := true

# boot.img: Google's GKI boot image from the stock firmware (the android12-5.10
# kernel with Google's generic ramdisk), header v4, no init_boot.
BOARD_BOOT_HEADER_VERSION := 4
BOARD_KERNEL_PAGESIZE := 4096

# First boot: the UNMODIFIED stock Xiaomi GKI boot image (extracted by fetch-stock.sh).
# A self-built Google android12-5.10-lts kernel replaces it only after this baseline boots.
BOARD_PREBUILT_BOOTIMAGE := $(MARBLE_STOCK)/boot.img
# There is no separate kernel binary: the kernel lives inside the prebuilt boot image. Without this, AOSP expects
# $(PRODUCT_OUT)/kernel (build/make/core/Makefile INSTALLED_KERNEL_TARGET) for its VINTF kernel check and fails.
# With it the check reads the kernel version/config out of the prebuilt boot image instead.
TARGET_NO_KERNEL := true
BOARD_BOOTIMAGE_PARTITION_SIZE := 201326592

# Recovery: Android's recovery from this tree (adb sideload of Suicora's signed updates, factory
# reset, reboot), built with the ROM for the recovery partition. Like Xiaomi's recovery.img it is
# a header v4 image with no kernel: the phone starts it with the boot partition's kernel.
TARGET_NO_RECOVERY := false
BOARD_USES_RECOVERY_AS_BOOT := false
BOARD_RECOVERYIMAGE_PARTITION_SIZE := 104857600
TARGET_RECOVERY_FSTAB := device/xiaomi/marble/stock/fstab.qcom
TARGET_RECOVERY_PIXEL_FORMAT := RGBX_8888
TARGET_RECOVERY_UI_MARGIN_HEIGHT := 100

# Stock images used as they are
BOARD_PREBUILT_VENDORIMAGE := $(MARBLE_STOCK)/vendor.img
BOARD_PREBUILT_ODMIMAGE := $(MARBLE_STOCK)/odm.img
BOARD_PREBUILT_VENDOR_DLKMIMAGE := $(MARBLE_STOCK)/vendor_dlkm.img

TARGET_COPY_OUT_VENDOR := vendor
TARGET_COPY_OUT_ODM := odm
TARGET_COPY_OUT_VENDOR_DLKM := vendor_dlkm
TARGET_COPY_OUT_SYSTEM_EXT := system_ext
TARGET_COPY_OUT_PRODUCT := product

BOARD_USES_VENDORIMAGE := true
BOARD_USES_ODMIMAGE := true
BOARD_USES_VENDOR_DLKMIMAGE := true

# Suicora's own partitions
BOARD_SYSTEMIMAGE_FILE_SYSTEM_TYPE := erofs
BOARD_SYSTEM_EXTIMAGE_FILE_SYSTEM_TYPE := erofs
BOARD_PRODUCTIMAGE_FILE_SYSTEM_TYPE := erofs
TARGET_USERIMAGES_USE_EXT4 := true
TARGET_USERIMAGES_USE_F2FS := true
BOARD_USES_METADATA_PARTITION := true
BOARD_FLASH_BLOCK_SIZE := 262144

# Super: 9 GiB on the device; one 8 GiB group (virtual A/B keeps one slot in super)
BOARD_SUPER_PARTITION_SIZE := 9663676416
BOARD_SUPER_PARTITION_GROUPS := qti_dynamic_partitions
BOARD_QTI_DYNAMIC_PARTITIONS_SIZE := 8589934592
BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST := \
    system system_ext product vendor odm vendor_dlkm

# A/B
AB_OTA_UPDATER := true
AB_OTA_PARTITIONS := \
    boot \
    dtbo \
    odm \
    product \
    system \
    system_ext \
    vbmeta \
    vbmeta_system \
    vendor \
    vendor_boot \
    vendor_dlkm

# Verified boot: vbmeta covers boot, dtbo, vendor_boot and the stock vendor
# images; vbmeta_system covers Suicora's system partitions (the stock fstab
# mounts them with avb=vbmeta_system). The stock images keep Xiaomi's and
# Google's signatures, so verification is turned off in vbmeta (flags 3); the
# device runs with an unlocked bootloader.
BOARD_AVB_ENABLE := true
BOARD_AVB_MAKE_VBMETA_IMAGE_ARGS += \
    --include_descriptors_from_image $(MARBLE_STOCK)/vendor_boot.img \
    --include_descriptors_from_image $(MARBLE_STOCK)/dtbo.img \
    --flags 3

BOARD_AVB_VBMETA_SYSTEM := system system_ext product
BOARD_AVB_VBMETA_SYSTEM_KEY_PATH := external/avb/test/data/testkey_rsa2048.pem
BOARD_AVB_VBMETA_SYSTEM_ALGORITHM := SHA256_RSA2048
# Rollback index of vbmeta_system. NOT the build timestamp: 1780617600 (2026-06-05) is higher than stock OS3.0.4.0 (1777593600) and
# than the installed Evolution X (1769904000, which demonstrably boots on this phone). If the bootloader stores rollback indexes
# even with verification disabled (vbmeta flags 3), a higher value could lock out every other ROM and the rollback images.
# 1769904000 is the value of the ROM known to boot here. AVB verification is disabled in this build, so this weakens nothing
# that is enforced; see SECURITY.md. Raise it only together with a signed, verified-boot release.
BOARD_AVB_VBMETA_SYSTEM_ROLLBACK_INDEX := 1769904000
# Xiaomi's root vbmeta assigns location 1 to recovery and 2 to vbmeta_system.
BOARD_AVB_VBMETA_SYSTEM_ROLLBACK_INDEX_LOCATION := 2

# VINTF: the framework also accepts the Qualcomm vendor HALs the stock vendor
# declares (the same matrix CLO's QSSI uses).
DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE := \
    vendor/qcom/opensource/core-utils/vendor_framework_compatibility_matrix.xml

# Bluetooth: Qualcomm's stack (the stock vendor runs the QTI Bluetooth HALs)
BOARD_HAVE_BLUETOOTH := true
BOARD_HAVE_BLUETOOTH_QCOM := true

# SELinux: Qualcomm's system_ext and product policy, as in CLO's QSSI. It labels
# the Qualcomm system services the stock vendor talks to (telephony, perf, ...).
SYSTEM_EXT_PUBLIC_SEPOLICY_DIRS += device/qcom/sepolicy/generic/public
SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS += device/qcom/sepolicy/generic/private
SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS += device/xiaomi/marble/sepolicy/compat
PRODUCT_PUBLIC_SEPOLICY_DIRS += device/qcom/sepolicy/generic/product/public
PRODUCT_PRIVATE_SEPOLICY_DIRS += device/qcom/sepolicy/generic/product/private
BOARD_SYSTEM_EXT_SEPOLICY_PREBUILT_DIRS := device/qcom/sepolicy/generic
BOARD_PRODUCT_SEPOLICY_PREBUILT_DIRS := device/qcom/sepolicy/generic/product

# Qualcomm telephony apps from the stock firmware (com.qti.phone, the IMS
# service) get their stock SELinux domain, unless CLO's policy already has them.
ifeq ($(shell grep -rqs "name=com.qti.phone" device/qcom/sepolicy && echo found),)
SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS += device/xiaomi/marble/sepolicy/qtiphone
endif
ifeq ($(shell grep -rqs "name=org.codeaurora.ims" device/qcom/sepolicy && echo found),)
SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS += device/xiaomi/marble/sepolicy/ims
endif


# The stock firmware images (device/xiaomi/marble/stock/firmware, from fetch-stock.sh) are
# updated with the system, as on stock.
AB_OTA_PARTITIONS += $(patsubst %.img,%,$(notdir $(wildcard $(MARBLE_STOCK)/firmware/*.img)))
