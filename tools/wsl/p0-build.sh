#!/bin/bash
# P0: build baseline v7.3.7 with arm64 defconfig, time full build, record sha.
set -euo pipefail

SRC=/path/to/ruby-linux-src
BUILD=/path/to/ruby-linux-build
LOG=/path/to/artifacts/logs
mkdir -p "$BUILD" "$LOG"

cd "$SRC"

echo "== defconfig =="
make O="$BUILD" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- defconfig >/dev/null

echo "== full build (Image dtbs) =="
start=$(date +%s)
make O="$BUILD" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
     -j"$(nproc)" Image dtbs >"$LOG/p0-build.log" 2>&1
rc=$?
end=$(date +%s)
echo "build rc=$rc elapsed=$((end-start))s jobs=$(nproc)"

if [ "$rc" -ne 0 ]; then
    echo "== tail of log =="
    tail -30 "$LOG/p0-build.log"
    exit "$rc"
fi

echo "== artifacts =="
ls -la "$BUILD/arch/arm64/boot/Image"
sha256sum "$BUILD/arch/arm64/boot/Image"
echo "dtb count: $(find "$BUILD/arch/arm64/boot/dts/mediatek" -name '*.dtb' 2>/dev/null | wc -l)"
du -sh "$BUILD"
