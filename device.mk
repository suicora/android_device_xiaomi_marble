# SPDX-License-Identifier: Apache-2.0
# Suicora marble device.mk. DRAFT, never built. Minimal by design: hardware compatibility only.
# Reference: MIRACLO-Project/android_device_xiaomi_marble@61e96181d1 (Apache-2.0). No performance
# properties, no extra apps, no stock camera, no features are carried over.
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base_telephony.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/virtual_ab_ota.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/emulated_storage.mk)

PRODUCT_SHIPPING_API_LEVEL := 33
PRODUCT_EXTRA_VNDK_VERSIONS := 32
PRODUCT_USE_DYNAMIC_PARTITIONS := true
PRODUCT_BUILD_SUPER_PARTITION := true
PRODUCT_BUILD_VENDOR_BOOT_IMAGE := false
PRODUCT_AAPT_CONFIG := normal
PRODUCT_AAPT_PREF_CONFIG := xxhdpi
PRODUCT_CHARACTERISTICS := nosdcard

# A/B updates
PRODUCT_PACKAGES += checkpoint_gc otapreopt_script update_engine update_engine_sideload update_verifier
AB_OTA_POSTINSTALL_CONFIG += \
    RUN_POSTINSTALL_system=true \
    POSTINSTALL_PATH_system=system/bin/otapreopt_script \
    FILESYSTEM_TYPE_system=erofs \
    POSTINSTALL_OPTIONAL_system=true
PRODUCT_PACKAGES_DEBUG += update_engine_client

# Qualcomm telephony: system side of the stock vendor's radio and IMS (5G, VoLTE, VoWiFi).
# Sources: CLO vendor/codeaurora/commonsys/telephony (pinned in the manifest); the apps and libs
# are imported unchanged from the stock firmware by fetch-stock.sh (see Android.bp).
PRODUCT_PACKAGES += \
    extphonelib extphonelib.xml ims-ext-common ims_ext_common.xml \
    qti-telephony-hidl-wrapper qti_telephony_hidl_wrapper.xml qti-telephony-utils qti_telephony_utils.xml \
    QtiTelephonyService vendor.qti.hardware.radio.am@1.0 \
    QtiTelephony QtiIms qcrilhook qcrilhook.xml \
    telephony_system-ext_privapp-permissions-qti.xml qti_telephony_system_packages_config.xml \
    libimsmedia_jni

# Xiaomi's stock ims.apk calls android.telephony.TelephonyBaseUtilsStub.isMiuiRom(), a class that exists
# only in Xiaomi's framework.jar. This shim answers "not MIUI"; it must be on the boot classpath.
PRODUCT_PACKAGES += xiaomi-telephony-stub
PRODUCT_BOOT_JARS += xiaomi-telephony-stub

# Device overlays (display cutout, VoLTE/VT/WFC capability, IMS package). No Wi-Fi hotspot overlay: the
# SoftAP capabilities (SAE/11ax/5 GHz/ACS) are not verified for this vendor; add them from measured data.
PRODUCT_PACKAGES += MarbleFrameworksOverlay MarbleTelephonyOverlay MarbleSettingsOverlay

# Google services (vendor/gms, pinned in gms.mk / FEATURES.md); set SUICORA_WITH_GMS := false to build without
SUICORA_WITH_GMS ?= true
ifeq ($(SUICORA_WITH_GMS),true)
$(call inherit-product-if-exists, device/xiaomi/marble/gms.mk)
else
# Without Google services AOSP's WebView is needed (media_product.mk, which would add it, is not inherited here). With Google services
# Chrome-Stub/WebViewGoogle-Stub override it and WebViewGoogle (gms.mk) is the provider.
PRODUCT_PACKAGES += webview
endif

# Indian model (marblein) has no NFC/eSE chip: mark the features unavailable on that SKU.
PRODUCT_PACKAGES += suicora-no-nfc-marblein

# Device init fixes (Indian-model NFC/eSE HAL crash loops)
PRODUCT_COPY_FILES += \
    device/xiaomi/marble/init/init.marble.suicora.rc:$(TARGET_COPY_OUT_SYSTEM_EXT)/etc/init/init.marble.suicora.rc

# Stock GKI boot image is used unmodified for the first boot (BoardConfig.mk, BOARD_PREBUILT_BOOTIMAGE)

# Stock marble display configuration: brightness (nits) map and high brightness mode (see Android.bp).
PRODUCT_PACKAGES += marble_display_id_4630946370515662722 marble_display_id_4630946480857061762

# Media volume steps. The stock vendor build.prop sets ro.config.media_vol_steps=150 / media_vol_default=100 (Xiaomi's
# framework hides that behind a 15-step UI; AOSP shows 150 real steps, which needs far too many presses). Alarm and
# system streams already use 15. init loads build.prop in the order system, system_ext, vendor, odm, product and a later
# file overrides an earlier one, so this must live in the PRODUCT partition to win over the vendor value.
# The volume CURVES (index percent -> dB, audio_policy_engine_*) and all gain/calibration/protection files are untouched:
# a step is the same share of the range as before; 10 of 15 is the stock default of 100 of 150.
PRODUCT_PRODUCT_PROPERTIES += \
    ro.config.media_vol_steps=15 \
    ro.config.media_vol_default=10

# Default SMS/MMS application. AOSP's own product makefiles include it (aosp_product.mk), the minimal Suicora product did
# not, so no activity resolved smsto: and SMS could not be composed. frameworks config_defaultSms is
# com.android.messaging, so this module also becomes the default SMS role holder. Nothing else is added.
PRODUCT_PACKAGES += messaging

# Suicora boot animation (owner-provided finished design, used byte-for-byte: 1080x2400, 30 fps, STORED entries as
# Android requires, part0 plays once, part1 loops until boot completes so it adds no delay).
# A17 BootAnimation::findBootAnimationFile tries /apex/com.android.bootanimation/etc, then /product/media (this file),
# /oem/media, /system/media. This build has no APEX copy and no /system/media zip, so /product/media is the one that is found.
# ro.boot.theme is unset, so the -dark variant is not requested. Do not recompress or edit the zip.
PRODUCT_COPY_FILES += \
    device/xiaomi/marble/bootanimation/bootanimation.zip:$(TARGET_COPY_OUT_PRODUCT)/media/bootanimation.zip

# Suicora default wallpaper (owner-provided image, shipped byte-for-byte, 900x2000 JPEG, scaled by Android to the panel).
# WallpaperManager.openRawDefaultWallpaper reads the file named by ro.config.wallpaper first, then falls back to the built-in
# resource, for both the home and the lock screen. Product properties override vendor ones and the stock vendor/odm set none.
# It applies to a user who has not chosen a wallpaper yet (first boot); an existing wallpaper in /data is kept.
PRODUCT_COPY_FILES += \
    device/xiaomi/marble/wallpaper/default_wallpaper.jpg:$(TARGET_COPY_OUT_PRODUCT)/media/default_wallpaper.jpg
PRODUCT_PRODUCT_PROPERTIES += \
    ro.config.wallpaper=/product/media/default_wallpaper.jpg

# Bluetooth profiles (Alpha 6). Since Android 15 the Bluetooth module enables a profile only when its
# bluetooth.profile.<name>.enabled property is true; the stock vendor sets just asha.central, so Alpha 4
# ran with only GATT + HEARING_AID (no A2DP/HFP/AVRCP -> no Bluetooth audio). Same set as AOSP's cuttlefish phone.
# a2dp offload is advertised by the stock vendor HAL (A2dpOffloadEnabled: true) and is not touched here.
PRODUCT_PRODUCT_PROPERTIES += \
    bluetooth.profile.a2dp.source.enabled=true \
    bluetooth.profile.avrcp.target.enabled=true \
    bluetooth.profile.gatt.enabled=true \
    bluetooth.profile.hfp.ag.enabled=true \
    bluetooth.profile.hid.host.enabled=true \
    bluetooth.profile.hid.device.enabled=true \
    bluetooth.profile.map.server.enabled=true \
    bluetooth.profile.opp.enabled=true \
    bluetooth.profile.pan.nap.enabled=true \
    bluetooth.profile.pan.panu.enabled=true \
    bluetooth.profile.pbap.server.enabled=true

# Goodix fingerprint sensor input device ("uinput-goodix"): device-specific key layout that leaves KEY_SELECT (353) unmapped, so the
# sensor's key press no longer becomes DPAD_CENTER and activates the focused Launcher3 icon after an unlock. Found by device name
# in /system_ext/usr/keylayout; Generic.kl is unchanged. See keylayout/uinput-goodix.kl.
PRODUCT_COPY_FILES += \
    device/xiaomi/marble/keylayout/uinput-goodix.kl:$(TARGET_COPY_OUT_SYSTEM_EXT)/usr/keylayout/uinput-goodix.kl

# Dolby Vision decoders. The stock vendor lists c2.dolby.decoder.hevc(.secure) only in the *_ukee_vendor codec XMLs,
# which MIUI's patched parser appends; AOSP reads just media_codecs<variant>.xml. A ro. property set from build.prop
# wins over the vendor init's later setprop of the plain "_ukee" variant.
PRODUCT_PRODUCT_PROPERTIES += \
    ro.media.xml_variant.codecs=_ukee_vendor \
    ro.media.xml_variant.codecs_performance=_ukee_vendor

# MIUI Camera (Evolution X pins, imported by suicora scripts/import-miuicamera.sh; replaces AOSP Camera2).
# Its BoardConfig is deliberately not included: it adds vendor sepolicy for every platform_app, and the stock vendor
# policy is not rebuilt. Its system properties are set here instead.
$(call inherit-product, device/xiaomi/miuicamera-marble/device.mk)
PRODUCT_SYSTEM_PROPERTIES += \
    ro.com.google.lens.oem_camera_package=com.android.camera \
    persist.vendor.camera.privapp.list=com.android.camera \
    ro.miui.notch=1 \
    ro.miui.ui.version.code=816 \
    ro.miui.ui.version.name=V816
