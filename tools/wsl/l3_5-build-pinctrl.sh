#!/bin/bash
# L3.5a: build pinctrl-mt6877 driver + ruby DTB (current kernel branch).
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
SRC=/path/to/ruby-linux-src
B=/path/to/ruby-linux-build
FRAG=/path/to/ruby-linux/tools/kernel/ruby.config
LOG=/path/to/artifacts/logs
mkdir -p "$LOG"
cd "$SRC"

echo "== merge fragment =="
KCONFIG_CONFIG="$B/.config" ./scripts/kconfig/merge_config.sh -m -O "$B" \
    "$B/.config" "$FRAG" 2>&1 | tail -4
make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- olddefconfig >/dev/null

echo "== key opts =="
for o in CONFIG_PINCTRL CONFIG_PINCTRL_MT6877 CONFIG_EINT_MTK; do
    grep -E "^${o}=|^# ${o} is not set" "$B/.config" || echo "MISSING $o"
done

echo "== build Image (incremental) =="
start=$(date +%s)
timeout 600 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" \
    Image >"$LOG/l3_5-pinctrl-image.log" 2>&1
rc=$?
echo "build rc=$rc elapsed=$(( $(date +%s) - start ))s"
if [ "$rc" -ne 0 ]; then tail -30 "$LOG/l3_5-pinctrl-image.log"; exit "$rc"; fi
ls -la "$B/arch/arm64/boot/Image"
sha256sum "$B/arch/arm64/boot/Image"

echo "== build ruby DTB (-@) =="
rm -f "$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb"
timeout 120 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    DTC_FLAGS="-@" -j"$(nproc)" mediatek/mt6877-xiaomi-ruby.dtb \
    >"$LOG/l3_5-pinctrl-dtb.log" 2>&1
DTB=$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb
[ -s "$DTB" ] || { echo "DTB missing"; exit 2; }
ls -la "$DTB"
sha256sum "$DTB"
