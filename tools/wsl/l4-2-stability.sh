#!/bin/bash
# L4.2: wait for 10-minute uptime on the running 120Hz image, then capture
# the stability evidence set (display, clocks, warn/error counters).
set -uo pipefail
SSH="ssh -i ~/.ssh/ruby_key -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"
ART=/path/to/artifacts/l4
LOG=$ART/l4-2-stability.log
mkdir -p "$ART"

for i in $(seq 1 20); do
	t=$($SSH root@192.168.7.2 "cut -d. -f1 /proc/uptime" 2>/dev/null)
	[ -n "${t:-}" ] || t=0
	if [ "$t" -ge 600 ]; then
		break
	fi
	sleep 30
done

{
	echo "== uptime =="
	$SSH root@192.168.7.2 "uptime"
	echo "== warn / errors =="
	$SSH root@192.168.7.2 "dmesg | grep -c WARNING; dmesg | grep -icE 'timeout|writing seq|critical target'"
	echo "== deferred / pstore =="
	$SSH root@192.168.7.2 "cat /sys/kernel/debug/devices_deferred; ls /sys/fs/pstore"
	echo "== display =="
	$SSH root@192.168.7.2 "cat /sys/class/drm/card0-DSI-1/status; dd if=/dev/fb0 bs=4M count=3 2>/dev/null | tr -d '\\000' | wc -c; cat /sys/kernel/debug/dri/0/state 2>/dev/null | grep -m1 'mode: '"
	echo "== clocks =="
	$SSH root@192.168.7.2 "grep -cE 'mm_disp|mm_dsi' /sys/kernel/debug/clk/clk_summary; grep -m1 'disp0_ck' /sys/kernel/debug/clk/clk_summary"
} 2>&1 | tee "$LOG"
echo "stability log: $LOG"