#!/bin/bash
# Byte-level diff between old-packer image and new-packer image, same inputs.
set -u
OLD=/path/to/ruby-mainline/artifacts/m2/boot-m2.img
NEW=/path/to/artifacts/l1/boot-7215-newpacker.img
echo "sizes: old=$(stat -c%s "$OLD") new=$(stat -c%s "$NEW")"
echo "sha old=$(sha256sum "$OLD"|cut -d' ' -f1)"
echo "sha new=$(sha256sum "$NEW"|cut -d' ' -f1)"

python3 - "$OLD" "$NEW" <<'PY'
import sys, struct, zlib
old=open(sys.argv[1],'rb').read()
new=open(sys.argv[2],'rb').read()

def hdr(d):
    page=struct.unpack_from('<I',d,36)[0]
    ks=struct.unpack_from('<I',d,8)[0]; rs=struct.unpack_from('<I',d,16)[0]; ss=struct.unpack_from('<I',d,24)[0]
    koff=page; roff=page+((ks+page-1)//page)*page
    soff=roff+((rs+page-1)//page)*page
    doff=soff+((ss+page-1)//page)*page
    return page,ks,rs,ss,koff,roff,soff,doff

for name,d in (("OLD",old),("NEW",new)):
    page,ks,rs,ss,koff,roff,soff,doff=hdr(d)
    print(f"{name}: page={page} ksize={ks} rsize={rs} koff={koff:#x} roff={roff:#x} doff={doff:#x}")

# compare header first 64 bytes
print("header[0:64] equal:", old[:64]==new[:64])
print("cmdline equal:", old[64:64+512]==new[64:64+512])

# compare decompressed kernel raw
page,ks,rs,ss,koff,roff,soff,doff=hdr(old)
raw_o=zlib.decompress(old[koff:koff+ks],16+zlib.MAX_WBITS)
raw_n=zlib.decompress(new[koff:koff+ks],16+zlib.MAX_WBITS)
print(f"raw old={len(raw_o)} new={len(raw_n)}")
print("raw equal:", raw_o==raw_n)
if raw_o!=raw_n:
    # find first diff
    for i in range(min(len(raw_o),len(raw_n))):
        if raw_o[i]!=raw_n[i]:
            print(f"first raw diff at {i:#x}: old={raw_o[i]:02x} new={raw_n[i]:02x}")
            # context: is it shim or image?
            print("  region:", "shim" if i<0x14000 else "image")
            break
    # compare shim (first 0x14000)
    shim_o=raw_o[:0x14000]; shim_n=raw_n[:0x14000]
    print("shim equal:", shim_o==shim_n, f"len o={len(shim_o)} n={len(shim_n)}")
    # compare image region
    img_o=raw_o[0x14000:]; img_n=raw_n[0x14000:]
    print("image equal:", img_o==img_n, f"len o={len(img_o)} n={len(img_n)}")

# ramdisk compare
print("ramdisk equal:", old[roff:roff+rs]==new[roff:roff+rs])
# dtb compare
print("dtb section equal:", old[doff:doff+0x30000]==new[doff:doff+0x30000])
PY
