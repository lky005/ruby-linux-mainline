#!/bin/bash
# S8 stage 4/4: assemble /opt/mesa263-wayland staging tree and package it as a
# deterministic tarball (sorted names, mtime 0, numeric root owner, gzip -n).
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/s8-mesa-lib.sh"
. "$S8_LOCK"

B=$S8_BUILD
ST=$S8_STAGE
TAR=$S8_STAGE_TAR
DEST=$ST/usr/lib/aarch64-linux-gnu

[ -s "$B/src/egl/libEGL_mesa.so.0.0.0" ] || s8_die "build artifacts missing (run s8-mesa-build.sh)"
s8_need_cmd aarch64-linux-gnu-strip

s8_log "assemble $ST"
rm -rf "$ST"
mkdir -p "$DEST/dri" "$DEST/gbm"

cp -a "$B/src/gallium/targets/dri/libgallium-$S8_MESA_VERSION.so" "$DEST/"
cp -a "$B/src/egl/libEGL_mesa.so.0.0.0" "$DEST/"
ln -sf libEGL_mesa.so.0.0.0 "$DEST/libEGL_mesa.so.0"
cp -a "$B/src/gbm/libgbm.so.1.0.0" "$DEST/"
ln -sf libgbm.so.1.0.0 "$DEST/libgbm.so.1"
cp -a "$B/src/gbm/backends/dri/dri_gbm.so" "$DEST/gbm/"
cp -a "$B/src/gallium/targets/dril/libdril_dri.so" "$DEST/dri/"
for n in panfrost mediatek kms_swrast swrast; do
	ln -sf libdril_dri.so "$DEST/dri/${n}_dri.so"
done

LG=$DEST/libgallium-$S8_MESA_VERSION.so
[ "$(grep -aoc G68 "$LG")" -ge 1 ] || s8_die "staged libgallium lacks G68"
strings "$DEST/libEGL_mesa.so.0.0.0" | grep -m1 -E "EGL_EXT_platform_wayland|wayland" >/dev/null || \
	s8_die "staged libEGL_mesa lacks wayland platform"

s8_log "BUILD-INFO"
{
	echo "mesa=$S8_MESA_VERSION"
	echo "source_tar_sha256=$S8_MESA_TARBALL_SHA256"
	echo "patch=0001-src-meson-build-dril-when-egl-only"
	echo "platforms=wayland,egl,gbm(glvnd)"
	echo "gallium=panfrost gles2"
	echo "libstdcxx_sha256=$S8_LIBSTDCXX_SHA256"
	echo "wayland_protocols_subproject=$S8_WAYLAND_PROTOCOLS_SUBPROJECT"
	[ -s "$S8_CACHE/env.txt" ] && grep -v '^#' "$S8_CACHE/env.txt"
} > "$S8_STAGE/BUILD-INFO"

s8_log "strip staged libs"
find "$ST" -name "*.so*" -type f -exec aarch64-linux-gnu-strip --strip-unneeded {} \; 2>/dev/null

s8_log "deterministic tar -> $TAR"
tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner \
	-cf - -C "$ST" . | gzip -n > "$TAR" || s8_die "tar failed"
ls -la "$TAR"
s8_sha "$TAR"

find "$ST" -type f | LC_ALL=C sort | while read -r f; do
	printf '%s  %s\n' "$(s8_sha "$f")" "${f#"$ST"}"
done | tee "$S8_CACHE/stage-manifest.txt"
echo STAGE_DONE