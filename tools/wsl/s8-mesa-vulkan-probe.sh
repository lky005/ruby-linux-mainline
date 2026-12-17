#!/bin/bash
# S8/VK probe: build panvk (Mali-G68, Valhall jm) in a SCRATCH build dir and
# pack an evaluation tar (/path/to/mesa263-vk-probe.tar.gz).
# NOT part of the canonical S8 staging; adopt only if device enumeration works.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/s8-mesa-lib.sh"
. "$S8_LOCK"

export PATH="$S8_TOOLS:$HOME/.local/bin:$PATH"
M=$S8_MESA_SRC
BV=$M/build-a64-vk
PROBE=/path/to/mesa263-vk-probe
TAR=/path/to/mesa263-vk-probe.tar.gz

s8_ensure_source
s8_need_cmd meson
s8_need_cmd ninja
for t in mesa_clc vtn_bindgen2 panfrost_compile; do
	command -v "$t" >/dev/null || s8_die "missing native tool $t"
done
[ -s "$S8_CACHE/cross-aarch64.ini" ] || s8_die "missing cross file"
cp -f "$S8_CACHE/cross-aarch64.ini" "$M/cross-aarch64.ini"

s8_log "clean configure build-a64-vk (vulkan=panfrost)"
rm -rf "$BV"
cd "$M" || s8_die "missing $M"
timeout 300 meson setup "$BV" --cross-file cross-aarch64.ini \
	--prefix=/usr --libdir=/usr/lib/aarch64-linux-gnu \
	-Dplatforms=wayland \
	-Dglx=disabled -Dopengl=false \
	-Dgles1=disabled -Dgles2=enabled \
	-Degl=enabled -Dgbm=enabled \
	-Dglvnd=enabled \
	-Dgallium-drivers=panfrost \
	-Dvulkan-drivers=panfrost \
	-Dllvm=disabled \
	-Dmesa-clc=system \
	-Dprecomp-compiler=system \
	-Dzstd=disabled \
	-Dgallium-va=disabled \
	-Dgallium-rusticl=false \
	-Dvideo-codecs= \
	-Dbuild-tests=false 2>&1 | tail -15
rc=${PIPESTATUS[0]}
[ "$rc" -eq 0 ] || s8_die "meson setup (vk) failed"

s8_log "build libvulkan_panfrost (-j8)"
timeout 1800 ninja -C "$BV" -j8 src/panfrost/vulkan/libvulkan_panfrost.so 2>&1 | tail -8
rc=${PIPESTATUS[0]}
[ "$rc" -eq 0 ] || s8_die "panvk build failed"

LIB=$BV/src/panfrost/vulkan/libvulkan_panfrost.so
[ -s "$LIB" ] || s8_die "missing $LIB"
file "$LIB" | head -1
strings "$LIB" | grep -m3 -E "panvk|Mali" || true

s8_log "pack probe tree -> $TAR"
rm -rf "$PROBE" && mkdir -p "$PROBE"
cp -a "$LIB" "$PROBE/libvulkan_panfrost.so"
aarch64-linux-gnu-strip --strip-unneeded "$PROBE/libvulkan_panfrost.so" 2>/dev/null || true
cat > "$PROBE/panfrost_icd.json" <<'JSON'
{
  "file_format_version": "1.0.0",
  "ICD": { "library_path": "/opt/mesa263-vk-probe/libvulkan_panfrost.so" }
}
JSON
tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner \
	-cf - -C "$PROBE" . | gzip -n > "$TAR"
ls -la "$TAR"
s8_sha "$TAR"
echo S8_VK_PROBE_DONE