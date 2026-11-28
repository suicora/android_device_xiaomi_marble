#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Builds the Suicora engineering odm image: the unmodified stock odm.img plus ONE file,
# /odm/etc/selinux/odm_sepolicy.cil (sepolicy/odm/odm_sepolicy.cil). The stock image is never modified.
#
#   tools/make-suicora-odm.sh <stock odm.img> <output odm image>
#
# Every stock file keeps its content, mode, owner and SELinux label (sepolicy/odm/stock-odm-meta.txt was read from a
# running device; the labels are not recoverable from the image with the erofs tools). Needs fsck.erofs,
# mkfs.erofs (erofs-utils 1.8+) and python3.
set -euo pipefail
STOCK=${1:?stock odm.img}; OUT=${2:?output image}
HERE=$(cd "$(dirname "$0")/.." && pwd)
META=$HERE/sepolicy/odm/stock-odm-meta.txt; CIL=$HERE/sepolicy/odm/odm_sepolicy.cil
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
fsck.erofs --extract="$W/x" --no-preserve "$STOCK" >/dev/null
python3 -I - "$W/x" "$META" "$CIL" "$W/odm.tar" <<'PY'
import os, sys, tarfile
root, meta, cil, out = sys.argv[1:5]
TS = 1230768000  # the stock image's fixed timestamp (2009-01-01 00:00:00 UTC)
rows = [l.rstrip("\n").split("|") for l in open(meta) if l.strip()]
tf = tarfile.open(out, "w", format=tarfile.PAX_FORMAT)
def add(path, mode, uid, gid, kind, label, data=None):
    name = "." if path == "/odm" else path[len("/odm/"):]  # the image root is the odm partition itself
    ti = tarfile.TarInfo(name)
    ti.mode, ti.uid, ti.gid, ti.mtime = int(mode, 8), int(uid), int(gid), TS
    ti.pax_headers = {"SCHILY.xattr.security.selinux": label}
    if kind == "directory":
        ti.type = tarfile.DIRTYPE; tf.addfile(ti)
    else:
        ti.type = tarfile.REGTYPE; ti.size = len(data); 
        import io; tf.addfile(ti, io.BytesIO(data))
seen = set()
for p, mode, uid, gid, kind, label in rows:
    # The root directory MUST be emitted too (entry "."): without it mkfs.erofs gives the root no SELinux label and mode 0777,
    # /odm is then unlabeled and enforcing SELinux denies everything under it (Alpha 9 bootloop: bootstrap-apexd-failed).
    seen.add(p)
    if kind == "directory":
        add(p, mode, uid, gid, kind, label)
    else:
        data = open(os.path.join(root, p[len("/odm/"):]), "rb").read()
        add(p, mode, uid, gid, kind, label, data)
new = "/odm/etc/selinux/odm_sepolicy.cil"
assert new not in seen
add(new, "644", 0, 0, "regular file", "u:object_r:sepolicy_file:s0", open(cil, "rb").read())
tf.close()
PY
rm -f "$OUT"
# -b4096: the phone's kernel has 4 KiB pages and cannot mount EROFS with a larger block size; mkfs.erofs defaults to the HOST page
# size (16 KiB on Apple Silicon), which produced an odm that bootlooped the phone. Pin it.
mkfs.erofs --quiet -b4096 --tar=f -zlz4hc,12 -T 1230768000 "$OUT" "$W/odm.tar"
echo "wrote $OUT"; sha256sum "$OUT"
