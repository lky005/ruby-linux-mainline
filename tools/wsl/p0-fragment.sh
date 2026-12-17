#!/bin/bash
# P0: verify the fragment merge mechanism works (does not do a full build).
# Uses the official merge_config.sh with -m (merge into existing .config).
set -euo pipefail
SRC=/path/to/ruby-linux-src
BUILD=/path/to/ruby-linux-build
FRAG=/path/to/ruby-linux/tools/kernel/ruby.config
cd "$SRC"

make O="$BUILD" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- defconfig >/dev/null

echo "== merge fragment (-m into existing .config) =="
KCONFIG_CONFIG="$BUILD/.config" ./scripts/kconfig/merge_config.sh -m -O "$BUILD" \
    "$BUILD/.config" "$FRAG" 2>&1 | tail -6

make O="$BUILD" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- olddefconfig >/dev/null

echo "== check resulting options =="
fail=0
for opt in CONFIG_PSTORE_RAM CONFIG_PSTORE_COMPRESS CONFIG_USB_CONFIGFS_NCM \
           CONFIG_USB_MTU3 CONFIG_MEDIATEK_WATCHDOG CONFIG_PSTORE_PMSG \
           CONFIG_ARCH_MEDIATEK; do
    if grep -qE "^${opt}=y" "$BUILD/.config"; then
        echo "OK   $opt"
    else
        echo "MISS $opt"; fail=1
    fi
done
exit $fail
