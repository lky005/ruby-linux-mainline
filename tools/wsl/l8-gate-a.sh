#!/bin/bash
# L8 Gate A: rebuild board DTB and validate with the processed schema.
set -u
cd /path/to/ruby-linux-src || exit 1
export PATH="$HOME/.local/bin:$PATH"
B=/path/to/ruby-linux-build
DTB=$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb

echo "== build dtb =="
timeout 240 make O=$B ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
	mediatek/mt6877-xiaomi-ruby.dtb || exit 1
echo DTB_BUILD_OK
ls -la "$DTB"

echo "== dt-validate =="
dt-validate -s "$B/Documentation/devicetree/bindings/processed-schema.json" "$DTB" > /tmp/dtvalidate-ruby.log 2>&1
rc=$?
echo "DTVALIDATE_RC=$rc"
echo "warnings=$(grep -c 'Warning' /tmp/dtvalidate-ruby.log || true)"
echo "== focused lines =="
grep -iE "mfgao|alloc-range|linux,cma|ssmr|error" /tmp/dtvalidate-ruby.log | head -20 || true
tail -5 /tmp/dtvalidate-ruby.log
