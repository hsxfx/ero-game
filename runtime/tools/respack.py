#!/usr/bin/env python3
"""Cuts a Godot 4 `--export-pack` output down to one content pack's media.

`--export-pack` always adds project.binary, the uid/class caches, autoload scripts and the icon.
Loaded at runtime those would shadow the base build's copies, and they change with every code
change, which would defeat the browser cache for an otherwise unchanged chapter. What stays:
`res://packs/<id>/**` (the `.import` remaps) and the `res://.godot/imported/*` files those remaps
point at.

Usage: respack.py <exported.pck> <pack id> <out dir>
Prints the written file name, `<id>.<sha256[:10]>.pck`, so names change only when content does.
"""
import hashlib
import os
import re
import struct
import sys

ALIGN = 32


def read_pck(path):
    with open(path, "rb") as f:
        data = f.read()
    if data[:4] != b"GDPC":
        raise SystemExit(f"{path}: not a standalone PCK")
    p = 4
    ver, major, minor, patch = struct.unpack_from("<4I", data, p)
    p += 16
    if ver != 2:
        raise SystemExit(f"{path}: PCK format {ver}, expected 2 (Godot 4.0-4.3)")
    flags, base = struct.unpack_from("<IQ", data, p)
    p += 12 + 16 * 4
    if flags & 1:
        raise SystemExit(f"{path}: encrypted directory not supported")
    (count,) = struct.unpack_from("<I", data, p)
    p += 4
    files = []
    for _ in range(count):
        (ln,) = struct.unpack_from("<I", data, p)
        p += 4
        name = data[p:p + ln].rstrip(b"\0").decode()
        p += ln
        off, size = struct.unpack_from("<QQ", data, p)
        p += 16
        md5 = data[p:p + 16]
        p += 16
        (fflags,) = struct.unpack_from("<I", data, p)
        p += 4
        files.append({"name": name, "data": data[base + off:base + off + size], "md5": md5, "flags": fflags})
    return (major, minor, patch), files


def write_pck(path, version, files):
    header = bytearray(b"GDPC")
    header += struct.pack("<4I", 2, *version)
    dir_size = sum(4 + _padded_len(f["name"]) + 16 + 16 + 4 for f in files)
    base = len(header) + 12 + 16 * 4 + 4 + dir_size
    base += (-base) % ALIGN
    header += struct.pack("<IQ", 0, base)
    header += b"\0" * (16 * 4)
    header += struct.pack("<I", len(files))
    body = bytearray()
    for f in files:
        name = f["name"].encode()
        name += b"\0" * (_padded_len(f["name"]) - len(name))
        header += struct.pack("<I", len(name)) + name
        header += struct.pack("<QQ", len(body), len(f["data"])) + f["md5"] + struct.pack("<I", f["flags"])
        body += f["data"]
        body += b"\0" * ((-len(body)) % ALIGN)
    header += b"\0" * (base - len(header))
    with open(path, "wb") as out:
        out.write(header)
        out.write(body)


def _padded_len(name):
    n = len(name.encode()) + 1
    return n + (-n) % 4


def main():
    src, pack_id, out_dir = sys.argv[1:4]
    version, files = read_pck(src)
    prefix = f"res://packs/{pack_id}/"
    keep = [f for f in files if f["name"].startswith(prefix) and not f["name"].endswith(".json")]
    wanted = set()
    for f in keep:
        if f["name"].endswith(".import"):
            for m in re.finditer(rb'path(?:\.[a-z0-9_]+)?="(res://\.godot/imported/[^"]+)"', f["data"]):
                wanted.add(m.group(1).decode())
    imported = [f for f in files if f["name"] in wanted]
    missing = wanted - {f["name"] for f in imported}
    if missing:
        raise SystemExit(f"{src}: remaps point at files the pack lacks: {sorted(missing)[:3]}")
    # Re-imports mint a fresh uid per remap; art is loaded by path, so the uid only churns the hash.
    for f in keep:
        if f["name"].endswith(".import"):
            f["data"] = re.sub(rb'^uid="uid://[a-z0-9]+"\n', b"", f["data"], flags=re.M)
            f["md5"] = hashlib.md5(f["data"]).digest()
    chosen = sorted(keep + imported, key=lambda f: f["name"])
    os.makedirs(out_dir, exist_ok=True)
    tmp = os.path.join(out_dir, f".{pack_id}.tmp")
    write_pck(tmp, version, chosen)
    with open(tmp, "rb") as f:
        digest = hashlib.sha256(f.read()).hexdigest()[:10]
    name = f"{pack_id}.{digest}.pck"
    os.replace(tmp, os.path.join(out_dir, name))
    print(name)


if __name__ == "__main__":
    main()
