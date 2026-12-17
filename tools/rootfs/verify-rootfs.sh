#!/bin/bash
# Verify a mounted ruby rootfs against the L11/L13 userspace/rootfs checklist.
# Usage: bash verify-rootfs.sh <mounted-rootfs-path>
# Env: EXPECT_PARTUUID=<uuid> to require a PARTUUID= fstab root entry;
#      otherwise the default LABEL=ruby-rootfs entry is expected.
set -u
M=${1:-}
if [ -z "$M" ] || [ ! -d "$M/etc" ]; then
	echo "usage: $0 <mounted-rootfs>" >&2
	exit 2
fi
EXPECT_PARTUUID="${EXPECT_PARTUUID:-}"
fail=0
warn=0
pass() { printf 'PASS  %s\n' "$*"; }
bad() { printf 'FAIL  %s\n' "$*"; fail=$((fail + 1)); }
warnf() { printf 'WARN  %s\n' "$*"; warn=$((warn + 1)); }

check_file() {
	local rel=$1 desc=$2
	if [ -e "$M/$rel" ]; then pass "$desc ($rel)"; else bad "$desc ($rel missing)"; fi
}
check_grep() {
	local rel=$1 pat=$2 desc=$3
	if [ -f "$M/$rel" ] && grep -qE -- "$pat" "$M/$rel"; then
		pass "$desc ($rel)"
	else
		bad "$desc ($rel)"
	fi
}
meta() { stat -c '%u:%g %a' "$1" 2>/dev/null || echo "?"; }
resolve_in_root() {
	local p=$1 t i=0
	while [ -L "$p" ] && [ "$i" -lt 10 ]; do
		t=$(readlink "$p") || return 1
		case "$t" in
			/*) p="$M$t" ;;
			*) p="$(dirname "$p")/$t" ;;
		esac
		i=$((i + 1))
	done
	[ -e "$p" ] || return 1
	printf '%s\n' "$p"
}

# --- boot / root handoff ---
if [ -n "$EXPECT_PARTUUID" ]; then
	check_grep etc/fstab "^PARTUUID=${EXPECT_PARTUUID}[[:space:]]+/[[:space:]]+ext4[[:space:]]" 'fstab root PARTUUID entry'
else
	check_grep etc/fstab '^LABEL=ruby-rootfs[[:space:]]+/[[:space:]]+ext4[[:space:]]' 'fstab root LABEL entry'
fi
if [ -L "$M/sbin/init" ] && target=$(resolve_in_root "$M/sbin/init") && [ "$(basename "$target")" = systemd ] && [ -x "$target" ]; then
	pass "sbin/init -> systemd resolves ($(readlink "$M/sbin/init"))"
else
	bad "sbin/init -> systemd symlink/target"
fi

# --- permissions ---
[ "$(meta "$M")" = "0:0 755" ] && pass "root / is 0:0 755" || bad "root / is $(meta "$M") (want 0:0 755)"
for d in etc usr usr/local usr/local/sbin usr/local/bin opt/mesa263; do
	[ "$(meta "$M/$d")" = "0:0 755" ] && pass "/$d is 0:0 755" || bad "/$d is $(meta "$M/$d") (want 0:0 755)"
done
[ "$(meta "$M/etc/environment")" = "0:0 644" ] && pass "etc/environment is 0:0 644" || bad "etc/environment is $(meta "$M/etc/environment") (want 0:0 644)"

# --- first boot identity / nvram / ssh keys ---
check_grep usr/local/sbin/ruby-firstboot.sh 'ssh-keygen -A' 'firstboot regenerates ssh host keys'
if [ ! -e "$M/var/lib/ruby-firstboot.done" ]; then
	pass "firstboot marker absent (service will run)"
else
	bad "stale /var/lib/ruby-firstboot.done (firstboot would be skipped)"
fi
if [ ! -e "$M/var/lib/ruby-nvram-import.done" ]; then
	pass "nvram-import marker absent"
else
	bad "stale /var/lib/ruby-nvram-import.done"
fi
[ -L "$M/etc/systemd/system/multi-user.target.wants/ruby-firstboot.service" ] && pass "ruby-firstboot enabled" || bad "ruby-firstboot not enabled"
[ -L "$M/etc/systemd/system/sysinit.target.wants/ruby-nvram-import.service" ] && pass "ruby-nvram-import enabled" || bad "ruby-nvram-import not enabled"
if grep -qE '^Before=.*ssh\.service' "$M/etc/systemd/system/ruby-firstboot.service" 2>/dev/null; then
	pass "ruby-firstboot ordered before ssh.service"
else
	bad "ruby-firstboot missing Before=ssh.service"
fi
if ls "$M"/etc/ssh/ssh_host_*_key >/dev/null 2>&1; then
	warnf "ssh host keys present (will be reused, not per-device unique)"
else
	pass "ssh host keys absent (firstboot will generate)"
fi
if [ -e "$M/lib/firmware/mediatek/mt6895/WIFI" ] || [ -e "$M/lib/firmware/mediatek/mt6895/BT_Addr" ] || \
   [ -e "$M/data/nvram/APCFG/APRDEB/WIFI" ] || [ -e "$M/data/nvram/APCFG/APRDEB/BT_Addr" ]; then
	warnf "device-specific WIFI/BT nvram present in image"
else
	pass "no device-specific nvram in image"
fi
if sudo_t=$(resolve_in_root "$M/usr/bin/sudo"); then
	sm=$(meta "$sudo_t")
	[ "$sm" = "0:0 4755" ] && pass "sudo resolves to $(echo "$sudo_t" | sed "s|^$M||") 0:0 4755" || bad "sudo target mode $sm (want 0:0 4755)"
else
	bad "sudo symlink chain"
fi
bad_home=$(find "$M/home/ruby" \( ! -uid 1000 -o ! -gid 1000 \) -print 2>/dev/null | head -5)
if [ -z "$bad_home" ]; then pass "/home/ruby all owned 1000:1000"; else bad "/home/ruby non-1000 entries: $bad_home"; fi

# --- image-only hot fixes ---
check_file usr/local/lib/ruby/libegl-gl-es-fallback.so 'EGL GL->ES fallback shim'
mesa="$M/opt/mesa263/usr/lib/aarch64-linux-gnu/libEGL_mesa.so.0.0.0"
if [ -f "$mesa" ] && [ "$(stat -c %s "$mesa")" -ge 390000 ]; then
	pass "Mesa wayland staging ($(stat -c %s "$mesa") B)"
else
	bad "Mesa staging missing/old ($( [ -f "$mesa" ] && stat -c %s "$mesa" || echo missing ) B)"
fi
check_file usr/bin/plasma-keyboard.real 'plasma-keyboard.real'
check_file usr/bin/kcminit.real 'kcminit.real'
check_file usr/lib/aarch64-linux-gnu/libexec/kscreenlocker_greet.real 'kscreenlocker_greet.real'
check_grep usr/bin/plasma-keyboard 'LD_PRELOAD|libegl-gl-es-fallback' 'plasma-keyboard wrapper'
check_grep usr/bin/kcminit 'LD_PRELOAD|libegl-gl-es-fallback' 'kcminit wrapper'
check_grep usr/lib/aarch64-linux-gnu/libexec/kscreenlocker_greet 'QT_QUICK_BACKEND=software' 'kscreenlocker_greet software wrapper'
check_grep home/ruby/.config/environment.d/50-ruby-qt-egl.conf 'LD_PRELOAD=/usr/local/lib/ruby/libegl-gl-es-fallback.so' 'user environment.d LD_PRELOAD'
check_grep etc/tmpfiles.d/ruby-x11.conf '/tmp/\.X11-unix' 'tmpfiles X11 config'
check_file etc/systemd/system/ruby-regdom-cn.service 'ruby-regdom-cn.service'
[ -L "$M/etc/systemd/system/multi-user.target.wants/ruby-regdom-cn.service" ] && pass "ruby-regdom-cn enabled" || bad "ruby-regdom-cn enabled symlink"
[ "$(readlink "$M/etc/systemd/system/default.target" 2>/dev/null)" = "/usr/lib/systemd/system/multi-user.target" ] && pass "default.target=multi-user" || bad "default.target=$(readlink "$M/etc/systemd/system/default.target" 2>/dev/null)"
[ "$(readlink "$M/etc/systemd/system/sddm.service" 2>/dev/null)" = "/dev/null" ] && pass "sddm masked" || bad "sddm mask"
check_file etc/systemd/user/plasma-kwin_wayland.service.d/10-ruby-mesa.conf 'kwin Mesa drop-in'
check_grep etc/systemd/user/plasma-kwin_wayland.service.d/20-ruby-drm.conf 'KWIN_DRM_OVERRIDE_SAFETY_MARGIN=200' 'kwin margin=200 drop-in'
if grep -q 'KWIN_LOG_PERFORMANCE_DATA' "$M/etc/systemd/user/plasma-kwin_wayland.service.d/20-ruby-drm.conf" 2>/dev/null; then
	bad "kwin perf logging still enabled"
else
	pass "kwin perf logging off"
fi
if [ -f "$M/home/ruby/.config/kwinrc" ]; then
	if grep -q '^Duration=200$' "$M/home/ruby/.config/kwinrc"; then pass "kwinrc Effect-scale Duration=200"; else warnf "kwinrc Effect-scale not 200"; fi
else
	warnf "no ~/.config/kwinrc (fresh image default okay)"
fi

# --- packages / configs ---
for p in bluez bluedevil zram-tools fuse3 pipewire wireplumber; do
	if grep -qx "Package: $p" "$M/var/lib/dpkg/status" 2>/dev/null; then
		pass "package $p installed"
	else
		bad "package $p missing"
	fi
done
check_grep etc/bluetooth/main.conf '^AutoEnable=false' 'bluetooth AutoEnable=false'
check_grep usr/local/sbin/ruby-nvram-import.sh 'BT_Addr' 'nvram import BT_Addr'
check_grep usr/local/sbin/ruby-firstboot.sh 'BT_Addr' 'firstboot BT_Addr'
check_grep home/ruby/.config/plasma-org.kde.plasma.mobileshell-appletsrc 'org\.kde\.mobile\.plasmasettings\.desktop' 'homepage default app config'
check_grep etc/default/zramswap '^ALGO=zstd|^PERCENT=50|^PRIORITY=100' 'zramswap standard config'
[ -L "$M/etc/systemd/system/multi-user.target.wants/zramswap.service" ] && pass "zramswap enabled" || bad "zramswap enabled"
mod_builtin=$(find "$M/lib/modules" -name modules.builtin 2>/dev/null | head -1)
moddir=${mod_builtin%/modules.builtin}
if [ -n "$mod_builtin" ] && grep -q 'drivers/block/zram/zram.ko' "$mod_builtin" && \
   grep -q 'net/netfilter/nf_tables.ko' "$mod_builtin"; then
	pass "kernel builtin metadata ($(basename "$moddir"))"
else
	bad "kernel modules.builtin metadata missing zram/nf_tables"
fi
for m in fuse bridge; do
	if { [ -n "$moddir" ] && grep -qE "(^|/)${m}\.ko" "$moddir/modules.dep" 2>/dev/null; } || \
	   { [ -n "$mod_builtin" ] && grep -q "/${m}\.ko" "$mod_builtin"; }; then
		pass "$m available (module or builtin)"
	else
		bad "$m missing from modules.dep/modules.builtin"
	fi
done
check_grep etc/modules-load.d/fuse.conf '^fuse$' 'fuse autoload at boot'
if [ "$(readlink "$M/etc/systemd/system/systemd-networkd-wait-online.service" 2>/dev/null)" = "/dev/null" ] && \
   [ ! -L "$M/etc/systemd/system/network-online.target.wants/systemd-networkd-wait-online.service" ]; then
	pass "systemd-networkd-wait-online masked"
else
	bad "systemd-networkd-wait-online not masked/wants still present"
fi

echo "SUMMARY fail=$fail warn=$warn"
[ "$fail" -eq 0 ]
