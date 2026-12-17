#!/bin/bash
# L1: install the DTS into the kernel tree, wire the Makefile, build the dtb,
# and validate it with dt-validate.
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
SRC=/path/to/ruby-linux-src
B=/path/to/ruby-linux-build
DTS_SRC=/path/to/ruby-linux/tools/kernel/dts
DTS_DST=$SRC/arch/arm64/boot/dts/mediatek

cp "$DTS_SRC/mt6877.dtsi" "$DTS_DST/mt6877.dtsi"
cp "$DTS_SRC/mt6877-xiaomi-ruby.dts" "$DTS_DST/mt6877-xiaomi-ruby.dts"
# Windows-side copies carry exec bits; strip them (checkpatch ERROR otherwise).
chmod 644 "$DTS_DST/mt6877.dtsi" "$DTS_DST/mt6877-xiaomi-ruby.dts"

# Wire into Makefile if absent.
MK=$DTS_DST/Makefile
if ! grep -q "mt6877-xiaomi-ruby.dtb" "$MK"; then
    echo "dtb-\$(CONFIG_ARCH_MEDIATEK) += mt6877-xiaomi-ruby.dtb" >> "$MK"
    echo "added Makefile entry"
fi

cd "$SRC"
echo "== build dtb =="
timeout 120 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" \
    mediatek/mt6877-xiaomi-ruby.dtb 2>&1 | tail -15
echo "build rc=${PIPESTATUS[0]}"

DTB=$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb
ls -la "$DTB" || { echo "DTB missing"; exit 2; }

echo "== dt-validate =="
S=$B/Documentation/devicetree/bindings/processed-schema.json
if [ -f "$S" ]; then
    dt-validate -s "$S" "$DTB"; echo "dt-validate rc=$?"
else
    echo "no processed-schema.json; run dt_binding_check first"
fi

echo "== structure sanity =="
dtc -I dtb -O dts "$DTB" 2>/dev/null | grep -E "model =|compatible =|cpu@|memory@|ramoops|serial@|interrupt-controller@|arm,armv8-timer" | head -30
