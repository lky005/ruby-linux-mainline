#!/bin/bash
# S8 preflight: assert host toolchain and record versions into the cache.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/s8-mesa-lib.sh"
. "$S8_LOCK"

export PATH="$HOME/.local/bin:$PATH"

for t in curl dpkg-deb sha256sum python3 patch tar gzip meson ninja \
	 aarch64-linux-gnu-gcc aarch64-linux-gnu-strip; do
	s8_need_cmd "$t"
done

meson_ver=$(meson --version)
ninja_ver=$(ninja --version)
gcc_ver=$(aarch64-linux-gnu-gcc -dumpfullversion)
gcc_pkgver=$(aarch64-linux-gnu-gcc --version | head -1 | sed 's/.*(Ubuntu //; s/).*//')

awk -v a="$meson_ver" -v b="$S8_HOST_MESON_MIN" 'BEGIN{exit !(a<b)}' && \
	s8_die "meson $meson_ver < required $S8_HOST_MESON_MIN"
case "$ninja_ver" in
$S8_HOST_NINJA_MIN*) ;;
*) awk -v a="${ninja_ver%%[!0-9.]*}" -v b="$S8_HOST_NINJA_MIN" 'BEGIN{exit !(a+0<b+0)}' && \
	s8_die "ninja $ninja_ver < required $S8_HOST_NINJA_MIN" ;;
esac
[ "$gcc_pkgver" = "$S8_HOST_GCC_VER" ] || \
	echo "S8_WARN: cross gcc package version '$gcc_pkgver' != lock '$S8_HOST_GCC_VER'"

# Native tools link against the host libclang-cpp 21.1 runtime.
[ -e /usr/lib/x86_64-linux-gnu/libclang-cpp.so.21.1 ] || \
	s8_die "missing host /usr/lib/x86_64-linux-gnu/libclang-cpp.so.21.1 (llvm-21 runtime)"

mkdir -p "$S8_CACHE"
{
	echo "# S8 build host record (asserted inputs live in s8-mesa-lock.env)"
	echo "meson=$meson_ver"
	echo "ninja=$ninja_ver"
	echo "python3=$(python3 --version | cut -d' ' -f2)"
	echo "gcc=$gcc_ver ($gcc_pkgver)"
	echo "libclang_cpp_sha256=$(sha256sum /usr/lib/x86_64-linux-gnu/libclang-cpp.so.21.1 | cut -d' ' -f1)"
	echo "os=$(. /etc/os-release; echo "$PRETTY_NAME")"
} > "$S8_CACHE/env.txt"

cat "$S8_CACHE/env.txt"
echo S8_ENV_CHECK_DONE