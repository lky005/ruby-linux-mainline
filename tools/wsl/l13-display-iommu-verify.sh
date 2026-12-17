#!/bin/sh
# Read-only display IOMMU/SMI verification for ruby (run over SSH as root).
echo "=== BASIC ==="
uname -a
echo "uptime=$(cut -d. -f1 /proc/uptime) tainted=$(cat /proc/sys/kernel/tainted)"
tr ' ' '\n' < /proc/cmdline | grep -E 'slot|clk_ignore_unused' || true

echo "=== IOMMU GROUPS ==="
ls /sys/kernel/iommu_groups/ 2>/dev/null | tr '\n' ' '; echo
for g in /sys/kernel/iommu_groups/*; do
	[ -d "$g" ] || continue
	echo "--- $g ---"
	for dev in "$g"/devices/*; do
		[ -e "$dev" ] || continue
		echo "$(basename "$dev") -> $(readlink -f "$dev/driver" 2>/dev/null | xargs -r basename)"
	done
done

echo "=== PLATFORM DEVICES / DRIVERS ==="
for d in 14002000.smi 14003000.larb 14004000.larb 14016000.m4u 14005000.ovl 14006000.ovl 14007000.rdma; do
	p=/sys/bus/platform/devices/$d
	if [ -e "$p" ]; then
		drv=$(readlink "$p/driver" 2>/dev/null | xargs -r basename)
		ps=$(cat "$p/power/runtime_status" 2>/dev/null)
		pc=$(cat "$p/power/control" 2>/dev/null)
		echo "$d driver=${drv:-NONE} runtime=${ps:-?} control=${pc:-?}"
	else
		echo "$d MISSING"
	fi
done

echo "=== IOMMU/SMI PROBE LINES (dmesg) ==="
dmesg | grep -iE 'mtk-iommu|mtk-smi|iommu group|bound 1400|smi_larb|m4u|iommu.*probe' | head -80
echo "=== IOMMU/SMI PROBE LINES (journal) ==="
journalctl -k -b --no-pager | grep -iE 'mtk-iommu|mtk-smi|iommu group|bound 1400|smi_larb|m4u|iommu.*probe' | head -80

echo "=== FAULT / ERROR COUNTS (current boot) ==="
J=$(journalctl -k -b --no-pager 2>/dev/null)
for pat in 'swiotlb buffer is full' 'translation fault' 'iommu.*fault' 'mtk-iommu' 'mtk-smi' 'Unable to link' 'Cannot.*iommu' 'gpu sched timeout' 'I/O error' 'ext4.*error'; do
	printf '%s=%s\n' "$pat" "$(printf '%s\n' "$J" | grep -icE "$pat")"
done
echo "--- fault lines ---"
printf '%s\n' "$J" | grep -iE 'translation fault|iommu.*fault|mtk-iommu.*(err|fail)|swiotlb buffer is full' | head -40

echo "=== DISPLAY / DESKTOP ==="
echo "kwin=$(pgrep -c kwin_wayland) plasmashell=$(pgrep -c plasmashell)"
for c in /sys/class/drm/card*-DSI-*; do
	[ -e "$c/status" ] || continue
	echo "$(basename "$c"): status=$(cat "$c/status") enabled=$(cat "$c/enabled") modes=$(head -1 "$c/modes" 2>/dev/null)"
done
ls /sys/kernel/debug/dri 2>/dev/null
for fb in /sys/kernel/debug/dri/*/framebuffer; do
	[ -f "$fb" ] && { echo "--- $fb ---"; head -20 "$fb"; }
done

echo "=== SMI REGISTERS (optional debugfs) ==="
ls /sys/kernel/debug/iommu 2>/dev/null
for f in /sys/kernel/debug/iommu/*; do [ -f "$f" ] && { echo "--- $f ---"; head -20 "$f"; }; done
echo "=== DONE ==="
