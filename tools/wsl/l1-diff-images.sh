#!/bin/bash
# Compare the working (m2) boot image against the failing (L1) one, focusing on
# the dtb section and overall layout.
set -u
TOOLS=/path/to/ruby-linux/tools/wsl
M2=/path/to/ruby-mainline/artifacts/m2/boot-m2.img
M1=/path/to/ruby-mainline/artifacts/m1/boot-m1.img
L1=/path/to/artifacts/l1/boot-l1.img

for img in "$M2" "$M1" "$L1"; do
    echo "############ $img"
    [ -f "$img" ] || { echo "  MISSING"; continue; }
    python3 "$TOOLS/dtb-section-analyze.py" "$img" 2>&1 | sed 's/^/  /'
    echo ""
done

echo "############ header field diff (v2: ksize@8 rsize@16 page@36 dtb_size@1648 dtb_addr@1652)"
python3 - "$M2" "$L1" <<'PY'
import struct, sys
def hdr(p):
    d=open(p,'rb').read()
    return dict(
        ksize=struct.unpack_from('<I',d,8)[0],
        kaddr=struct.unpack_from('<I',d,12)[0],
        rsize=struct.unpack_from('<I',d,16)[0],
        raddr=struct.unpack_from('<I',d,20)[0],
        page=struct.unpack_from('<I',d,36)[0],
        dtb_size=struct.unpack_from('<I',d,1648)[0],
        dtb_addr=struct.unpack_from('<Q',d,1652)[0],
        magic=d[:8],
    )
for p in sys.argv[1:]:
    try:
        h=hdr(p); print(p.split('/')[-1], {k:(hex(v) if isinstance(v,int) else v) for k,v in h.items()})
    except Exception as e:
        print(p, "ERR", e)
PY

echo ""
echo "############ raw dtb section header bytes (m2 vs l1, first 96 bytes)"
python3 - "$M2" "$L1" <<'PY'
import struct, sys
def dtb_off(d):
    page=struct.unpack_from('<I',d,36)[0]
    ks=struct.unpack_from('<I',d,8)[0]; rs=struct.unpack_from('<I',d,16)[0]; ss=struct.unpack_from('<I',d,24)[0]
    o=page
    o+=((ks+page-1)//page)*page
    o+=((rs+page-1)//page)*page
    o+=((ss+page-1)//page)*page
    return o
for p in sys.argv[1:]:
    d=open(p,'rb').read(); o=dtb_off(d)
    sec=d[o:o+96]
    print(p.split('/')[-1], "off",hex(o))
    print("  ", sec[:32].hex(' '))
    print("  ", sec[32:64].hex(' '))
    print("  ", sec[64:96].hex(' '))
PY
