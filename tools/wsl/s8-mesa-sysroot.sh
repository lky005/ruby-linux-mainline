#!/bin/bash
# S8 stage 1/4: assemble the aarch64 sysroot + host helpers from pinned debs.
# Produces: mesa-sysroot, mesa-deps (pkg-config + aarch64-g++), gxx (cc1plus),
# native-deps, mesa-tools (wayland-scanner), canonical cross-aarch64.ini.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/s8-mesa-lib.sh"
. "$S8_LOCK"

s8_need_cmd dpkg-deb
s8_need_cmd python3
s8_seed_cache

s8_log "target sysroot debs -> $S8_SR"
for e in "${S8_ARM64_DEBS[@]}"; do
	s8_get_deb "$e" "$S8_SR"
done

s8_log "cross C++ frontend -> $S8_GXX"
for e in "${S8_GXX_DEBS[@]}"; do
	s8_get_deb "$e" "$S8_GXX"
done

s8_log "host pkgconf -> $S8_DEPS"
for e in "${S8_PKGCONF_DEBS[@]}"; do
	s8_get_deb "$e" "$S8_DEPS"
done

s8_log "host wayland-scanner -> $S8_TOOLS"
for e in "${S8_WAYLAND_BIN_DEBS[@]}"; do
	s8_get_deb "$e" "$S8_TOOLS"
done
ln -sf "$S8_TOOLS/usr/bin/wayland-scanner" "$S8_TOOLS/wayland-scanner"
"$S8_TOOLS/wayland-scanner" --version || s8_die "wayland-scanner not runnable"

s8_log "native x86 build deps -> $S8_ND"
for e in "${S8_NATIVE_DEBS[@]}"; do
	s8_get_deb "$e" "$S8_ND"
done

s8_log "device libstdc++ runtime (pin $S8_LIBSTDCXX_SHA256)"
RT=$S8_SR/usr/aarch64-linux-gnu/lib/libstdc++.so.6.0.35
if [ ! -s "$RT" ] || [ "$(s8_sha "$RT")" != "$S8_LIBSTDCXX_SHA256" ]; then
	CACHED=$S8_CACHE/libstdc++.so.6.0.35
	if [ ! -s "$CACHED" ] || [ "$(s8_sha "$CACHED")" != "$S8_LIBSTDCXX_SHA256" ]; then
		s8_log "fetch libstdc++ 6.0.35 from device via rubyssh"
		rubyssh -i "cat /usr/lib/aarch64-linux-gnu/libstdc++.so.6.0.35 2>/dev/null || cat /proc/1/root/usr/lib/aarch64-linux-gnu/libstdc++.so.6.0.35" > "$CACHED" || \
			s8_die "device fetch of libstdc++ failed"
		[ "$(s8_sha "$CACHED")" = "$S8_LIBSTDCXX_SHA256" ] || \
			s8_die "device libstdc++ sha mismatch (device image not 26.04?)"
	fi
	mkdir -p "$(dirname "$RT")"
	cp "$CACHED" "$RT"
fi
ln -sf libstdc++.so.6.0.35 "$S8_SR/usr/aarch64-linux-gnu/lib/libstdc++.so.6"
ln -sf libstdc++.so.6.0.35 "$S8_SR/usr/aarch64-linux-gnu/lib/libstdc++.so"

s8_log "host pkg-config wrapper"
mkdir -p "$S8_DEPS/bin"
cat > "$S8_DEPS/bin/pkg-config" <<'WRAP'
#!/bin/sh
LD_LIBRARY_PATH=/path/to/mesa-deps/usr/lib/x86_64-linux-gnu \
PKG_CONFIG_LIBDIR="${PKG_CONFIG_LIBDIR:-}" \
exec /path/to/mesa-deps/usr/bin/pkgconf "$@"
WRAP
chmod +x "$S8_DEPS/bin/pkg-config"
"$S8_DEPS/bin/pkg-config" --version || s8_die "pkg-config wrapper broken"

s8_log "aarch64-g++ wrapper (gcc driver + extracted cc1plus)"
cat > "$S8_DEPS/bin/aarch64-g++" <<'WRAP'
#!/bin/sh
CS=/path/to/gxx/usr/libexec/gcc-cross/aarch64-linux-gnu/15
case " $* " in
*" -c "*|*" -E "*|*" -S "*)
	exec /usr/bin/aarch64-linux-gnu-gcc -B "$CS" "$@"
	;;
esac
exec /usr/bin/aarch64-linux-gnu-gcc -B "$CS" "$@" -lstdc++
WRAP
chmod +x "$S8_DEPS/bin/aarch64-g++"

s8_log "canonical cross file -> $S8_CACHE/cross-aarch64.ini"
s8_write_cross_file "$S8_CACHE/cross-aarch64.ini"

s8_log "pkg-config sanity (target)"
PKG_CONFIG_LIBDIR="$S8_SR/usr/lib/aarch64-linux-gnu/pkgconfig:$S8_SR/usr/share/pkgconfig" \
	"$S8_DEPS/bin/pkg-config" --modversion wayland-client wayland-server wayland-egl \
	wayland-protocols libdrm libglvnd egl glesv2 || s8_die "target pkg-config deps incomplete"

s8_log "header sanity"
for h in "$S8_SR/usr/include/wayland-client.h" "$S8_SR/usr/include/wayland-egl-backend.h" \
	"$S8_SR/usr/include/libdrm/drm.h" "$S8_SR/usr/include/EGL/egl.h" \
	"$S8_SR/usr/share/wayland-protocols/stable/xdg-shell/xdg-shell.xml"; do
	[ -e "$h" ] || s8_die "missing header: $h"
done

s8_log "C / C++ cross sanity"
printf '#include <stdio.h>\nint main(void){puts("ok");return 0;}\n' > /tmp/s8-hw.c
aarch64-linux-gnu-gcc --sysroot="$S8_SR" -o /tmp/s8-hw-c /tmp/s8-hw.c || s8_die "cross C sanity failed"
printf '#include <string>\nint main(){std::string s="ok";return s.size()==2?0:1;}\n' > /tmp/s8-hw.cpp
CXXINC=$S8_SR/usr/aarch64-linux-gnu/include/c++/15
"$S8_DEPS/bin/aarch64-g++" --sysroot="$S8_SR" \
	-isystem "$CXXINC" -isystem "$CXXINC/aarch64-linux-gnu" \
	-o /tmp/s8-hw-cpp /tmp/s8-hw.cpp || s8_die "cross C++ sanity failed"
file /tmp/s8-hw-c /tmp/s8-hw-cpp | grep -q "ARM aarch64" || s8_die "sanity binaries not aarch64"

echo S8_SYSROOT_DONE