#!/bin/bash
# S8 stage 3/4: clean cross build of Mesa 26.3.2 wayland variant (panfrost G68).
# Wipes build-a64-wayland, reconfigures with the canonical cross file, builds,
# prints artifact hashes + G68/wayland sanity markers.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/s8-mesa-lib.sh"
. "$S8_LOCK"

export PATH="$S8_TOOLS:$HOME/.local/bin:$PATH"
B=$S8_BUILD

s8_ensure_source
s8_need_cmd meson
s8_need_cmd ninja
for t in mesa_clc vtn_bindgen2 panfrost_compile; do
	command -v "$t" >/dev/null || s8_die "missing native tool $t (run s8-mesa-native-tools.sh)"
done
[ -s "$S8_CACHE/cross-aarch64.ini" ] || \
	s8_die "missing cross file (run s8-mesa-sysroot.sh)"
cp -f "$S8_CACHE/cross-aarch64.ini" "$S8_MESA_SRC/cross-aarch64.ini"

artifacts() {
	local B=$1
	sha256sum \
		"$B/src/gallium/targets/dri/libgallium-$S8_MESA_VERSION.so" \
		"$B/src/gallium/targets/dril/libdril_dri.so" \
		"$B/src/gbm/backends/dri/dri_gbm.so" \
		"$B/src/gbm/libgbm.so.1.0.0" \
		"$B/src/egl/libEGL_mesa.so.0.0.0" 2>/dev/null
}

s8_log "pre-existing artifacts (baseline for rebuild diff)"
[ -d "$B" ] && artifacts "$B" | tee "$S8_CACHE/artifacts-pre.txt"

s8_log "clean reconfigure build-a64-wayland"
rm -rf "$B"
cd "$S8_MESA_SRC" || s8_die "missing $S8_MESA_SRC"
timeout 300 meson setup "$B" --cross-file cross-aarch64.ini \
	--prefix=/usr --libdir=/usr/lib/aarch64-linux-gnu \
	-Dplatforms=wayland \
	-Dglx=disabled \
	-Dopengl=false \
	-Dgles1=disabled -Dgles2=enabled \
	-Degl=enabled -Dgbm=enabled \
	-Dglvnd=enabled \
	-Dgallium-drivers=panfrost \
	-Dvulkan-drivers= \
	-Dllvm=disabled \
	-Dmesa-clc=system \
	-Dprecomp-compiler=system \
	-Dzstd=disabled \
	-Dgallium-va=disabled \
	-Dgallium-rusticl=false \
	-Dvideo-codecs= \
	-Dbuild-tests=false 2>&1 | tail -25
rc=${PIPESTATUS[0]}
echo MESON_SETUP_RC=$rc
[ "$rc" -eq 0 ] || s8_die "meson setup failed"

s8_log "cross build (-j8)"
timeout 3600 ninja -C "$B" -j8 2>&1 | tail -10
rc=${PIPESTATUS[0]}
echo WAYLAND_BUILD_RC=$rc
[ "$rc" -eq 0 ] || s8_die "ninja build failed"

s8_log "artifact hashes"
artifacts "$B" | tee "$S8_CACHE/artifacts-post.txt"
LG=$B/src/gallium/targets/dri/libgallium-$S8_MESA_VERSION.so
G68=$(grep -aoc G68 "$LG" || true)
echo "G68_MARKERS=$G68"
[ "$G68" -ge 1 ] || s8_die "libgallium does not mention G68"
strings "$B/src/egl/libEGL_mesa.so.0.0.0" | grep -m1 -E "EGL_EXT_platform_wayland|wayland" >/dev/null || \
	s8_die "libEGL_mesa lacks wayland platform strings"
if [ -s "$S8_CACHE/artifacts-pre.txt" ]; then
	s8_log "rebuild diff vs baseline"
	diff <(cut -d' ' -f1,3 "$S8_CACHE/artifacts-pre.txt" | sort -k2) \
	     <(cut -d' ' -f1,3 "$S8_CACHE/artifacts-post.txt" | sort -k2) && \
		echo "REBUILD_BIT_IDENTICAL=1" || echo "REBUILD_BIT_IDENTICAL=0"
fi
echo S8_BUILD_DONE