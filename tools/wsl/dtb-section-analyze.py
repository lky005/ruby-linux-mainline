#!/usr/bin/env python3
"""Extract and analyze the dtb section of a ruby boot.img.

Determines whether the dtb section is a complete FDT (root has model/memory)
or an overlay (root has fragment@), which tells us how LK treats it.
"""
import struct, sys, zlib

def main(path):
    d = open(path, 'rb').read()
    assert d[:8] == b'ANDROID!', "not boot img"
    page = struct.unpack_from('<I', d, 36)[0]
    ksize = struct.unpack_from('<I', d, 8)[0]
    rsize = struct.unpack_from('<I', d, 16)[0]
    ssize = struct.unpack_from('<I', d, 24)[0]
    # boot v2: dtb_size @ 1648, dtb_addr @ 1652 (64-bit)
    dtb_size = struct.unpack_from('<I', d, 1648)[0]
    dtb_addr = struct.unpack_from('<Q', d, 1652)[0]
    off = page
    off += ((ksize + page - 1)//page)*page
    off += ((rsize + page - 1)//page)*page
    off += ((ssize + page - 1)//page)*page
    print(f"page={page} ksize={ksize} rsize={rsize} ssize={ssize}")
    print(f"dtb_size={dtb_size} dtb_addr={dtb_addr:#x} dtb_off={off:#x}")
    dtb = d[off:off+dtb_size]
    print(f"dtb magic={dtb[:4].hex()} (d7b7ab1e=MTK v2 container, d00dfeed=plain fdt)")
    if dtb[:4] == bytes.fromhex('d7b7ab1e'):
        # MTK v2 header: total, hdr_size, entry_size, count, ...
        total, hsz, esz, cnt = struct.unpack_from('>4I', dtb, 4)
        print(f"  container: total={total} hdr={hsz} entry={esz} count={cnt}")
        for i in range(cnt):
            e = 32 + i*esz
            fsz, foff = struct.unpack_from('>2I', dtb, e)
            fdt = dtb[foff:foff+fsz]
            print(f"  entry{i}: size={fsz} off={foff} magic={fdt[:4].hex()}")
            analyze(fdt)
    elif dtb[:4] == bytes.fromhex('d00dfeed'):
        analyze(dtb)

def analyze(fdt):
    if fdt[:4] != bytes.fromhex('d00dfeed'):
        print("    not an fdt"); return
    # parse fdt structure: find root node props
    off_struct = struct.unpack_from('>I', fdt, 8)[0]
    off_strings = struct.unpack_from('>I', fdt, 12)[0]
    p = off_struct
    has_fragment = False
    has_model = False
    has_memory = False
    depth = 0
    while p + 4 <= len(fdt):
        tok = struct.unpack_from('>I', fdt, p)[0]; p += 4
        if tok == 1:  # FDT_BEGIN_NODE
            end = fdt.index(b'\0', p)
            name = fdt[p:end].decode(errors='replace'); p = (end+4)&~3
            if name.startswith('fragment@'): has_fragment = True
            if name.startswith('memory') or name == 'memory': has_memory = True
        elif tok == 3:  # FDT_PROP
            ln, nameoff = struct.unpack_from('>2I', fdt, p); p += 8
            nm_end = fdt.index(b'\0', off_strings+nameoff)
            pname = fdt[off_strings+nameoff:nm_end].decode(errors='replace')
            if pname == 'model': has_model = True
            p = (p + ln + 3) & ~3
        elif tok == 2:  # END_NODE
            pass
        elif tok == 4:  # END
            break
        elif tok == 9:  # NOP
            pass
    print(f"    -> complete_fdt(model={has_model},memory={has_memory}) overlay(fragment={has_fragment})")

if __name__ == '__main__':
    main(sys.argv[1])
