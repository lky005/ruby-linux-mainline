#!/bin/bash
# L3 UFS: add infra_ao UFS resets on topic/ufs-mt6877, update topic/dts-mt6877-v2,
# run dt-validate on mainline DTB, integrate into dev/ruby-7.3, build Image+DTB,
# and pack boot-l3-ufs.img (reusing 0:0-fixed m2-initramfs.cpio).
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"

SRC=/path/to/ruby-linux-src
B=/path/to/ruby-linux-build
ART=/path/to/artifacts/l3
L1ART=/path/to/artifacts/l1
OLD=/path/to/ruby-mainline/artifacts/m1
DTS_SRC=/path/to/ruby-linux/tools/kernel/dts
DTS_DST=$SRC/arch/arm64/boot/dts/mediatek
WIN_TOOLS=/path/to/ruby-linux/tools
SCHEMA="$B/Documentation/devicetree/bindings/processed-schema.json"

mkdir -p "$ART"
cd "$SRC"
git merge --abort 2>/dev/null || true

echo "== 1. update topic/ufs-mt6877 (infra_ao UFS reset controller) =="
if git show-ref --verify --quiet refs/heads/topic/ufs-mt6877; then
    git switch topic/ufs-mt6877
    git reset --hard topic/clk-mt6877
else
    git switch -c topic/ufs-mt6877 topic/clk-mt6877
fi

python3 - "$SRC/drivers/clk/mediatek/clk-mt6877-infra_ao.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
if '#include "reset.h"' not in s:
    s = s.replace('#include "clk-mtk.h"\n', '#include "clk-mtk.h"\n#include "reset.h"\n', 1)

rst_block = """static u16 infra_ao_rst_ofs[] = {
\tINFRA_RST1_SET_OFFSET,
\tINFRA_RST2_SET_OFFSET,
\tINFRA_RST3_SET_OFFSET,
};

static u16 infra_ao_rst_idx_map[] = {
\t[0] = 0 * RST_NR_PER_BANK + 15, /* UFS HCI reset */
\t[1] = 1 * RST_NR_PER_BANK + 7,  /* UFS UniPro reset */
\t[2] = 2 * RST_NR_PER_BANK + 21, /* UFS Crypto reset */
};

static const struct mtk_clk_rst_desc infra_ao_rst_desc = {
\t.version = MTK_RST_SET_CLR,
\t.rst_bank_ofs = infra_ao_rst_ofs,
\t.rst_bank_nr = ARRAY_SIZE(infra_ao_rst_ofs),
\t.rst_idx_map = infra_ao_rst_idx_map,
\t.rst_idx_map_nr = ARRAY_SIZE(infra_ao_rst_idx_map),
};

static const struct mtk_clk_desc infra_ao_desc = {
\t.clks = infra_ao_clks,
\t.num_clks = ARRAY_SIZE(infra_ao_clks),
\t.rst_desc = &infra_ao_rst_desc,
};"""

old_desc = """static const struct mtk_clk_desc infra_ao_desc = {
\t.clks = infra_ao_clks,
\t.num_clks = ARRAY_SIZE(infra_ao_clks),
};"""
assert old_desc in s, "infra_ao_desc not found"
s = s.replace(old_desc, rst_block, 1)
p.write_text(s)
PY
git add drivers/clk/mediatek/clk-mt6877-infra_ao.c
git commit -m "clk: mediatek: mt6877: expose UFS reset lines in infracfg_ao"

echo "== 2. update topic/dts-mt6877-v2 (pure mainline DTS) & dt-validate =="
git switch topic/dts-mt6877-v2
cp "$DTS_SRC/mt6877.dtsi" "$DTS_DST/mt6877.dtsi"
cp "$DTS_SRC/mt6877-xiaomi-ruby.dts" "$DTS_DST/mt6877-xiaomi-ruby.dts"
chmod 644 "$DTS_DST/mt6877.dtsi" "$DTS_DST/mt6877-xiaomi-ruby.dts"
if ! git diff --quiet -- arch/arm64/boot/dts/mediatek/; then
    git add arch/arm64/boot/dts/mediatek/mt6877.dtsi arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dts
    git commit -m "arm64: dts: mediatek: mt6877/ruby add UFS host, M-PHY, and fixed rails"
fi

rm -f "$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb"
timeout 60 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- mediatek/mt6877-xiaomi-ruby.dtb
if [ -f "$SCHEMA" ] && command -v dt-validate >/dev/null 2>&1; then
    echo "--- dt-validate (mainline DTB) ---"
    dt-validate -s "$SCHEMA" "$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb" 2>&1 || true
fi

echo "== 3. update topic/boot-adapt & integrate into dev/ruby-7.3 =="
python3 "$WIN_TOOLS/wsl/l1-gen-lk-adapt.py" "$DTS_SRC/mt6877-xiaomi-ruby-lk-adapt.dtsi"
git switch topic/boot-adapt
git reset --hard topic/dts-mt6877-v2
cp "$DTS_SRC/mt6877-xiaomi-ruby-lk-adapt.dtsi" "$DTS_DST/mt6877-xiaomi-ruby-lk-adapt.dtsi"
chmod 644 "$DTS_DST/mt6877-xiaomi-ruby-lk-adapt.dtsi"
if ! grep -q "mt6877-xiaomi-ruby-lk-adapt.dtsi" "$DTS_DST/mt6877-xiaomi-ruby.dts"; then
    printf '\n#include "mt6877-xiaomi-ruby-lk-adapt.dtsi"\n' >> "$DTS_DST/mt6877-xiaomi-ruby.dts"
fi
git add arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby-lk-adapt.dtsi arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dts
git commit -m "NON-UPSTREAMABLE: boot-adapt: add LK bootloader DT compatibility shell"

git switch dev/ruby-7.3
git reset --hard topic/clk-mt6877
git merge --no-edit topic/usb-mt6877
git merge --no-edit topic/ufs-mt6877
git merge --no-edit topic/boot-adapt

echo "== 4. check safety paths (upstream-diff) =="
bash "$WIN_TOOLS/kernel/upstream-diff.sh" || true

echo "== 5. incremental build Image & self-DTB (-@) =="
timeout 180 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" Image
timeout 60 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- DTC_FLAGS="-@" -j"$(nproc)" mediatek/mt6877-xiaomi-ruby.dtb

DTB=$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb
[ -s "$DTB" ] || { echo "DTB missing"; exit 2; }
if [ -f /tmp/dtbo_0.dtb ]; then
    fdtoverlay -i "$DTB" -o /tmp/overlaid-l3-test.dtb /tmp/dtbo_0.dtb
    echo "fdtoverlay rc=$?"
fi

echo "== 6. ensure 0:0 cpio & pack boot-l3-ufs.img =="
python3 "$WIN_TOOLS/wsl/l1-fix-cpio-uid0.py" "$L1ART/m2-initramfs.cpio"
python3 "$WIN_TOOLS/wsl/pack-boot.py" \
    --base "$OLD/backup/boot_a-stock.img" \
    --image "$B/arch/arm64/boot/Image" \
    --cpio "$L1ART/m2-initramfs.cpio" \
    --dtb "$DTB" \
    --cmdline-append "panic=15 pstore clk_ignore_unused mtk_pmic_wrap.skip_init=1 fw_devlink=permissive" \
    --out "$ART/boot-l3-ufs.img" 2>&1 | tail -8

cp "$ART/boot-l3-ufs.img" /path/to/images/boot-l3-ufs.img
sha256sum "$ART/boot-l3-ufs.img" /path/to/images/boot-l3-ufs.img
