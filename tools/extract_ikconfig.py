#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Print the kernel config (CONFIG_IKCONFIG) and the release string embedded in an Android boot.img (header v3/v4).
Stdlib only; run with python3 -I.   Usage: extract_ikconfig.py boot.img config-out release-out
Why: `checkvintf --kernel <release>:<config>` needs the kernel the device really boots, and the only copy of its
config that is guaranteed to match is the one compiled into the kernel image itself.
Fails (exit 1) rather than guessing if the image is not a recognisable v3/v4 boot image or has no IKCONFIG."""
import gzip, re, struct, sys, zlib
def main():
    if len(sys.argv) != 4: sys.exit(__doc__)
    b = open(sys.argv[1], 'rb').read()
    if b[:8] != b'ANDROID!': sys.exit('not an Android boot image')
    ksize, rsize, osver, hsize, *_r = struct.unpack_from('<IIII4I', b, 8); ver = struct.unpack_from('<I', b, 40)[0]
    if ver not in (3, 4): sys.exit('unsupported boot header version %d' % ver)
    k = b[4096:4096 + ksize]
    if len(k) != ksize: sys.exit('truncated boot image')
    i = k.find(b'IKCFG_ST')
    if i < 0: sys.exit('no IKCFG_ST marker: kernel image is compressed or has no CONFIG_IKCONFIG')
    d = zlib.decompressobj(wbits=31)
    cfg = d.decompress(k[i + 8:]); 
    if not d.eof: sys.exit('IKCONFIG gzip stream is truncated')
    # the kernel also contains the printf format "Linux version %s ..."; the real banner has a digit after it
    rel = [x for x in re.findall(rb'Linux version (\d[\w.+~-]*)', k)]
    if not rel: sys.exit('no "Linux version <release>" banner in the kernel')
    open(sys.argv[2], 'wb').write(cfg); open(sys.argv[3], 'w').write(rel[0].decode() + '\n')
    print('kernel release:', rel[0].decode(), '| config lines:', cfg.count(b'\n'), '| CONFIG_ set:', len(re.findall(rb'^CONFIG_\w+=', cfg, re.M)))
main()
