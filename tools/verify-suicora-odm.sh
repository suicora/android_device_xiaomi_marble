#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Proves that a derived Suicora odm image is the stock odm image plus exactly one file:
#   tools/verify-suicora-odm.sh <stock odm.img> <derived odm.img>
# Checks: both images pass fsck.erofs; every stock file is byte-identical with the same mode and owner; the only extra file is
# /odm/etc/selinux/odm_sepolicy.cil and it equals sepolicy/odm/odm_sepolicy.cil. Exit status 0 only if all hold.
set -euo pipefail
STOCK=${1:?stock odm.img}; NEW=${2:?derived odm.img}
HERE=$(cd "$(dirname "$0")/.." && pwd); W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
fsck.erofs "$STOCK" >/dev/null; fsck.erofs "$NEW" >/dev/null
fsck.erofs --extract="$W/s" --no-preserve "$STOCK" >/dev/null; fsck.erofs --extract="$W/n" --no-preserve "$NEW" >/dev/null
extra=$(diff -rq "$W/s" "$W/n" || true)
[ "$extra" = "Only in $W/n/etc/selinux: odm_sepolicy.cil" ] || { echo "unexpected difference: $extra" >&2; exit 1; }
cmp "$W/n/etc/selinux/odm_sepolicy.cil" "$HERE/sepolicy/odm/odm_sepolicy.cil" || { echo "cil differs from the repository copy" >&2; exit 1; }
while IFS='|' read -r p mode uid gid kind label; do
  [ "$p" = /odm ] && continue; r=${p#/odm}
  a=$(dump.erofs --path="$r" "$STOCK" | grep -E '^Uid|^Access' | tr '\n' ' '); b=$(dump.erofs --path="$r" "$NEW" | grep -E '^Uid|^Access' | tr '\n' ' ')
  [ "$a" = "$b" ] || { echo "metadata differs for $r: [$a] vs [$b]" >&2; exit 1; }
done < "$HERE/sepolicy/odm/stock-odm-meta.txt"
echo "OK: $NEW = stock odm + /odm/etc/selinux/odm_sepolicy.cil only"
