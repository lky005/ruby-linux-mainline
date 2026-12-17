#!/usr/bin/env python3
"""Replace only the DTBO segment of an existing ruby boot image (seconds).

Kernel gzip + ramdisk stay byte-identical; only the DTBO payload and the
header dtb_size field change.  Same slot rules as pack-boot.py.
"""
import argparse
import struct


def wrap_dtbo(fdt):
    hsz, esz = 32, 32
    data_off = hsz + esz
    total = data_off + len(fdt)
    hdr = struct.pack(">8I", 0xD7B7AB1E, total, hsz, esz, 1, hsz, 2048, 0)
    ent = struct.pack(">4I4I", len(fdt), data_off, 0, 0, 0, 0, 0, 0)
    return hdr + ent + fdt


ap = argparse.ArgumentParser()
ap.add_argument("--img", required=True)
ap.add_argument("--dtb", required=True)
ap.add_argument("--out", required=True)
args = ap.parse_args()

base = bytearray(open(args.img, "rb").read())
assert base[:8] == b"ANDROID!", "not a boot image"
page = struct.unpack_from("<I", base, 36)[0]
ksize = struct.unpack_from("<I", base, 8)[0]
rsize = struct.unpack_from("<I", base, 16)[0]
roff = page + ((ksize + page - 1) // page) * page
doff = roff + ((rsize + page - 1) // page) * page
dtbo = wrap_dtbo(open(args.dtb, "rb").read())
old_size = struct.unpack_from("<I", base, 1648)[0]
cap = 170180
assert old_size <= cap and len(dtbo) <= cap, (old_size, len(dtbo))

before = bytes(base[page:doff])
base[doff:doff + len(dtbo)] = dtbo
struct.pack_into("<I", base, 1648, len(dtbo))
assert bytes(base[page:doff]) == before, "kernel/ramdisk changed"
open(args.out, "wb").write(base)
print(f"swapped dtb: old={old_size} new={len(dtbo)} off={doff:#x}")
