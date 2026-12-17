#!/bin/bash
# L12: build the kernel with the L9 charger/gauge plus the volume-key
# drivers (MT6359 PMIC keys + SoC KPD) and pack a zopfli boot image.
# Expects branch topic/keys-power checked out in $SRC.
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
SRC=/path/to/ruby-linux-src
B=/path/to/ruby-linux-build
FRAG=/path/to/ruby-linux/tools/kernel/ruby.config
WIN_TOOLS=/path/to/ruby-linux/tools
LOG=/path/to/artifacts/logs
ART=/path/to/artifacts/l12
mkdir -p "$LOG" "$ART"
cd "$SRC"

echo "== branch =="
git branch --show-current
git log --oneline -1

echo "== merge fragment =="
KCONFIG_CONFIG="$B/.config" ./scripts/kconfig/merge_config.sh -m -O "$B" \
    "$B/.config" "$FRAG" 2>&1 | tail -3
make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- olddefconfig >/dev/null

echo "== config assertions =="
CONF="$B/.config"
fail=0
for sym in CONFIG_MFD_MT6360 CONFIG_REGULATOR_MT6360 CONFIG_CHARGER_MT6360 \
           CONFIG_MEDIATEK_MT6359_AUXADC CONFIG_MT6359_GAUGE \
           CONFIG_KEYBOARD_MTK_PMIC CONFIG_KEYBOARD_MT6779 CONFIG_INPUT_EVDEV; do
    if grep -q "^${sym}=y$" "$CONF"; then
        echo "OK  $sym=y"
    else
        echo "BAD $sym missing"
        fail=1
    fi
done
[ "$fail" -eq 0 ] || { echo "CONFIG ASSERT FAILED"; exit 4; }

echo "== build Image (incremental) =="
start=$(date +%s); rc=0
timeout 1800 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" \
    Image >"$LOG/l12-keys-build.log" 2>&1 || rc=$?
echo "build rc=$rc elapsed=$(( $(date +%s) - start ))s"
if [ "$rc" -ne 0 ]; then
    tail -60 "$LOG/l12-keys-build.log"
    exit "$rc"
fi
sha256sum "$B/arch/arm64/boot/Image"
ls -la "$B/drivers/power/supply/mt6359-gauge.o" \
       "$B/drivers/input/keyboard/mtk-pmic-keys.o" \
       "$B/drivers/input/keyboard/mt6779-keypad.o"

echo "== build ruby DTB =="
rm -f "$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb"
DTB=$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb
timeout 180 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    DTC_FLAGS="-@" -j"$(nproc)" mediatek/mt6877-xiaomi-ruby.dtb \
    >"$LOG/l12-keys-dtb.log" 2>&1 || { tail -40 "$LOG/l12-keys-dtb.log"; exit 3; }
[ -s "$DTB" ] || { echo "DTB missing"; exit 2; }
sha256sum "$DTB"
dtc -I dtb -O dts "$DTB" 2>/dev/null | grep -c -E "keypad@10010000|mt6359-gauge" || true

echo "== dt-validate (fast, single dtb) =="
SCHEMA=$B/Documentation/devicetree/bindings/processed-schema.json
if [ -s "$SCHEMA" ]; then
    dt-validate -s "$SCHEMA" "$DTB" 2>&1 | rg -i "keypad|mt6359-gauge|battery|mt6360-chg" | head -20 || true
    echo "dt-validate done"
fi

echo "== pack boot image (zopfli) =="
BASE=/path/to/ruby-mainline/artifacts/m1/backup/boot_a-stock.img
CPIO=/path/to/artifacts/l10/stdinit-l10.cpio
OUT=$ART/boot-l12-keys.img
python3 "$WIN_TOOLS/wsl/pack-boot-zopfli.py" \
    --base "$BASE" --image "$B/arch/arm64/boot/Image" \
    --cpio "$CPIO" --dtb "$DTB" \
    --cmdline-append "panic=15 pstore clk_ignore_unused mtk_pmic_wrap.skip_init=1 fw_devlink=permissive" \
    --out "$OUT" >"$LOG/l12-keys-pack.log" 2>&1
tail -6 "$LOG/l12-keys-pack.log"
cp "$OUT" /path/to/images/boot-l12-keys.img
sha256sum "$OUT" /path/to/images/boot-l12-keys.img
echo "== done =="
