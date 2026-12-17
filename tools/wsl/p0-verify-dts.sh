#!/bin/bash
# P0: dt_binding_check (single yaml) + dtbs_check (single dtb) — fast path.
# The old "CHECK_DTBS=1 dtbs" approach rebuilt every vendor's dtb; do not use it.
set -uo pipefail
export PATH="$HOME/.local/bin:$PATH"
SRC=/path/to/ruby-linux-src
B=/path/to/ruby-linux-build
LOG=/path/to/artifacts/logs
mkdir -p "$LOG"
cd "$SRC" || exit 2

echo "== dt_binding_check (single yaml, mediatek.yaml) =="
timeout 120 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" \
     dt_binding_check DT_SCHEMA_FILES=Documentation/devicetree/bindings/arm/mediatek.yaml \
     >"$LOG/dt-binding-check.log" 2>&1
echo "binding rc=$?"

DTB_REL=mediatek/mt8192-evb.dtb
[ -e "$B/arch/arm64/boot/dts/$DTB_REL" ] || \
    DTB_REL=$(cd "$B/arch/arm64/boot/dts" && ls mediatek/*.dtb | head -1)
echo "== dtbs_check (single dtb, $DTB_REL) =="
timeout 60 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" \
     CHECK_DTBS=y "$DTB_REL" >"$LOG/dtbs-check.log" 2>&1
echo "dtbs rc=$?"

echo "== direct dt-validate (fast, no kbuild scan) =="
S="$B/Documentation/devicetree/bindings/processed-schema.json"
dt-validate -s "$S" "$B/arch/arm64/boot/dts/$DTB_REL"; echo "dt-validate rc=$?"

echo "== warnings in single-dtb check =="
grep -E "does not match|Warning \(|Error" "$LOG/dtbs-check.log" | head -5

