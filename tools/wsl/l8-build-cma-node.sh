#!/bin/bash
# L8 S1: build boot-l8-cma-node.img
#   = L7 kernel + L8 DTS (linux,cma node, ssmr typo fix) + mfgao pr_info cleanup.
#   No "cma=256M" on the command line; CMA comes from the DT node.
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
K=/path/to/ruby-linux-src
B=/path/to/ruby-linux-build
WIN_TOOLS=/path/to/ruby-linux/tools
L8ART=/path/to/artifacts/l8
OLD=/path/to/ruby-mainline/artifacts/m1
LOG=/path/to/artifacts/logs
mkdir -p "$L8ART" "$LOG"
cd "$K"

echo "== olddefconfig =="
timeout 120 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- olddefconfig \
	>"$LOG/l8-cma-cfg.log" 2>&1

echo "== build Image (-j8) =="
start=$(date +%s); rc=0
timeout 900 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j8 \
	Image >"$LOG/l8-cma-build.log" 2>&1 || rc=$?
echo "build rc=$rc elapsed=$(( $(date +%s) - start ))s"
[ "$rc" -eq 0 ] || { tail -40 "$LOG/l8-cma-build.log"; exit "$rc"; }
sha256sum "$B/arch/arm64/boot/Image"

echo "== build DTB (-@) =="
rm -f "$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb"
timeout 180 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
	DTC_FLAGS="-@" -j8 mediatek/mt6877-xiaomi-ruby.dtb \
	>"$LOG/l8-cma-dtb.log" 2>&1
DTB=$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb
sha256sum "$DTB"

echo "== pack boot-l8-cma-node.img =="
python3 "$WIN_TOOLS/wsl/pack-boot.py" \
	--base "$OLD/backup/boot_a-stock.img" \
	--image "$B/arch/arm64/boot/Image" \
	--cpio "$L8ART/../l7/l7-initramfs.cpio" \
	--dtb "$DTB" \
	--cmdline-append "panic=15 pstore clk_ignore_unused mtk_pmic_wrap.skip_init=1 fw_devlink=permissive" \
	--out "$L8ART/boot-l8-cma-node.img" 2>&1 | tail -4
cp "$L8ART/boot-l8-cma-node.img" /path/to/images/boot-l8-cma-node.img
sha256sum "$L8ART/boot-l8-cma-node.img" /path/to/images/boot-l8-cma-node.img
echo BUILD_DONE
