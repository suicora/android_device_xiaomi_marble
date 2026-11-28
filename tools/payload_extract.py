#!/usr/bin/env python3
"""Minimal, dependency-free extractor for Android A/B full-OTA payloads (update_engine format).

Why: no third-party binary is downloaded or executed. Standard library only.
Run it as:  python3 -I payload_extract.py <ota.zip|payload.bin> <outdir> [partition ...]
With no partition names it lists the partitions and exits.

Safety contract (exit status is non-zero, and NO output file is left behind, if any of these fails):
  * every requested partition exists in the manifest;
  * the manifest records a sha256 and a size for it, and the extracted bytes match both;
  * every operation is of a supported type (REPLACE, REPLACE_BZ, REPLACE_XZ, ZERO, DISCARD); an unsupported
    type aborts BEFORE anything is written;
  * every source range lies inside the payload data and every destination extent inside the partition;
  * decompressed data is capped at the size its extents allow (no decompression bombs).
An image is written to <name>.img.partial, hashed, and only then renamed to <name>.img.
It is deliberately NOT a general-purpose payload tool: incremental (delta) payloads are rejected.
"""
import bz2, hashlib, lzma, os, struct, sys, zipfile

REPLACE, REPLACE_BZ, ZERO, DISCARD, REPLACE_XZ = 0, 1, 6, 7, 8
SUPPORTED = (REPLACE, REPLACE_BZ, ZERO, DISCARD, REPLACE_XZ)


def die(msg):
    raise SystemExit("payload_extract: ERROR: " + msg)


def varint(b, i):
    r = s = 0
    while True:
        if i >= len(b) or s > 63:
            die("malformed varint in manifest")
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
            n, i = varint(b, i)
            if i + n > len(b):
                die("length-delimited field runs past the end of its message")
            v = b[i:i + n]; i += n
        elif w == 1:
            v = b[i:i + 8]; i += 8
        elif w == 5:
            v = b[i:i + 4]; i += 4
        else:
            die("unsupported protobuf wire type %d" % w)
        if w in (1, 5) and i > len(b):
            die("fixed-width field runs past the end of its message")
        yield f, w, v


def parse_manifest(m):
    block_size, parts = 4096, []
    for f, w, v in fields(m):
        if f == 3: block_size = v
        elif f == 13: parts.append(v)
    out = []
    for p in parts:
        name, ops, size, sha, is_delta = None, [], None, None, False
        for f, w, v in fields(p):
            if f == 1: name = v.decode()
            elif f == 7:                       # new_partition_info {size, hash}
                for ff, ww, vv in fields(v):
                    if ff == 1: size = vv
                    elif ff == 2: sha = vv
            elif f == 5 or f == 6: is_delta = True   # old_partition_info / old_* present => delta payload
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
        out.append({"name": name, "ops": ops, "size": size, "sha": sha, "delta": is_delta})
    return block_size, out


def open_payload(path):
    """Return (file object, payload start offset, payload length)."""
    if path.endswith(".zip"):
        try:
            zf = zipfile.ZipFile(path)
            zi = zf.getinfo("payload.bin")
        except (zipfile.BadZipFile, KeyError) as e:
            die("cannot read payload.bin from %s: %s" % (path, e))
        if zi.compress_type != zipfile.ZIP_STORED:
            die("payload.bin is compressed inside the zip; extract it first")
        f = open(path, "rb"); f.seek(zi.header_offset)
        h = f.read(30)
        if len(h) != 30 or h[:4] != b"PK\x03\x04":
            die("bad zip local header")
        n, e = struct.unpack("<HH", h[26:30])
        return f, zi.header_offset + 30 + n + e, zi.file_size
    return open(path, "rb"), 0, os.path.getsize(path)


def inflate(kind, blob, limit):
    """Decompress with a hard output cap; the result must not be shorter than expected by the caller."""
    d = bz2.BZ2Decompressor() if kind == REPLACE_BZ else lzma.LZMADecompressor()
    try:
        out = d.decompress(blob, limit + 1)
    except (OSError, EOFError, lzma.LZMAError, ValueError) as e:
        die("corrupt compressed data: %s" % e)
    if len(out) > limit:
        die("decompressed data exceeds its destination extents")
    return out


def extract_one(f, base, plen, data0, bs, p, outdir):
    name, size, sha = p["name"], p["size"], p["sha"]
    if p["delta"]:
        die("%s: incremental (delta) payloads are not supported" % name)
    if size is None or not sha or len(sha) != 32:
        die("%s: manifest does not record a size and a sha256; refusing to accept it unchecked" % name)
    for op in p["ops"]:                        # reject unsupported operations BEFORE writing anything
        if op["type"] not in SUPPORTED:
            die("%s: unsupported operation type %d (nothing written, nothing guessed)" % (name, op["type"]))
    nblocks = (size + bs - 1) // bs
    final = os.path.join(outdir, name + ".img"); tmp = final + ".partial"
    for stale in (final, tmp):
        if os.path.exists(stale): os.unlink(stale)
    try:
        with open(tmp, "wb") as o:
            o.truncate(nblocks * bs)
            for op in p["ops"]:
                t = op["type"]
                total = sum(nb for _, nb in op["dst"]) * bs
                for st, nb in op["dst"]:
                    if st + nb > nblocks:
                        die("%s: destination extent %d+%d lies outside the partition (%d blocks)" % (name, st, nb, nblocks))
                if t in (REPLACE, REPLACE_BZ, REPLACE_XZ):
                    if op["off"] + op["len"] > plen - (data0 - base):
                        die("%s: source range lies outside the payload data" % name)
                    f.seek(data0 + op["off"]); blob = f.read(op["len"])
                    if len(blob) != op["len"]:
                        die("%s: payload is truncated" % name)
                    if t != REPLACE:
                        blob = inflate(t, blob, total)
                    if len(blob) > total:
                        die("%s: operation data larger than its destination extents" % name)
                    blob = blob + b"\0" * (total - len(blob))      # a final short block is zero padded
                    pos = 0
                    for st, nb in op["dst"]:
                        o.seek(st * bs); o.write(blob[pos:pos + nb * bs]); pos += nb * bs
                elif t == ZERO:
                    for st, nb in op["dst"]:
                        o.seek(st * bs); o.write(b"\0" * (nb * bs))
                # DISCARD: blocks have no defined content; they stay zero in the new file and the final
                # sha256 comparison decides whether that was right (it never silently passes).
            o.truncate(size)
        h = hashlib.sha256()
        with open(tmp, "rb") as r:
            for c in iter(lambda: r.read(1 << 20), b""):
                h.update(c)
        if os.path.getsize(tmp) != size:
            die("%s: output size %d != manifest size %d" % (name, os.path.getsize(tmp), size))
        if h.digest() != sha:
            die("%s: SHA256 MISMATCH (got %s, manifest %s)" % (name, h.hexdigest(), sha.hex()))
        os.replace(tmp, final)                 # atomic publish of a validated image
        print("%-22s OK  size=%d sha256=%s" % (name, size, h.hexdigest()))
    except BaseException:
        if os.path.exists(tmp): os.unlink(tmp)
        raise


def main():
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    f, base, plen = open_payload(sys.argv[1]); outdir = sys.argv[2]; want = sys.argv[3:]
    f.seek(base); hdr = f.read(24)
    if len(hdr) != 24 or hdr[:4] != b"CrAU":
        die("not an update_engine payload")
    ver, msize, sigsize = struct.unpack(">QQI", hdr[4:24])
    if ver != 2:
        die("unsupported payload version %d" % ver)
    if 24 + msize + sigsize > plen:
        die("manifest/signature sizes run past the end of the payload")
    manifest = f.read(msize)
    if len(manifest) != msize:
        die("payload is truncated inside the manifest")
    data0 = base + 24 + msize + sigsize
    bs, parts = parse_manifest(manifest)
    if not want:
        for p in parts:
            print("%-22s %12d bytes  %d ops  sha256 %s" % (p["name"], p["size"] or 0, len(p["ops"]), "yes" if p["sha"] else "NO"))
        return
    byname = {p["name"]: p for p in parts}
    missing = [n for n in want if n not in byname]
    if missing:
        die("no such partition in the payload: %s" % ", ".join(missing))
    os.makedirs(outdir, exist_ok=True)
    for name in want:
        extract_one(f, base, plen, data0, bs, byname[name], outdir)


if __name__ == "__main__":
    main()
