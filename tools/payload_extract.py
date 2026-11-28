#!/usr/bin/env python3
"""Minimal, dependency-free extractor for Android A/B full-OTA payloads (update_engine format).

Why: no third-party binary is downloaded or executed. Standard library only.
Run it as:  python3 -I payload_extract.py <ota.zip|payload.bin> <outdir> [partition ...]
With no partition names it lists the partitions and exits.

Supports REPLACE, REPLACE_BZ, REPLACE_XZ, ZERO, DISCARD (what full OTAs use).
Any other operation type aborts with a clear message (never silently writes a wrong image).
Verifies each extracted partition against the sha256 recorded in the manifest.
"""
import bz2, hashlib, lzma, os, struct, sys, zipfile

def varint(b, i):
    r = s = 0
    while True:
        c = b[i]; i += 1
        r |= (c & 0x7F) << s; s += 7
        if not c & 0x80:
            return r, i

def fields(b):
    """Yield (field_number, wire_type, value) for one protobuf message."""
    i = 0
    while i < len(b):
        k, i = varint(b, i)
        f, w = k >> 3, k & 7
        if w == 0:
            v, i = varint(b, i)
        elif w == 2:
            n, i = varint(b, i); v = b[i:i + n]; i += n
        elif w == 1:
            v = b[i:i + 8]; i += 8
        elif w == 5:
            v = b[i:i + 4]; i += 4
        else:
            raise SystemExit("unsupported wire type %d" % w)
        yield f, w, v

def parse_manifest(m):
    block_size, parts = 4096, []
    for f, w, v in fields(m):
        if f == 3: block_size = v
        elif f == 13: parts.append(v)
    out = []
    for p in parts:
        name, ops, size, sha = None, [], None, None
        for f, w, v in fields(p):
            if f == 1: name = v.decode()
            elif f == 7:
                for ff, ww, vv in fields(v):
                    if ff == 1: size = vv
                    elif ff == 2: sha = vv
            elif f == 8:
                op = {"type": 0, "off": 0, "len": 0, "dst": []}
                for ff, ww, vv in fields(v):
                    if ff == 1: op["type"] = vv
                    elif ff == 2: op["off"] = vv
                    elif ff == 3: op["len"] = vv
                    elif ff == 6:
                        st = nb = 0
                        for e, _, x in fields(vv):
                            if e == 1: st = x
                            elif e == 2: nb = x
                        op["dst"].append((st, nb))
                ops.append(op)
        out.append({"name": name, "ops": ops, "size": size, "sha": sha})
    return block_size, out

def open_payload(path):
    """Return (file object positioned at payload start, payload start offset)."""
    if path.endswith(".zip"):
        zf = zipfile.ZipFile(path)
        zi = zf.getinfo("payload.bin")
        if zi.compress_type != zipfile.ZIP_STORED:
            raise SystemExit("payload.bin is compressed inside the zip; extract it first")
        f = open(path, "rb"); f.seek(zi.header_offset)
        h = f.read(30)
        n, e = struct.unpack("<HH", h[26:30])
        start = zi.header_offset + 30 + n + e
        return f, start
    return open(path, "rb"), 0

def main():
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    f, base = open_payload(sys.argv[1]); outdir = sys.argv[2]; want = sys.argv[3:]
    f.seek(base); hdr = f.read(24)
    if hdr[:4] != b"CrAU":
        raise SystemExit("not an update_engine payload")
    ver, msize, sigsize = struct.unpack(">QQI", hdr[4:24])
    if ver != 2:
        raise SystemExit("unsupported payload version %d" % ver)
    manifest = f.read(msize)
    data0 = base + 24 + msize + sigsize
    bs, parts = parse_manifest(manifest)
    if not want:
        for p in parts:
            print("%-22s %12d bytes  %d ops" % (p["name"], p["size"] or 0, len(p["ops"])))
        return
    os.makedirs(outdir, exist_ok=True)
    byname = {p["name"]: p for p in parts}
    for name in want:
        if name not in byname:
            print("!! no such partition:", name); continue
        p = byname[name]; h = hashlib.sha256()
        path = os.path.join(outdir, name + ".img")
        with open(path, "wb") as o:
            for op in p["ops"]:
                t = op["type"]
                if t in (0, 1, 8):
                    f.seek(data0 + op["off"]); blob = f.read(op["len"])
                    blob = blob if t == 0 else bz2.decompress(blob) if t == 1 else lzma.decompress(blob)
                elif t in (6, 7):
                    blob = None
                else:
                    raise SystemExit("unsupported operation type %d in %s (aborting, nothing guessed)" % (t, name))
                pos = 0
                for st, nb in op["dst"]:
                    o.seek(st * bs); ln = nb * bs
                    chunk = b"\0" * ln if blob is None else blob[pos:pos + ln]
                    o.write(chunk); pos += ln
            o.truncate(p["size"])
        with open(path, "rb") as r:
            for c in iter(lambda: r.read(1 << 20), b""):
                h.update(c)
        ok = "OK" if p["sha"] is None or h.digest() == p["sha"] else "SHA256 MISMATCH"
        print("%-22s %s  sha256=%s" % (name, ok, h.hexdigest()))

if __name__ == "__main__":
    main()
