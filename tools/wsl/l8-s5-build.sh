#!/bin/sh
# S5 stage 2: merge topic/mt6359-poweroff into dev, rebuild Image + DTB.
set -e
export PATH="$HOME/.local/bin:$PATH"
K=/path/to/ruby-linux-src
B=/path/to/ruby-linux-build
FRAG=/path/to/ruby-linux/tools/kernel/ruby.config
cd "$K"

git checkout dev/ruby-7.3
if ! git merge-base --is-ancestor topic/mt6359-poweroff HEAD; then
	MSG=$(cat <<'EOF'
Merge topic/mt6359-poweroff: S5 power-off via the PMIC power hold

The firmware's PSCI SYSTEM_OFF does not cut power on this board, so
power off now clears the MT6359 PMIC power-hold bit like the vendor
kernel does. Includes the MFD cell, the poweroff driver and the
local-only lk-adapt DT node.
EOF
)
	git merge --no-ff topic/mt6359-poweroff -m "$MSG"
fi
git log --oneline -5

KCONFIG_CONFIG="$B/.config" "$K/scripts/kconfig/merge_config.sh" -m -O "$B" \
	"$B/.config" "$FRAG" 2>&1 | tail -6
timeout 120 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
	olddefconfig >/dev/null
grep -E '^CONFIG_(POWER_RESET_MT6359|MFD_MT6397|RTC_DRV_MT6397)' "$B/.config" || true

timeout 600 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j8 Image
timeout 120 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
	DTC_FLAGS=-@ -j8 mediatek/mt6877-xiaomi-ruby.dtb

echo "== dtb node check =="
dtc -I dtb -O dts "$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb" \
	2>/dev/null | grep -B1 -A1 'mt6359-pwrc' | head -8
echo "== dt-validate =="
if [ -f "$B/Documentation/devicetree/bindings/processed-schema.json" ]; then
	timeout 30 dt-validate \
		-s "$B/Documentation/devicetree/bindings/processed-schema.json" \
		"$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb" 2>&1 | tail -3 || true
fi
sha256sum "$B/arch/arm64/boot/Image" \
	"$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb"
echo BUILD_OK