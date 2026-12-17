#!/bin/bash
# L9 P2.1: build kernel with the read-only MT6359 gauge and pack a boot image.
# Expects topic/mt6359-gauge checked out (l9-gauge-prep.sh).
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
SRC=/path/to/ruby-linux-src
B=/path/to/ruby-linux-build
FRAG=/path/to/ruby-linux/tools/kernel/ruby.config
WIN_TOOLS=/path/to/ruby-linux/tools
LOG=/path/to/artifacts/logs
ART=/path/to/artifacts/l9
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
           CONFIG_MEDIATEK_MT6359_AUXADC CONFIG_MT6359_GAUGE; do
    if grep -q "^${sym}=y$" "$CONF"; then
        echo "OK  $sym=y"
    else
        echo "BAD $sym missing"
        fail=1
    fi
done
for sym in CONFIG_TYPEC_TCPCI_MT6360 CONFIG_LEDS_MT6360 CONFIG_MEDIATEK_MT6360_ADC; do
    if grep -q "^${sym}=y$" "$CONF"; then
        echo "BAD $sym enabled"
        fail=1
    else
        echo "OK  $sym off"
    fi
done
[ "$fail" -eq 0 ] || { echo "CONFIG ASSERT FAILED"; exit 4; }

echo "== build Image (incremental) =="
start=$(date +%s); rc=0
timeout 900 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" \
    Image >"$LOG/l9-gauge-build.log" 2>&1 || rc=$?
echo "build rc=$rc elapsed=$(( $(date +%s) - start ))s"
if [ "$rc" -ne 0 ]; then
    tail -60 "$LOG/l9-gauge-build.log"
    exit "$rc"
fi
sha256sum "$B/arch/arm64/boot/Image"
ls -la "$B/drivers/power/supply/mt6359-gauge.o" "$B/drivers/iio/adc/mt6359-auxadc.o"

echo "== build ruby DTB =="
rm -f "$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb"
timeout 180 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    DTC_FLAGS="-@" -j"$(nproc)" mediatek/mt6877-xiaomi-ruby.dtb \
    >"$LOG/l9-gauge-dtb.log" 2>&1 || { tail -40 "$LOG/l9-gauge-dtb.log"; exit 3; }
DTB=$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb
[ -s "$DTB" ] || { echo "DTB missing"; exit 2; }
sha256sum "$DTB"
dtc -I dtb -O dts "$DTB" 2>/dev/null | grep -c "mt6359-gauge" || true

echo "== dt-validate (fast, single dtb) =="
SCHEMA=$B/Documentation/devicetree/bindings/processed-schema.json
if [ -s "$SCHEMA" ]; then
    dt-validate -s "$SCHEMA" "$DTB" 2>&1 | rg -i "mt6359-gauge|battery-simple|mt6359-auxadc|mt6360-chg" | head -12 || true
    echo "dt-validate done"
fi

echo "== pack boot image (standard initramfs) =="
bash "$WIN_TOOLS/wsl/l8-build-stdinit.sh" >"$LOG/l9-gauge-pack.log" 2>&1
tail -4 "$LOG/l9-gauge-pack.log"
cp /path/to/images/boot-l8-stdinit.img "$ART/boot-l9-gauge.img"
cp "$ART/boot-l9-gauge.img" /path/to/images/boot-l9-gauge.img
sha256sum "$ART/boot-l9-gauge.img" /path/to/images/boot-l9-gauge.img
echo BUILD_DONE