#!/bin/bash
# L3.5b: pack pmdomain test image from current Image + ruby DTB.
set -euo pipefail
SRC=/path/to/ruby-linux-src
B=/path/to/ruby-linux-build
ART=/path/to/artifacts/l3_5
L1ART=/path/to/artifacts/l1
OLD=/path/to/ruby-mainline/artifacts/m1
WIN_TOOLS=/path/to/ruby-linux/tools
mkdir -p "$ART"

python3 "$WIN_TOOLS/wsl/l1-fix-cpio-uid0.py" "$L1ART/m2-initramfs.cpio"
python3 "$WIN_TOOLS/wsl/pack-boot.py" \
    --base "$OLD/backup/boot_a-stock.img" \
    --image "$B/arch/arm64/boot/Image" \
    --cpio "$L1ART/m2-initramfs.cpio" \
    --dtb "$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb" \
    --cmdline-append "panic=15 pstore clk_ignore_unused mtk_pmic_wrap.skip_init=1 fw_devlink=permissive" \
    --out "$ART/boot-l3_5-pmdomain.img" 2>&1 | tail -8

python3 "$WIN_TOOLS/wsl/dtb-section-analyze.py" "$ART/boot-l3_5-pmdomain.img" 2>&1 | grep -E "dtb_size|entry0|complete"
cp "$ART/boot-l3_5-pmdomain.img" /path/to/images/boot-l3_5-pmdomain.img
sha256sum "$ART/boot-l3_5-pmdomain.img" /path/to/images/boot-l3_5-pmdomain.img
