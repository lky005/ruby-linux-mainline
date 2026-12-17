#!/bin/sh
# Read-only register dump from the device (initramfs busybox devmem).
# Runs ON THE DEVICE via rubyssh -i. Never writes; diagnostics only.
# Usage: reg-dump.sh  (no args) -> prints the standard bring-up register set
set -u

dump() {
    name=$1; addr=$2
    val=$(busybox devmem "$addr" 32 2>/dev/null || echo "ERR")
    printf "%-22s %s = %s\n" "$name" "$addr" "$val"
}

echo "== SPM / scpsys =="
dump "SPM_PWR_STATUS"   0x10006000
dump "XPU_STA"          0x10006000   # placeholder; adjust per regmap
echo "== GPU (0x13000000) =="
dump "GPU_ID"           0x13000000
dump "SHADER_PRESENT"   0x13000100
dump "TILER_PRESENT"    0x13000110
dump "L2_PRESENT"       0x13000120
dump "SHADER_READY"     0x13000140
dump "TILER_READY"      0x13000150
dump "L2_READY"         0x13000160
echo "== mfgcfg (0x13fbf000) =="
dump "MFGCFG_CG_STA"    0x13fbf000
dump "MFGCFG_QCHANNEL"  0x13fbf0b0
echo "== MFGAO PLL (0x13fa0000) =="
dump "PLL1_CON0"        0x13fa0008
dump "PLL1_CON3"        0x13fa0014
echo "done (read-only)"
