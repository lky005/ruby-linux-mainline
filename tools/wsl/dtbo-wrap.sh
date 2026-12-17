#!/bin/bash
# Wrap a compiled DTB into the LK v2 DTBO container expected in the boot dtb section.
# Input:  <in.dtb>  (d00dfeed, from kernel build)
# Output: <out.dtbo> (d7b7ab1e header + d00dfeed payload)
#
# LK v2 layout (matches the validated old-repo packer):
#   32B header { magic, total, hdr_size=32, entry_size=32, entry_count=1,
#                hdr_offset=32, page=2048, version=0 }
#   32B entry  { fdt_size, fdt_offset=64, ... }
#   payload    = the fdt at offset 64
set -euo pipefail

IN=${1:?usage: dtbo-wrap.sh in.dtb out.dtbo}
OUT=${2:?usage: dtbo-wrap.sh in.dtb out.dtbo}

python3 - "$IN" "$OUT" <<'PY'
import struct, sys

inp, out = sys.argv[1], sys.argv[2]
dtb = open(inp, 'rb').read()
assert dtb[:4] == bytes.fromhex('d00dfeed'), "input is not an fdt"

MAGIC = 0xD7B7AB1E
hsz, esz = 32, 32
data_off = hsz + esz
total = data_off + len(dtb)
hdr = struct.pack(">8I", MAGIC, total, hsz, esz, 1, hsz, 2048, 0)
ent = struct.pack(">4I4I", len(dtb), data_off, 0, 0, 0, 0, 0, 0)

with open(out, 'wb') as f:
    f.write(hdr)
    f.write(ent)
    f.write(dtb)

print(f"wrote {out}: {total} bytes (hdr {hsz} + entry {esz} + fdt {len(dtb)})")
PY

python3 - "$OUT" <<'PY'
import struct, sys
d = open(sys.argv[1], 'rb').read()
assert d[:4] == struct.pack('>I', 0xD7B7AB1E), "dtbo magic mismatch"
assert d[64:68] == bytes.fromhex('d00dfeed'), "embedded fdt missing at offset 64"
print("verify OK: d7b7ab1e + d00dfeed@64")
PY
