#!/bin/bash
# P0: fast, correct dtbs_check / dt_binding_check smoke tests.
#  1) single dtb via direct relative path (target is relative to
#     arch/arm64/boot/dts/, output lives in the BUILD dir)
#  2) single yaml via DT_SCHEMA_FILES (skips other vendors)
set -uo pipefail
export PATH="$HOME/.local/bin:$PATH"
SRC=/path/to/ruby-linux-src
B=/path/to/ruby-linux-build
cd "$SRC" || exit 2

# Pick a mediatek dtb that already exists in the BUILD tree.
DTB_REL="mediatek/mt8192-evb.dtb"
if [ ! -e "$B/arch/arm64/boot/dts/$DTB_REL" ]; then
    DTB_REL=$(cd "$B/arch/arm64/boot/dts" 2>/dev/null && ls mediatek/*.dtb 2>/dev/null | head -1)
fi
if [ -z "$DTB_REL" ]; then
    echo "ERROR: no mediatek dtb in build tree; build dtbs first" >&2
    exit 3
fi
echo "== single dtb: $DTB_REL =="
start=$(date +%s)
timeout 60 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" \
     CHECK_DTBS=y "$DTB_REL" 2>&1 | tail -8
rc=${PIPESTATUS[0]}
echo "single-dtb rc=$rc elapsed=$(( $(date +%s) - start ))s"

echo ""
echo "== single yaml binding check =="
start=$(date +%s)
timeout 120 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" \
     dt_binding_check DT_SCHEMA_FILES=Documentation/devicetree/bindings/arm/mediatek.yaml 2>&1 | tail -8
rc=${PIPESTATUS[0]}
echo "binding rc=$rc elapsed=$(( $(date +%s) - start ))s"
ls -la "$B/Documentation/devicetree/bindings/processed-schema.json" 2>/dev/null && echo SCHEMA_OK
