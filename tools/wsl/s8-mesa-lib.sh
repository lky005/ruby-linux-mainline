#!/bin/bash
# S8 Mesa staging chain: shared helpers, sourced by s8-mesa-*.sh / s8-glmark-*.sh.
# No sudo. Layout (fixed, same as L7 bring-up):
#   /path/to/mesa-26.3.2            Mesa source tree (+ local dril patch)
#   /path/to/mesa-sysroot           aarch64 sysroot (glibc, libdrm, glvnd, wayland)
#   /path/to/mesa-deps              host pkg-config + aarch64-g++ wrapper
#   /path/to/gxx                    cross cc1plus (g++-15-aarch64 package)
#   /path/to/native-deps            clang/spirv deps for native x86 tools
#   /path/to/mesa-tools             native mesa_clc / panfrost_compile / wayland-scanner
#   /path/to/mesa-s8-cache          pinned debs, indexes, extracted-markers
set -u

S8_CACHE=${S8_CACHE:-/path/to/mesa-s8-cache}
S8_USTC=${S8_USTC:-https://mirrors.ustc.edu.cn}
S8_HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
S8_LOCK=$S8_HERE/s8-mesa-lock.env
S8_PATCH_DIR=$(cd "$S8_HERE/../../patches/s8-mesa" 2>/dev/null && pwd) || S8_PATCH_DIR=
S8_MESA_SRC=${S8_MESA_SRC:-/path/to/mesa-26.3.2}
S8_TARBALL=${S8_TARBALL:-/path/to/mesa-26.3.2.tar.gz}
S8_SR=/path/to/mesa-sysroot
S8_DEPS=/path/to/mesa-deps
S8_GXX=/path/to/gxx
S8_ND=/path/to/native-deps
S8_TOOLS=/path/to/mesa-tools
S8_BUILD=$S8_MESA_SRC/build-a64-wayland
S8_STAGE=/path/to/mesa263-wayland-stage
S8_STAGE_TAR=/path/to/mesa263-wayland-stage.tar.gz

s8_die() { echo "S8_ERROR: $*" >&2; exit 1; }
s8_log() { echo "== $* =="; }
s8_sha() { sha256sum "$1" | cut -d' ' -f1; }

s8_need_cmd() {
	command -v "$1" >/dev/null 2>&1 || s8_die "missing host command: $1"
}

# Seed the pin cache from the L7 bring-up leftovers if still present.
s8_seed_cache() {
	mkdir -p "$S8_CACHE/debs" "$S8_CACHE/index" "$S8_CACHE/ok"
	local d f
	for d in /tmp/mesa-debs /tmp/mesa-wayland-debs /tmp/native-debs; do
		[ -d "$d" ] || continue
		for f in "$d"/*.deb; do
			[ -s "$f" ] || continue
			[ -e "$S8_CACHE/debs/$(basename "$f")" ] || cp "$f" "$S8_CACHE/debs/"
		done
	done
	[ -s "$S8_CACHE/index/resolute-main-arm64.gz" ] || \
		cp -f /tmp/ports-main-arm64.gz "$S8_CACHE/index/resolute-main-arm64.gz" 2>/dev/null
	[ -s "$S8_CACHE/index/resolute-universe-arm64.gz" ] || \
		cp -f /tmp/ports-universe-arm64.gz "$S8_CACHE/index/resolute-universe-arm64.gz" 2>/dev/null
	[ -s "$S8_CACHE/index/resolute-main-amd64.gz" ] || \
		cp -f /tmp/ports-main-amd64.gz "$S8_CACHE/index/resolute-main-amd64.gz" 2>/dev/null
	return 0
}

# s8_index <comp:main|universe> <arch:amd64|arm64> -> cached Packages.gz path
s8_index() {
	local comp=$1 arch=$2 dst url
	dst=$S8_CACHE/index/resolute-$comp-$arch.gz
	if [ ! -s "$dst" ] || [ "${S8_REFRESH_INDEX:-0}" = 1 ]; then
		mkdir -p "$S8_CACHE/index"
		if [ "$arch" = arm64 ]; then
			url=$S8_USTC/ubuntu-ports/dists/resolute/$comp/binary-arm64/Packages.gz
		else
			url=$S8_USTC/ubuntu/dists/resolute/$comp/binary-amd64/Packages.gz
		fi
		rm -f "$dst"
		timeout 180 curl -sf "$url" -o "$dst" || s8_die "index download failed: $url"
		gzip -t "$dst" 2>/dev/null || s8_die "index corrupt: $dst"
	fi
	printf '%s\n' "$dst"
}

# s8_index_lookup <idx> <pkg> <ver> -> Filename (empty if absent)
s8_index_lookup() {
	python3 - "$1" "$2" "$3" <<'PY'
import gzip, sys
idx, pkg, ver = sys.argv[1:4]
stanza = {}
def check(d):
    if d.get('Package') == pkg and d.get('Version') == ver:
        print(d.get('Filename', ''))
        raise SystemExit(0)
with gzip.open(idx, 'rt', errors='replace') as f:
    for line in f:
        line = line.rstrip('\n')
        if line:
            k, _, v = line.partition(':')
            stanza[k.strip()] = v.strip()
        else:
            if stanza:
                check(stanza)
            stanza = {}
if stanza:
    check(stanza)
PY
}

# s8_resolve <kind> <comp> <pkg> <ver> <file> -> "<kind>|<Filename>" or fail
s8_resolve() {
	local kind=$1 comp=$2 pkg=$3 ver=$4 file=$5
	local k c arch idx fn
	for k in "$kind" other; do
		[ "$k" = other ] && { [ "$kind" = ports ] && k=host || k=ports; }
		[ "$k" = ports ] && arch=arm64 || arch=amd64
		for c in "$comp" main universe; do
			idx=$(s8_index "$c" "$arch")
			fn=$(s8_index_lookup "$idx" "$pkg" "$ver")
			if [ -n "$fn" ]; then
				[ "$(basename "$fn")" = "$file" ] || \
					s8_die "filename mismatch for $pkg=$ver: index says $(basename "$fn"), lock says $file"
				printf '%s|%s\n' "$k" "$fn"
				return 0
			fi
		done
	done
	return 1
}

# s8_get_deb <kind|comp|pkg|ver|file|sha> <extract-dir>
s8_get_deb() {
	local entry=$1 dest=$2
	local kind comp pkg ver file sha deb info srcbase fn k
	IFS='|' read -r kind comp pkg ver file sha <<<"$entry"
	[ -n "$sha" ] || s8_die "malformed lock entry: $entry"
	mkdir -p "$S8_CACHE/debs" "$S8_CACHE/ok" "$dest"
	deb=$S8_CACHE/debs/$file
	if [ -s "$deb" ] && [ "$(s8_sha "$deb")" != "$sha" ]; then
		rm -f "$deb"
	fi
	if [ ! -s "$deb" ]; then
		info=$(s8_resolve "$kind" "$comp" "$pkg" "$ver" "$file") || \
			s8_die "cannot resolve $pkg=$ver ($file) in resolute indexes"
		k=${info%%|*}
		fn=${info#*|}
		if [ "$k" = ports ]; then
			srcbase=$S8_USTC/ubuntu-ports/$fn
		else
			srcbase=$S8_USTC/ubuntu/$fn
		fi
		s8_log "fetch $file"
		timeout 300 curl -sf "$srcbase" -o "$deb" || s8_die "download failed: $srcbase"
		[ "$(s8_sha "$deb")" = "$sha" ] || { rm -f "$deb"; s8_die "sha256 mismatch: $file"; }
	fi
	dpkg-deb -x "$deb" "$dest" || s8_die "dpkg-deb -x failed: $file"
	printf '%s %s\n' "$file" "$sha" > "$S8_CACHE/ok/$file"
	echo "ok $file"
}

# Ensure the Mesa source tree is present, verified, and locally patched.
s8_ensure_source() {
	[ -n "$S8_PATCH_DIR" ] || s8_die "missing patches/s8-mesa directory"
	local patchf=$S8_PATCH_DIR/0001-src-meson-build-dril-when-egl-only.patch
	[ -s "$patchf" ] || s8_die "missing patch: $patchf"
	if [ ! -f "$S8_MESA_SRC/meson.build" ]; then
		if [ ! -s "$S8_TARBALL" ]; then
			s8_log "download Mesa $S8_MESA_VERSION tarball"
			timeout 900 curl -sL --retry 2 -o "$S8_TARBALL" "$S8_MESA_TARBALL_URL" || \
				s8_die "Mesa tarball download failed"
		fi
		[ "$(s8_sha "$S8_TARBALL")" = "$S8_MESA_TARBALL_SHA256" ] || \
			s8_die "Mesa tarball sha256 mismatch: $S8_TARBALL"
		tar -xf "$S8_TARBALL" -C "$(dirname "$S8_MESA_SRC")" || s8_die "Mesa extract failed"
		[ -d "$(dirname "$S8_MESA_SRC")/mesa-mesa-$S8_MESA_VERSION" ] || \
			s8_die "unexpected Mesa tarball layout"
		mv "$(dirname "$S8_MESA_SRC")/mesa-mesa-$S8_MESA_VERSION" "$S8_MESA_SRC"
	else
		if [ -s "$S8_TARBALL" ] && [ "$(s8_sha "$S8_TARBALL")" != "$S8_MESA_TARBALL_SHA256" ]; then
			echo "S8_WARN: tarball sha differs from lock (source tree kept, not re-extracted)"
		fi
	fi
	if ! grep -q "with_platform_x11 or with_egl" "$S8_MESA_SRC/src/meson.build"; then
		s8_log "apply local dril-when-egl-only patch"
		patch -d "$S8_MESA_SRC" -p1 --forward < "$patchf" || s8_die "patch apply failed"
	fi
	grep -q "with_platform_x11 or with_egl" "$S8_MESA_SRC/src/meson.build" || \
		s8_die "patch not effective in src/meson.build"
}

# Canonical cross file (same content as L7.7 cross-aarch64.ini).
s8_write_cross_file() {
	local out=$1
	cat > "$out" <<'EOF'
[binaries]
c = 'aarch64-linux-gnu-gcc'
cpp = '/path/to/mesa-deps/bin/aarch64-g++'
ar = 'aarch64-linux-gnu-ar'
strip = 'aarch64-linux-gnu-strip'
pkg-config = '/path/to/mesa-deps/bin/pkg-config'

[host_machine]
system = 'linux'
cpu_family = 'aarch64'
cpu = 'aarch64'
endian = 'little'

[properties]
sys_root = '/path/to/mesa-sysroot'
pkg_config_libdir = ['/path/to/mesa-sysroot/usr/lib/aarch64-linux-gnu/pkgconfig', '/path/to/mesa-sysroot/usr/share/pkgconfig']
needs_exe_wrapper = true

[built-in options]
cpp_args = ['-isystem', '/path/to/mesa-sysroot/usr/aarch64-linux-gnu/include/c++/15', '-isystem', '/path/to/mesa-sysroot/usr/aarch64-linux-gnu/include/c++/15/aarch64-linux-gnu']
cpp_link_args = ['-L/path/to/mesa-sysroot/usr/aarch64-linux-gnu/lib']
EOF
}