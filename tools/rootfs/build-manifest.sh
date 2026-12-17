#!/bin/bash
# Verify a rootfs tree and emit a deterministic manifest for local/CI comparison.
# Usage: bash build-manifest.sh <rootfs-root> [output-file]
# The manifest contains only relative paths and hashes (no host paths or secrets).
set -euo pipefail
ROOT=${1:-}
OUT=${2:-}
if [ -z "$ROOT" ] || [ ! -d "$ROOT/etc" ]; then
	echo "usage: $0 <rootfs-root> [output-file]" >&2
	exit 2
fi
ROOT=$(cd "$ROOT" && pwd)
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
EXPECT_PARTUUID="${EXPECT_PARTUUID:-}"
VERIFY_LOG_OUT="${VERIFY_LOG_OUT:-}"
VERIFY_LOG=$(mktemp)
trap 'rm -f "$VERIFY_LOG"' EXIT
sanitize() {
	while IFS= read -r line; do
		printf '%s\n' "${line//$ROOT/<ROOT>}"
	done
}

verify_rc=0
EXPECT_PARTUUID="$EXPECT_PARTUUID" bash "$HERE/verify-rootfs.sh" "$ROOT" >"$VERIFY_LOG" 2>&1 || verify_rc=$?
if [ -n "$VERIFY_LOG_OUT" ]; then
	mkdir -p "$(dirname "$VERIFY_LOG_OUT")"
	sanitize <"$VERIFY_LOG" >"$VERIFY_LOG_OUT"
	chmod 644 "$VERIFY_LOG_OUT"
fi

sha_file() { sha256sum "$1" 2>/dev/null | awk '{print $1}'; }
tree_sha() {
	( cd "$1" && find . -type f -print0 | LC_ALL=C sort -z | \
		xargs -0 -r sha256sum | sha256sum | awk '{print $1}' )
}

emit() {
	echo "# ruby rootfs manifest v1"
	echo "source_commit=$(git -C "$REPO" rev-parse --short=12 HEAD 2>/dev/null || echo unknown)"
	echo "suite=${SUITE:-resolute}"
	echo "arch=${ARCH:-arm64}"
	echo "mirror=${MIRROR:-https://mirrors.ustc.edu.cn/ubuntu}"
	echo "packages_list_sha256=$(sha_file "$HERE/packages.list")"
	echo "overlay_tree_sha256=$(tree_sha "$HERE/overlay")"
	echo "overlay_files=$(cd "$HERE/overlay" && find . -type f | wc -l | tr -d ' ')"
	if [ -n "${MESA_TAR:-}" ] && [ -f "$MESA_TAR" ]; then
		echo "mesa_tar=present sha256=$(sha_file "$MESA_TAR")"
	else
		echo "mesa_tar=absent"
	fi
	if [ -n "${PS_FIX_DEB:-}" ] && [ -f "$PS_FIX_DEB" ]; then
		echo "ps_fix_deb=present sha256=$(sha_file "$PS_FIX_DEB")"
	else
		echo "ps_fix_deb=absent"
	fi
	if [ -n "${KMOD_STAGE:-}" ] && [ -d "$KMOD_STAGE" ]; then
		echo "kmod_stage=present sha256=$(tree_sha "$KMOD_STAGE")"
	else
		echo "kmod_stage=absent"
	fi

	echo "root_mode=$(stat -c '%u:%g %a' "$ROOT" 2>/dev/null || echo '?')"
	echo "hostname=$(cat "$ROOT/etc/hostname" 2>/dev/null || echo '?')"
	echo "fstab_root=$(grep -E '^(PARTUUID|LABEL)=.*[[:space:]]/[[:space:]]' "$ROOT/etc/fstab" 2>/dev/null | head -1 || true)"
	echo "key_files:"
	for rel in etc/environment etc/fstab etc/hostname etc/bluetooth/main.conf \
		etc/modules-load.d/fuse.conf etc/tmpfiles.d/ruby-x11.conf \
		etc/systemd/system/ruby-firstboot.service \
		etc/systemd/user/plasma-kwin_wayland.service.d/10-ruby-mesa.conf \
		etc/systemd/user/plasma-kwin_wayland.service.d/20-ruby-drm.conf \
		home/ruby/.config/plasma-org.kde.plasma.mobileshell-appletsrc \
		home/ruby/.config/environment.d/50-ruby-qt-egl.conf; do
		printf '  %s %s\n' "$rel" "$(stat -c '%u:%g %a' "$ROOT/$rel" 2>/dev/null || echo missing)"
	done
	echo "systemd_links:"
	if [ -d "$ROOT/etc/systemd/system" ]; then
		( cd "$ROOT/etc/systemd/system" && find . -type l -printf '  %P -> %l\n' | LC_ALL=C sort )
	fi
	echo "packages:"
	for p in bluez bluedevil zram-tools fuse3 pipewire wireplumber plasma-mobile \
		plasma-settings openssh-server kwin-wayland plasma-workspace; do
		awk -v pkg="$p" '
			/^Package: / { cur=$2; ver="" }
			/^Version: / { ver=$2 }
			/^$/ { if (cur==pkg) { print "  " pkg "=" ver; found=1 } cur="" }
			END { if (!found && cur==pkg) print "  " pkg "=" ver }
		' "$ROOT/var/lib/dpkg/status" 2>/dev/null || true
	done
	mod_builtin=$(find "$ROOT/lib/modules" -name modules.builtin 2>/dev/null | head -1 || true)
	if [ -n "$mod_builtin" ]; then
		echo "modules_builtin=${mod_builtin#"$ROOT"} sha256=$(sha_file "$mod_builtin")"
	else
		echo "modules_builtin=absent"
	fi
	echo "identity:"
	clean=yes
	for rel in etc/machine-id var/lib/dbus/machine-id var/lib/ruby-firstboot.done \
		var/lib/ruby-nvram-import.done lib/firmware/mediatek/mt6895/WIFI \
		lib/firmware/mediatek/mt6895/WIFI_CUSTOM lib/firmware/mediatek/mt6895/BT_Addr \
		data/nvram/APCFG/APRDEB/WIFI data/nvram/APCFG/APRDEB/WIFI_CUSTOM \
		data/nvram/APCFG/APRDEB/BT_Addr; do
		if [ -e "$ROOT/$rel" ]; then
			echo "  present:$rel"
			clean=no
		fi
	done
	if ls "$ROOT"/etc/ssh/ssh_host_*_key >/dev/null 2>&1; then
		echo "  present:ssh_host_keys"
		clean=no
	fi
	echo "identity_clean=$clean"
	echo "verify_rc=$verify_rc"
	echo "verify_output:"
	sanitize <"$VERIFY_LOG" | sed 's/^/  /'
}
if [ -n "$OUT" ]; then
	mkdir -p "$(dirname "$OUT")"
	emit | sanitize >"$OUT"
	echo "manifest_written=$(basename "$OUT")"
else
	emit | sanitize
fi

if [ "$verify_rc" -ne 0 ]; then
	echo "manifest: verify-rootfs failed (rc=$verify_rc)" >&2
	exit "$verify_rc"
fi
