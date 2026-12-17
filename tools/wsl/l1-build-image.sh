#!/bin/bash
# L1: rebuild kernel Image with the bring-up fragment (incremental).
set -uo pipefail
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
for o in CONFIG_DEVMEM CONFIG_STRICT_DEVMEM CONFIG_PSTORE_RAM CONFIG_BLK_DEV_INITRD CONFIG_ARCH_MEDIATEK; do
    grep -E "^${o}=|^# ${o} is not set" "$B/.config" || echo "MISSING $o"
done

echo "== build Image (incremental) =="
start=$(date +%s)
timeout 1200 make O="$B" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" \
    Image >"$LOG/l1-image.log" 2>&1
rc=$?
echo "build rc=$rc elapsed=$(( $(date +%s) - start ))s"
if [ "$rc" -ne 0 ]; then tail -25 "$LOG/l1-image.log"; exit "$rc"; fi

ls -la "$B/arch/arm64/boot/Image"
sha256sum "$B/arch/arm64/boot/Image"
