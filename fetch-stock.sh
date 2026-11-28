#!/bin/bash
# Suicora: adapted from MIRACLO-Project/android_device_xiaomi_marble@61e96181d1 fetch-stock.sh
# (SPDX Apache-2.0, SPDX-FileCopyrightText: MIRACLO). Changes: stock camera and perf libraries removed.
#
# SPDX-FileCopyrightText: MIRACLO
# SPDX-License-Identifier: Apache-2.0
#
# Downloads Xiaomi's official HyperOS update for the POCO F5 and extracts what
# MIRACLO runs unchanged: the vendor, odm, vendor_dlkm, vendor_boot and dtbo
# images, Google's GKI boot image (and its kernel), and the Qualcomm system
# components listed in Android.bp. Xiaomi's files are never stored in git.
#
# Run from the top of the source tree after building the host tools once:
#   m fsck.erofs   (only if fsck.erofs is not already installed)
#   device/xiaomi/marble/fetch-stock.sh
# To use an update zip you already have: STOCK_LOCAL_ZIP=/path/to/zip ...
# To skip firmware partitions (we never flash them): SKIP_FIRMWARE=1

set -e

STOCK_VERSION="OS3.0.4.0.VMRMIXM"
STOCK_ZIP="marble_global-ota_full-OS3.0.4.0.VMRMIXM-user-15.0-38f732ce3d.zip"
STOCK_URL="https://cdnorg.d.miui.com/${STOCK_VERSION}/${STOCK_ZIP}"

TOP="$(pwd)"
DEVICE_DIR="${TOP}/device/xiaomi/marble"
OUT_DIR="${DEVICE_DIR}/stock"
WORK_DIR="${OUT_DIR}/.work"
FSCK_EROFS="$(command -v fsck.erofs || echo ${TOP}/out/host/linux-x86/bin/fsck.erofs)"
PAYLOAD_EXTRACT="${DEVICE_DIR}/tools/payload_extract.py"

if [ ! -x "${FSCK_EROFS}" ]; then
    echo "fsck.erofs missing; build it once: m fsck.erofs" >&2
    exit 1
fi

mkdir -p "${WORK_DIR}"

# Qualcomm system components taken from the stock system_ext (see Android.bp).
SYSTEM_EXT_FILES="
    app/QtiTelephonyService/QtiTelephonyService.apk
    lib64/vendor.qti.hardware.radio.am@1.0.so
    lib/vendor.qti.hardware.radio.am@1.0.so
    priv-app/QtiTelephony/QtiTelephony.apk
    priv-app/ims/ims.apk
    lib64/libimsmedia_jni.so
    framework/qcrilhook.jar
    etc/permissions/qcrilhook.xml
    etc/permissions/telephony_system-ext_privapp-permissions-qti.xml
    etc/sysconfig/qti_telephony_system_packages_config.xml
"

# Partitions MIRACLO builds itself, or that are not firmware; everything else in the stock
# update is firmware (bootloader, modem, DSP, TrustZone...) and ships in the release.
NOT_FIRMWARE="system system_ext product odm vendor vendor_dlkm system_dlkm mi_ext vbmeta vbmeta_system boot vendor_boot dtbo init_boot recovery"

have_all() {
    [ -f "${OUT_DIR}/VERSION" ] && [ "$(cat "${OUT_DIR}/VERSION")" = "${STOCK_VERSION}" ] || return 1
    [ -f "${OUT_DIR}/fstab.qcom" ] || return 1
    [ -f "${OUT_DIR}/firmware/.done" ] || return 1
    for f in ${SYSTEM_EXT_FILES}; do
        [ -f "${OUT_DIR}/system_ext/${f}" ] || return 1
    done
    return 0
}

if have_all; then
    echo "Stock images for ${STOCK_VERSION} are already there."
    exit 0
fi

if [ -n "${STOCK_LOCAL_ZIP}" ] && [ -f "${STOCK_LOCAL_ZIP}" ]; then
    echo "Using ${STOCK_LOCAL_ZIP}"
    ln -sf "$(realpath "${STOCK_LOCAL_ZIP}")" "${WORK_DIR}/${STOCK_ZIP}"
else
    echo "Downloading ${STOCK_VERSION} from Xiaomi..."
    wget -c -q --show-progress -O "${WORK_DIR}/${STOCK_ZIP}" "${STOCK_URL}"
fi

STOCK_MD5="38f732ce3d3c8724cd0441d663d17b7c"   # published by Xiaomi updates tracker (global OS3.0.4.0.VMRMIXM recovery OTA)
echo "Checking md5 of ${STOCK_ZIP}..."
[ "$(md5sum "${WORK_DIR}/${STOCK_ZIP}" | cut -d" " -f1)" = "${STOCK_MD5}" ] || { echo "MD5 MISMATCH: refusing to continue" >&2; exit 1; }
echo "Extracting partitions with our own extractor (sha256-verified per partition)..."
python3 -I "${PAYLOAD_EXTRACT}" "${WORK_DIR}/${STOCK_ZIP}" "${OUT_DIR}" \
    boot vendor_boot dtbo vendor odm vendor_dlkm vbmeta vbmeta_system
python3 -I "${PAYLOAD_EXTRACT}" "${WORK_DIR}/${STOCK_ZIP}" "${WORK_DIR}" system_ext

mkdir -p "${OUT_DIR}/firmware"
if [ "${SKIP_FIRMWARE:-0}" = 1 ]; then
    # We never flash firmware (abl/xbl/modem...). They only matter for an OTA zip, not for the .img flash set.
    echo "SKIPPED by SKIP_FIRMWARE=1: firmware partitions are not part of the Suicora flash set" > "${OUT_DIR}/firmware/.done"
    echo "Firmware extraction skipped (SKIP_FIRMWARE=1)."
else
    echo "Taking the firmware (bootloader, modem, DSP...)..."
    mkdir -p "${WORK_DIR}/all" "${OUT_DIR}/firmware"
    rm -f "${OUT_DIR}/firmware/"*.img
    python3 -I "${PAYLOAD_EXTRACT}" "${WORK_DIR}/${STOCK_ZIP}" "${WORK_DIR}/all"   # no names = list; firmware extracted below
    FW=$(python3 -I "${PAYLOAD_EXTRACT}" "${WORK_DIR}/${STOCK_ZIP}" "${WORK_DIR}/all" | awk '{print $1}' | grep -v -x -E "$(echo ${NOT_FIRMWARE} | tr " " "|")")
    python3 -I "${PAYLOAD_EXTRACT}" "${WORK_DIR}/${STOCK_ZIP}" "${WORK_DIR}/all" ${FW}
    for img in "${WORK_DIR}/all/"*.img; do
        name="$(basename "${img}" .img)"
        case " ${NOT_FIRMWARE} " in *" ${name} "*) continue ;; esac
        mv "${img}" "${OUT_DIR}/firmware/${name}.img"
    done
    ls "${OUT_DIR}/firmware" | sed 's/^/   firmware: /'
    touch "${OUT_DIR}/firmware/.done"
fi

echo "Taking the Qualcomm system components out of system_ext..."
"${FSCK_EROFS}" --extract="${WORK_DIR}/system_ext" "${WORK_DIR}/system_ext.img" > /dev/null
for f in ${SYSTEM_EXT_FILES}; do
    install -D -m 0644 "${WORK_DIR}/system_ext/${f}" "${OUT_DIR}/system_ext/${f}"
done

echo "Taking the vendor fstab (used by the recovery)..."
"${FSCK_EROFS}" --extract="${WORK_DIR}/vendor" "${OUT_DIR}/vendor.img" > /dev/null
install -m 0644 "${WORK_DIR}/vendor/etc/fstab.qcom" "${OUT_DIR}/fstab.qcom"

echo "${STOCK_VERSION}" > "${OUT_DIR}/VERSION"
rm -rf "${WORK_DIR}"
echo "Done: stock images for ${STOCK_VERSION} are in device/xiaomi/marble/stock"
