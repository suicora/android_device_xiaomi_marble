#!/bin/bash
# Suicora: adapted from MIRACLO-Project/android_device_xiaomi_marble@61e96181d1 fetch-stock.sh
# (SPDX Apache-2.0, SPDX-FileCopyrightText: MIRACLO). Changes: stock camera and perf libraries removed,
# dependency-free extractor, firmware never extracted, full-inventory verification.
#
# SPDX-FileCopyrightText: MIRACLO
# SPDX-License-Identifier: Apache-2.0
#
# EMERGENCY FALLBACK. The first build uses the stock/ directory that was extracted and verified on the owner's
# computer and uploaded (see BUILD.md); this script is only for rebuilding that directory from Xiaomi's OTA.
# It refuses to run unless you ask for it explicitly, and it accepts its own result only if every produced file
# matches the checksum list of the verified set:
#
#   ALLOW_FALLBACK_FETCH=1 STOCK_SUMS=/path/to/stock-SHA256SUMS device/xiaomi/marble/fetch-stock.sh
#   (optional) STOCK_LOCAL_ZIP=/path/to/the/OTA.zip to avoid the download
#
# Needs a host `fsck.erofs` (distro package erofs-utils, or `m fsck.erofs` after `lunch` of a real target).

set -euo pipefail

[ "${ALLOW_FALLBACK_FETCH:-0}" = 1 ] || { echo "fetch-stock.sh is an emergency fallback; read its header. Set ALLOW_FALLBACK_FETCH=1 to run it." >&2; exit 2; }
: "${STOCK_SUMS:?STOCK_SUMS must point to the verified stock-SHA256SUMS file (or, with ESTABLISH_BASELINE=1, to where the new one is written)}"
# ESTABLISH_BASELINE=1: the original stock-SHA256SUMS is lost. Rebuild the set from the OTA, whose own SHA-256 below is the
# recorded trust anchor (and whose per-partition payload hashes are checked by payload_extract.py), then WRITE a new
# manifest and re-verify the directory against it. The result is a NEW baseline, labelled as such in BASELINE.txt.
if [ "${ESTABLISH_BASELINE:-0}" = 1 ]; then
    [ ! -e "${STOCK_SUMS}" ] || { echo "ESTABLISH_BASELINE=1 refuses to overwrite an existing ${STOCK_SUMS}" >&2; exit 2; }
else
    [ -f "${STOCK_SUMS}" ] || { echo "STOCK_SUMS file not found: ${STOCK_SUMS}" >&2; exit 2; }
fi

STOCK_VERSION="OS3.0.4.0.VMRMIXM"
STOCK_ZIP="marble_global-ota_full-OS3.0.4.0.VMRMIXM-user-15.0-38f732ce3d.zip"
STOCK_URL="https://cdnorg.d.miui.com/${STOCK_VERSION}/${STOCK_ZIP}"
STOCK_SHA256="2f43fa4f62137c4fa9cfc2148532f7a051d4ff503c91cbb5c0e3d0d0a985aa09"

DEVICE_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_DIR="${DEVICE_DIR}/stock"
WORK_DIR="${DEVICE_DIR}/.stock-work"
FSCK_EROFS="$(command -v fsck.erofs || echo "${ANDROID_BUILD_TOP:-$PWD}/out/host/linux-x86/bin/fsck.erofs")"
PAYLOAD_EXTRACT="${DEVICE_DIR}/tools/payload_extract.py"
IKCONFIG="${DEVICE_DIR}/tools/extract_ikconfig.py"
[ -x "${FSCK_EROFS}" ] || { echo "fsck.erofs not found (install erofs-utils or run: m fsck.erofs)" >&2; exit 1; }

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

# The complete inventory check: the set of files must be EXACTLY the verified set, and every hash must match.
verify_inventory() { # dir
    local d="$1" listed found
    listed=$(awk '{print $2}' "${STOCK_SUMS}" | sort)
    found=$(cd "${d}" && find . -type f | sort)
    [ "${listed}" = "${found}" ] || { echo "INVENTORY MISMATCH between ${d} and ${STOCK_SUMS}:" >&2
        diff <(echo "${listed}") <(echo "${found}") >&2 || true; return 1; }
    (cd "${d}" && sha256sum --quiet -c "${STOCK_SUMS}")
}

if [ "${ESTABLISH_BASELINE:-0}" != 1 ] && [ -d "${OUT_DIR}" ] && verify_inventory "${OUT_DIR}" 2>/dev/null; then
    echo "stock/ already matches the verified inventory; nothing to do."
    exit 0
fi

rm -rf "${WORK_DIR}"; mkdir -p "${WORK_DIR}/new"          # always build into a fresh directory: no stale files
if [ -n "${STOCK_LOCAL_ZIP:-}" ]; then
    [ -f "${STOCK_LOCAL_ZIP}" ] || { echo "STOCK_LOCAL_ZIP given but not found: ${STOCK_LOCAL_ZIP}" >&2; exit 1; }
    ZIP="$(realpath "${STOCK_LOCAL_ZIP}")"
else
    ZIP="${WORK_DIR}/${STOCK_ZIP}"
    echo "Downloading ${STOCK_VERSION} from Xiaomi..."
    curl -fL --retry 3 -C - -o "${ZIP}" "${STOCK_URL}"
fi
echo "Checking SHA-256 of the OTA..."
[ "$(sha256sum < "${ZIP}" | cut -d" " -f1)" = "${STOCK_SHA256}" ] || { echo "OTA SHA-256 mismatch" >&2; exit 1; }

NEW="${WORK_DIR}/new"
echo "Extracting partitions with our own extractor (size + sha256 checked per partition)..."
python3 -I "${PAYLOAD_EXTRACT}" "${ZIP}" "${NEW}" boot vendor_boot dtbo vendor odm vendor_dlkm vbmeta vbmeta_system
python3 -I "${PAYLOAD_EXTRACT}" "${ZIP}" "${WORK_DIR}" system_ext product

echo "Taking the Qualcomm system components out of system_ext..."
"${FSCK_EROFS}" --extract="${WORK_DIR}/system_ext" "${WORK_DIR}/system_ext.img" > /dev/null
for f in ${SYSTEM_EXT_FILES}; do
    install -D -m 0644 "${WORK_DIR}/system_ext/${f}" "${NEW}/system_ext/${f}"
done

echo "Taking the display configuration out of product..."
"${FSCK_EROFS}" --extract="${WORK_DIR}/product" "${WORK_DIR}/product.img" > /dev/null
for f in display_id_4630946370515662722.xml display_id_4630946480857061762.xml; do
    install -D -m 0644 "${WORK_DIR}/product/etc/displayconfig/${f}" "${NEW}/product/etc/displayconfig/${f}"
done

echo "Taking the vendor fstab and the VINTF inputs of the vendor and odm images..."
"${FSCK_EROFS}" --extract="${WORK_DIR}/vendor" "${NEW}/vendor.img" > /dev/null
"${FSCK_EROFS}" --extract="${WORK_DIR}/odm" "${NEW}/odm.img" > /dev/null
install -m 0644 "${WORK_DIR}/vendor/etc/fstab.qcom" "${NEW}/fstab.qcom"
mkdir -p "${NEW}/vintf/vendor/etc" "${NEW}/vintf/odm/etc"
cp -a "${WORK_DIR}/vendor/etc/vintf" "${NEW}/vintf/vendor/etc/"
cp -a "${WORK_DIR}/odm/etc/vintf" "${NEW}/vintf/odm/etc/"
cp "${WORK_DIR}/vendor/build.prop" "${NEW}/vintf/vendor/build.prop"
cp "${WORK_DIR}/odm/etc/build.prop" "${NEW}/vintf/odm/build.prop"
python3 -I "${IKCONFIG}" "${NEW}/boot.img" "${NEW}/vintf/kernel.config" "${NEW}/vintf/kernel-release"

# Markers (firmware partitions are never part of the Suicora flash set).
mkdir -p "${NEW}/firmware"
echo "SKIPPED by SKIP_FIRMWARE=1: firmware partitions are not part of the Suicora flash set" > "${NEW}/firmware/.done"
echo "${STOCK_VERSION}" > "${NEW}/VERSION"

if [ "${ESTABLISH_BASELINE:-0}" = 1 ]; then
    echo "Establishing a NEW baseline manifest at ${STOCK_SUMS} ..."
    (cd "${NEW}" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum) > "${STOCK_SUMS}"
    { echo "NEW BASELINE (the original stock-SHA256SUMS was lost). Built $(date -u +%FT%TZ) from ${STOCK_ZIP}"
      echo "OTA sha256 ${STOCK_SHA256} (matched before extraction); files: $(wc -l < "${STOCK_SUMS}")"
      echo "Per-partition payload hashes were checked by payload_extract.py. Original manifest NOT recovered; not byte-compared to it."; } > "${STOCK_SUMS}.BASELINE.txt"
fi
echo "Verifying the new set against the verified inventory..."
verify_inventory "${NEW}" || { echo "NEW stock set does NOT match the verified inventory; stock/ left untouched." >&2; exit 1; }
rm -rf "${OUT_DIR}.old" && { [ ! -e "${OUT_DIR}" ] || mv "${OUT_DIR}" "${OUT_DIR}.old"; }
mv "${NEW}" "${OUT_DIR}"
rm -rf "${WORK_DIR}" "${OUT_DIR}.old"
echo "Done: stock/ for ${STOCK_VERSION} matches the verified inventory."
