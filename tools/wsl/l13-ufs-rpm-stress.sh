#!/bin/sh
# P0 UFS runtime PM stress: switch UFS HBA/host/LUNs to auto, do rootfs
# write+fsync+read cycles with idle gaps, verify runtime suspend/resume and
# restore control=on on exit. Intended for: rubyssh "CYCLES=10 sh -s" < this
set -u

CYCLES="${CYCLES:-10}"
UFS=/sys/devices/platform/soc/11270000.ufs
HOST=$UFS/host0
TESTFILE=/var/tmp/ufs_rpm_test.bin
ORIGCTL=/tmp/ufs_rpm_ctl.orig

all_devs() {
	echo "$UFS"
	[ -d "$HOST" ] && echo "$HOST"
	for d in /sys/class/scsi_device/0:0:0:*/device; do
		[ -d "$d" ] && echo "$d"
	done
}

save_ctl() {
	: > "$ORIGCTL"
	for d in $(all_devs); do
		printf '%s %s\n' "$d" "$(cat "$d/power/control" 2>/dev/null)" >> "$ORIGCTL"
	done
}

show_state() {
	for d in $(all_devs); do
		printf '%s control=%s status=%s susp_ms=%s active_ms=%s\n' \
			"$d" \
			"$(cat "$d/power/control" 2>/dev/null)" \
			"$(cat "$d/power/runtime_status" 2>/dev/null)" \
			"$(cat "$d/power/runtime_suspended_time" 2>/dev/null)" \
			"$(cat "$d/power/runtime_active_time" 2>/dev/null)"
	done
}

restore_ctl() {
	if [ -f "$ORIGCTL" ]; then
		while read -r d c; do
			[ -n "$d" ] && echo "$c" > "$d/power/control" 2>/dev/null || true
		done < "$ORIGCTL"
		rm -f "$ORIGCTL"
	fi
	rm -f "$TESTFILE"
}
trap restore_ctl EXIT INT TERM

echo "=== baseline ==="
date
uname -a
cat /proc/sys/kernel/tainted
systemctl is-enabled ruby-ufs-no-runtime-pm.service 2>&1 || true
systemctl is-active ruby-ufs-no-runtime-pm.service 2>&1 || true
show_state
echo "dmesg_lines_before=$(dmesg | wc -l)"

save_ctl
echo "=== enable auto ==="
for d in $(all_devs); do
	echo auto > "$d/power/control" 2>/dev/null || echo "auto write failed: $d"
done
sleep 2
echo "=== after 2s idle ==="
show_state

echo "=== cycles=$CYCLES ==="
i=1
while [ "$i" -le "$CYCLES" ]; do
	dd if=/dev/zero of="$TESTFILE" bs=1M count=8 conv=fsync 2>/dev/null || {
		echo "cycle $i write failed"; exit 1; }
	dd if="$TESTFILE" of=/dev/null bs=1M 2>/dev/null || {
		echo "cycle $i read failed"; exit 1; }
	sync
	sleep 1
	printf 'cycle=%s ufs_status=%s active_ms=%s susp_ms=%s taint=%s\n' \
		"$i" \
		"$(cat "$UFS/power/runtime_status" 2>/dev/null)" \
		"$(cat "$UFS/power/runtime_active_time" 2>/dev/null)" \
		"$(cat "$UFS/power/runtime_suspended_time" 2>/dev/null)" \
		"$(cat /proc/sys/kernel/tainted)"
	i=$((i + 1))
done

echo "=== post-check ==="
rm -f "$TESTFILE"
sync
dmesg | grep -i -E 'ufshcd|ufs_mtk|NOP OUT|Host init failed|link recovery|Unbalanced' | tail -20 || true
echo "taint=$(cat /proc/sys/kernel/tainted)"
echo "=== done ==="
