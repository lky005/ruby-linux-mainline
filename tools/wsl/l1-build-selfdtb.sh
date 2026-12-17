#!/bin/bash
# Build self-developed mainline DTB + isolated boot-adapt shell, wrap in LK v2
# DTBO container, and pack boot-l1-selfdtb.img reusing the verified 7.3.7 Image.
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"

SRC=/path/to/ruby-linux-src
B=/path/to/ruby-linux-build
ART=/path/to/artifacts/l1
OLD=/path/to/ruby-mainline/artifacts/m1
DTS_SRC=/path/to/ruby-linux/tools/kernel/dts
DTS_DST=$SRC/arch/arm64/boot/dts/mediatek
WIN_TOOLS=/path/to/ruby-linux/tools

echo "== 1. regenerate mt6877-xiaomi-ruby-lk-adapt.dtsi =="
python3 "$WIN_TOOLS/wsl/l1-gen-lk-adapt.py" "$DTS_SRC/mt6877-xiaomi-ruby-lk-adapt.dtsi"

echo "== 2. update topic/dts-mt6877-v2 (pure mainline DTS) and topic/boot-adapt =="
cd "$SRC"
git merge --abort 2>/dev/null || true
if git show-ref --verify --quiet refs/heads/topic/dts-mt6877-v2; then
    git switch topic/dts-mt6877-v2
else
    git switch -c topic/dts-mt6877-v2 topic/clk-mt6877
fi
cp "$DTS_SRC/mt6877.dtsi" "$DTS_DST/mt6877.dtsi"
cp "$DTS_SRC/mt6877-xiaomi-ruby.dts" "$DTS_DST/mt6877-xiaomi-ruby.dts"
chmod 644 "$DTS_DST/mt6877.dtsi" "$DTS_DST/mt6877-xiaomi-ruby.dts"
if ! git diff --quiet -- arch/arm64/boot/dts/mediatek/; then
    git add arch/arm64/boot/dts/mediatek/mt6877.dtsi arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dts
    git commit -m "arm64: dts: mediatek: mt6877/ruby mainline soc, clk, uart, mtu3/tphy"
fi

if git show-ref --verify --quiet refs/heads/topic/boot-adapt; then
    git switch topic/boot-adapt
    git reset --hard topic/dts-mt6877-v2
else
    git switch -c topic/boot-adapt topic/dts-mt6877-v2
fi
cp "$DTS_SRC/mt6877-xiaomi-ruby-lk-adapt.dtsi" "$DTS_DST/mt6877-xiaomi-ruby-lk-adapt.dtsi"
chmod 644 "$DTS_DST/mt6877-xiaomi-ruby-lk-adapt.dtsi"
if ! grep -q "mt6877-xiaomi-ruby-lk-adapt.dtsi" "$DTS_DST/mt6877-xiaomi-ruby.dts"; then
    printf '\n#include "mt6877-xiaomi-ruby-lk-adapt.dtsi"\n' >> "$DTS_DST/mt6877-xiaomi-ruby.dts"
fi
git add arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby-lk-adapt.dtsi arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dts
git commit -m "NON-UPSTREAMABLE: boot-adapt: add LK bootloader DT compatibility shell"

echo "== 3. integrate cleanly into dev/ruby-7.3 =="
git merge --abort 2>/dev/null || true
git switch dev/ruby-7.3
git reset --hard topic/clk-mt6877
git merge --no-edit topic/usb-mt6877
git merge --no-edit topic/boot-adapt

echo "== 4. compile single DTB with DTC_FLAGS=-@ (__symbols__ for dtbo overlay) =="
timeout 120 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- DTC_FLAGS="-@" -j"$(nproc)" mediatek/mt6877-xiaomi-ruby.dtb
DTB=$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb
[ -s "$DTB" ] || { echo "DTB empty/missing"; exit 2; }
ls -la "$DTB"

echo "== 4b. offline fdtoverlay test against stock dtbo.img entry0 =="
if [ -f /tmp/dtbo_0.dtb ]; then
    fdtoverlay -i "$DTB" -o /tmp/overlaid-test.dtb /tmp/dtbo_0.dtb
    echo "fdtoverlay rc=$?"
fi

echo "== 5. ensure 0:0 ownership in m2-initramfs.cpio & pack boot-l1-selfdtb.img =="
python3 "$WIN_TOOLS/wsl/l1-fix-cpio-uid0.py" "$ART/m2-initramfs.cpio"
python3 "$WIN_TOOLS/wsl/pack-boot.py" \
    --base "$OLD/backup/boot_a-stock.img" \
    --image "$B/arch/arm64/boot/Image" \
    --cpio "$ART/m2-initramfs.cpio" \
    --dtb "$DTB" \
    --cmdline-append "panic=15 pstore clk_ignore_unused mtk_pmic_wrap.skip_init=1 fw_devlink=permissive" \
    --out "$ART/boot-l1-selfdtb.img" 2>&1 | tail -8

python3 "$WIN_TOOLS/wsl/dtb-section-analyze.py" "$ART/boot-l1-selfdtb.img" 2>&1 | grep -E "dtb_size|entry0|complete"
cp "$ART/boot-l1-selfdtb.img" /path/to/images/boot-l1-selfdtb.img
sha256sum "$ART/boot-l1-selfdtb.img"
