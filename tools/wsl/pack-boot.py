#!/usr/bin/env python3
"""Pack a ruby boot image: stock base + gzip shim kernel slot + ramdisk slot.

Migrated from the validated old-repo packer (ruby-mainline-docs
scripts/pack_m1_stock.py). This is the bootloader-adaptation layer, not a
kernel hack; see docs/01-boot-chain.md.

LK hard constraints implemented:
  1. non-empty ramdisk
  2. kernel slot is a gzip stream exactly the stock kernel_size long
  3. decompressed payload starts with a self-contained arm64 Image header (shim)
  4. shim preserves x0 (FDT pointer)

kernel slot := gzip([stock 64B Image header + shim @0, payload @0x14000, filler]),
gzip length FEXTRA-padded to exactly stock kernel_size; ramdisk slot replaced
in place with our cpio; everything else (dtb/AVB tail) kept stock.

Usage:
  pack-boot.py --base boot_a-stock.img --image Image --cpio initramfs.cpio \
               --dtb mt6877-ruby.dtb --out boot-b.img [--cmdline-append "..."]
"""
import argparse
import hashlib
import struct
import subprocess
import tempfile
import zlib

OFF = 0x14000
FB_BASE = 0x7CDFC000
FB_SIZE = 0x9F6E00
DST = 0x40200000
SRC = 0x40080000 + OFF


def movw(reg, value):
    chunks = [(value >> (16 * i)) & 0xFFFF for i in range(3)]
    out = [f"\tmovz x{reg}, #{chunks[0]}"]
    if chunks[1] or chunks[2]:
        out.append(f"\tmovk x{reg}, #{chunks[1]}, lsl #16")
    if chunks[2]:
        out.append(f"\tmovk x{reg}, #{chunks[2]}, lsl #32")
    return "\n".join(out)


def build_shim(image_len, stock_hdr, outdir):
    hdr = bytearray(stock_hdr)
    struct.pack_into("<I", hdr, 0, 0x14000400)  # b +0x1000
    struct.pack_into("<I", hdr, 4, 0)
    asm = f"""
	.section .text
	.global _start
	.byte {','.join(str(b) for b in hdr)}
	.org 0x1000
_start:
	mov x20, x0
	mrs x0, CurrentEL
	and x0, x0, #0xC
	cmp x0, #0x8
	b.eq 9f
	cmp x0, #0x4
	b.eq 8f
	b 7f
9:
	mrs x0, sctlr_el2
	bic x0, x0, #1
	bic x0, x0, #4
	msr sctlr_el2, x0
	isb
	b 7f
8:
	mrs x0, sctlr_el1
	bic x0, x0, #1
	bic x0, x0, #4
	msr sctlr_el1, x0
	isb
7:
	dsb sy
{movw(6, 0x10007000)}
	movz w7, #0x2200, lsl #16
	str w7, [x6]
{movw(0, FB_BASE)}
{movw(1, FB_SIZE)}
	add x2, x0, x1
	movz w3, #0x2030
	movk w3, #0xff10, lsl #16
1:
	str w3, [x0], #4
	cmp x0, x2
	b.lo 1b
	dsb sy
{movw(0, FB_BASE)}
	add x2, x0, x1
2:
	dc cvac, x0
	add x0, x0, #64
	cmp x0, x2
	b.lo 2b
{movw(0, SRC + image_len)}
{movw(1, DST + image_len)}
{movw(2, SRC)}
3:
	ldr x3, [x0, #-8]!
	str x3, [x1, #-8]!
	cmp x0, x2
	b.ne 3b
{movw(0, DST)}
{movw(2, DST + image_len)}
4:
	dc cvac, x0
	add x0, x0, #64
	cmp x0, x2
	b.lo 4b
	dsb sy
	ic iallu
	dsb sy
	isb
{movw(0, FB_BASE)}
{movw(1, FB_SIZE)}
	add x2, x0, x1
	movz w3, #0xa000
	movk w3, #0xff00, lsl #16
5:
	str w3, [x0], #4
	cmp x0, x2
	b.lo 5b
	dsb sy
	mov x0, x20
	mov x1, #0
	mov x2, #0
	mov x3, #0
{movw(5, DST)}
	br x5
"""
    sp = outdir + "/shim.S"
    op = outdir + "/shim.o"
    bp = outdir + "/shim.bin"
    open(sp, "w").write(asm)
    subprocess.run(["aarch64-linux-gnu-gcc", "-c", "-nostdlib", "-o", op, sp], check=True)
    subprocess.run(["aarch64-linux-gnu-objcopy", "-O", "binary", "--only-section=.text", op, bp], check=True)
    return open(bp, "rb").read()


def wrap_dtbo(fdt):
    # LK v2 DTBO: 32B header + 32B entry table, payload follows.
    hsz, esz = 32, 32
    data_off = hsz + esz
    total = data_off + len(fdt)
    hdr = struct.pack(">8I", 0xD7B7AB1E, total, hsz, esz, 1, hsz, 2048, 0)
    ent = struct.pack(">4I4I", len(fdt), data_off, 0, 0, 0, 0, 0, 0)
    return hdr + ent + fdt


def filler_bytes(seed, size):
    out = bytearray()
    counter = 0
    while len(out) < size:
        out += hashlib.sha256(struct.pack("<QQ", seed, counter)).digest()
        counter += 1
    return bytes(out[:size])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", required=True, help="stock boot_a image (128MiB)")
    ap.add_argument("--image", required=True, help="Linux Image (raw arm64)")
    ap.add_argument("--cpio", required=True, help="initramfs cpio")
    ap.add_argument("--dtb", help="optional FDT to replace the stock DTBO entry")
    ap.add_argument("--cmdline-append", default="",
                    help="extra cmdline appended after stock (bring-up only)")
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    base = bytearray(open(args.base, "rb").read())
    if base[:8] != b"ANDROID!":
        raise SystemExit("not a boot image")
    page = struct.unpack_from("<I", base, 36)[0]
    ksize = struct.unpack_from("<I", base, 8)[0]
    rsize = struct.unpack_from("<I", base, 16)[0]
    stock_raw = zlib.decompress(bytes(base[page:page + ksize]), 16 + zlib.MAX_WBITS)
    stock_hdr = stock_raw[:0x40]

    image = open(args.image, "rb").read()
    cpio = open(args.cpio, "rb").read()
    if len(cpio) > rsize:
        raise SystemExit("cpio larger than stock ramdisk")

    with tempfile.TemporaryDirectory() as wd:
        shim = build_shim(len(image), stock_hdr, wd)
    if len(shim) > OFF:
        raise SystemExit(f"shim {len(shim)} > {OFF:#x}")
    prefix = shim + b"\0" * (OFF - len(shim)) + image

    target = ksize - 20
    co = zlib.compressobj(9, zlib.DEFLATED, -15)
    base_len = len(co.compress(prefix) + co.flush())
    filler = max(0, target - base_len - 0x8000)
    extra = -1
    deflate = b""
    for _ in range(64):
        raw = prefix + filler_bytes(0x84, filler)
        co = zlib.compressobj(9, zlib.DEFLATED, -15)
        deflate = co.compress(raw) + co.flush()
        extra = target - len(deflate)
        if 0 <= extra <= 0xFFFF:
            break
        if extra < 0:
            filler -= (-extra) + 4096
        else:
            filler += (extra - 0xFFFF) + 4096
    else:
        raise SystemExit(f"cannot fit: filler={filler} deflate={len(deflate)} target={target}")

    raw = prefix + filler_bytes(0x84, filler)
    gz = (b"\x1f\x8b\x08\x04" + b"\0" * 4 + b"\x02\x03" +
          struct.pack("<H", extra) + b"\0" * extra + deflate +
          struct.pack("<II", zlib.crc32(raw) & 0xFFFFFFFF, len(raw) & 0xFFFFFFFF))
    if len(gz) != ksize:
        raise SystemExit(f"gzip {len(gz)} != ksize {ksize}")

    out = bytearray(base)
    out[page:page + ksize] = gz
    roff = page + ((ksize + page - 1) // page) * page
    out[roff:roff + rsize] = cpio + b"\0" * (rsize - len(cpio))
    if args.dtb:
        doff = roff + ((rsize + page - 1) // page) * page
        dtbo = wrap_dtbo(open(args.dtb, "rb").read())
        out[doff:doff + len(dtbo)] = dtbo
        struct.pack_into("<I", out, 1648, len(dtbo))  # header dtb_size field
        print(f"dtb replaced: off={doff:#x} size={len(dtbo)}")

    cmd = base[64:64 + 512].split(b"\0")[0]
    add = args.cmdline_append.encode()
    if add:
        add = b" " + add
    if len(cmd) + len(add) < 512:
        out[64:64 + 512] = (cmd + add).ljust(512, b"\0")
        print(f"cmdline: {cmd.decode(errors='replace')}{add.decode(errors='replace')}")

    open(args.out, "wb").write(out)
    check = zlib.decompress(bytes(out[page:page + ksize]), 16 + zlib.MAX_WBITS)
    if check[:len(shim)] != shim or check[OFF:OFF + len(image)] != image:
        raise SystemExit("readback mismatch")
    print(f"shim={len(shim)} payload={len(image)} filler={filler} raw={len(raw)} gz={ksize}")
    print(f"ramdisk: cpio={len(cpio)} slot={rsize}")
    print(f"out={len(out)} sha256={hashlib.sha256(out).hexdigest()}")


if __name__ == "__main__":
    main()
