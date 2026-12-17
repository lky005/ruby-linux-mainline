#!/usr/bin/env python3
"""Pack ruby boot image with a zopfli deflate stream when the payload no
longer fits the stock kernel slot (same LK constraints as pack-boot.py:
gzip stream exactly stock kernel_size, FEXTRA absorbs the remainder).

Filler uses SHA256 bytes (incompressible), so its length maps ~1:1 into
deflate length and the second zopfli round lands inside the FEXTRA window.
"""
import argparse, hashlib, struct, subprocess, tempfile, zlib, os, sys, time

PB = os.path.join(os.path.dirname(os.path.abspath(__file__)), "pack-boot.py")
ns = {"__name__": "pack_boot_lib"}
exec(compile(open(PB).read(), PB, "exec"), ns)
build_shim = ns["build_shim"]
filler_bytes = ns["filler_bytes"]
wrap_dtbo = ns["wrap_dtbo"]
OFF = ns["OFF"]


def zopfli_deflate(data, wd, iters, tag):
    src = os.path.join(wd, "in_%s.bin" % tag)
    open(src, "wb").write(data)
    t0 = time.time()
    print("zopfli %s: %d bytes input, i%d ..." % (tag, len(data), iters),
          flush=True)
    out = subprocess.run(["zopfli", "--deflate", "--i%d" % iters, "-c", src],
                         check=True, stdout=subprocess.PIPE).stdout
    print("zopfli %s: deflate=%d (%.1fs)" % (tag, len(out), time.time() - t0),
          flush=True)
    return out


def _libdeflate_compress(data, level):
    import ctypes
    lib = ctypes.CDLL("libdeflate.so.0")
    lib.libdeflate_alloc_compressor.restype = ctypes.c_void_p
    lib.libdeflate_alloc_compressor.argtypes = [ctypes.c_int]
    lib.libdeflate_deflate_compress_bound.restype = ctypes.c_size_t
    lib.libdeflate_deflate_compress_bound.argtypes = [ctypes.c_void_p,
                                                      ctypes.c_size_t]
    lib.libdeflate_deflate_compress.restype = ctypes.c_size_t
    lib.libdeflate_deflate_compress.argtypes = [ctypes.c_void_p,
                                                ctypes.c_char_p,
                                                ctypes.c_size_t,
                                                ctypes.c_char_p,
                                                ctypes.c_size_t]
    lib.libdeflate_free_compressor.argtypes = [ctypes.c_void_p]
    comp = lib.libdeflate_alloc_compressor(level)
    bound = lib.libdeflate_deflate_compress_bound(comp, len(data))
    out = ctypes.create_string_buffer(bound)
    n = lib.libdeflate_deflate_compress(comp, data, len(data), out, bound)
    lib.libdeflate_free_compressor(comp)
    return out.raw[:n]


def make_deflate(backend, iters):
    """Return a deflate callable; LIBDEFLATE=<level> switches to libdeflate."""
    if backend:
        lvl = int(backend)

        def _d(data, wd, _iters, tag):
            t0 = time.time()
            print("libdeflate %s: %d bytes input, L%d ..." %
                  (tag, len(data), lvl), flush=True)
            out = _libdeflate_compress(data, lvl)
            print("libdeflate %s: deflate=%d (%.1fs)" %
                  (tag, len(out), time.time() - t0), flush=True)
            return out

        return _d
    return zopfli_deflate


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", required=True)
    ap.add_argument("--image", required=True)
    ap.add_argument("--cpio", required=True)
    ap.add_argument("--dtb")
    ap.add_argument("--cmdline-append", default="")
    ap.add_argument("--out", required=True)
    ap.add_argument("--iterations", type=int, default=15)
    ap.add_argument("--backend", default=os.environ.get("PACK_BACKEND", ""),
                    help="empty=zopfli, or a libdeflate level (e.g. 12)")
    args = ap.parse_args()
    deflate = make_deflate(args.backend, args.iterations)

    base = bytearray(open(args.base, "rb").read())
    if base[:8] != b"ANDROID!":
        raise SystemExit("not a boot image")
    page = struct.unpack_from("<I", base, 36)[0]
    ksize = struct.unpack_from("<I", base, 8)[0]
    rsize = struct.unpack_from("<I", base, 16)[0]
    stock_raw = zlib.decompress(bytes(base[page:page + ksize]),
                                16 + zlib.MAX_WBITS)
    stock_hdr = stock_raw[:0x40]
    image = open(args.image, "rb").read()
    cpio = open(args.cpio, "rb").read()
    if len(cpio) > rsize:
        raise SystemExit("cpio larger than stock ramdisk")
    target = ksize - 20
    print("k=%d target=%d image=%d cpio=%d" % (ksize, target, len(image),
                                               len(cpio)), flush=True)

    with tempfile.TemporaryDirectory() as wd:
        shim = build_shim(len(image), stock_hdr, wd)
        prefix = shim + b"\0" * (OFF - len(shim)) + image
        d0 = deflate(prefix, wd, args.iterations, "r1")
        if len(d0) > target:
            raise SystemExit("zopfli r1 still too big: %d > %d" %
                             (len(d0), target))
        extra = target - len(d0)
        if 0 <= extra <= 0xFFFF:
            raw, d = prefix, d0
            filler = 0
        else:
            filler = target - 0x8000 - len(d0)
            raw = prefix + filler_bytes(0x84, filler)
            d = deflate(raw, wd, args.iterations, "r2")
            extra = target - len(d)
            print("r2 filler=%d len=%d extra=%d" % (filler, len(d), extra),
                  flush=True)
            if not (0 <= extra <= 0xFFFF):
                filler += extra - 0x8000
                raw = prefix + filler_bytes(0x84, filler)
                d = deflate(raw, wd, args.iterations, "r3")
                extra = target - len(d)
                print("r3 filler=%d len=%d extra=%d" % (filler, len(d), extra),
                      flush=True)
        if not (0 <= extra <= 0xFFFF):
            raise SystemExit("cannot fit: extra=%d" % extra)

    gz = (b"\x1f\x8b\x08\x04" + b"\0" * 4 + b"\x02\x03" +
          struct.pack("<H", extra) + b"\0" * extra + d +
          struct.pack("<II", zlib.crc32(raw) & 0xFFFFFFFF,
                      len(raw) & 0xFFFFFFFF))
    if len(gz) != ksize:
        raise SystemExit("gzip %d != ksize %d" % (len(gz), ksize))
    out = bytearray(base)
    out[page:page + ksize] = gz
    roff = page + ((ksize + page - 1) // page) * page
    out[roff:roff + rsize] = cpio + b"\0" * (rsize - len(cpio))
    if args.dtb:
        doff = roff + ((rsize + page - 1) // page) * page
        dtbo = wrap_dtbo(open(args.dtb, "rb").read())
        out[doff:doff + len(dtbo)] = dtbo
        struct.pack_into("<I", out, 1648, len(dtbo))
        print("dtb replaced: off=%#x size=%d" % (doff, len(dtbo)), flush=True)
    cmd = base[64:64 + 512].split(b"\0")[0]
    add = args.cmdline_append.encode()
    if add:
        add = b" " + add
    if len(cmd) + len(add) < 512:
        out[64:64 + 512] = (cmd + add).ljust(512, b"\0")
        print("cmdline: %s%s" % (cmd.decode(errors="replace"),
                                 add.decode(errors="replace")), flush=True)
    open(args.out, "wb").write(out)
    check = zlib.decompress(bytes(out[page:page + ksize]), 16 + zlib.MAX_WBITS)
    if check[:len(shim)] != shim or check[OFF:OFF + len(image)] != image:
        raise SystemExit("readback mismatch")
    print("shim=%d payload=%d filler=%d raw=%d gz=%d" %
          (len(shim), len(image), filler, len(raw), ksize), flush=True)
    print("out=%d sha256=%s" % (len(out),
                                 hashlib.sha256(out).hexdigest()), flush=True)


if __name__ == "__main__":
    main()