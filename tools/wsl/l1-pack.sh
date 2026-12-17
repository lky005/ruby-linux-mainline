#!/bin/bash
# L1: package boot image = stock base + new Image + old initramfs + our DTB
# (wrapped in the LK v2 DTBO container).
set -euo pipefail
SRC=/path/to/ruby-linux-src
B=/path/to/ruby-linux-build
ART=/path/to/artifacts/l1
OLD=/path/to/ruby-mainline/artifacts/m1
mkdir -p "$ART"

STOCK=$OLD/backup/boot_a-stock.img
IMAGE=$B/arch/arm64/boot/Image
CPIO=$OLD/initramfs.cpio.gz          # screen-log init (raw, not gzip? verify)
DTB=$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb

for f in "$STOCK" "$IMAGE" "$DTB"; do
    [ -f "$f" ] || { echo "MISSING $f"; exit 2; }
done

# pack-boot expects an uncompressed cpio. The old artifact is gzip; decompress.
if file "$CPIO" | grep -q gzip; then
    zcat "$CPIO" > "$ART/initramfs.cpio"
    CPIO=$ART/initramfs.cpio
fi

echo "== wrap dtb into LK v2 container =="
bash /path/to/ruby-linux/tools/wsl/dtbo-wrap.sh "$DTB" "$ART/ruby.dtbo"

echo "== pack boot image =="
python3 /path/to/ruby-linux/tools/wsl/pack-boot.py \
    --base "$STOCK" \
    --image "$IMAGE" \
    --cpio "$CPIO" \
    --dtb "$DTB" \
    --cmdline-append "panic=15 pstore clk_ignore_unused" \
    --out "$ART/boot-l1.img" 2>&1 | tail -8

echo "== verify dtb section =="
python3 /path/to/ruby-linux/tools/wsl/dtb-section-analyze.py "$ART/boot-l1.img"

echo "== copy to /path/to/images =="
cp "$ART/boot-l1.img" /path/to/images/boot-l1.img 2>/dev/null && echo "copied to /path/to/images/boot-l1.img" || echo "/path/to/images copy skipped"
ls -la "$ART/boot-l1.img"
sha256sum "$ART/boot-l1.img"
