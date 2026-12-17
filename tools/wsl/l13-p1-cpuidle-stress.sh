#!/bin/sh
# Short CPU idle-state stress: verify cpuidle usage counters and no lockups.
echo "=== BEFORE ==="
echo "tainted=$(cat /proc/sys/kernel/tainted)"
echo "driver=$(cat /sys/devices/system/cpu/cpuidle/current_driver 2>/dev/null)"
for c in 0 6; do
	for s in /sys/devices/system/cpu/cpu$c/cpuidle/state*; do
		[ -d "$s" ] || continue
		echo "cpu$c $(basename "$s") name=$(cat "$s/name") usage=$(cat "$s/usage") time=$(cat "$s/time")"
	done
done

echo "=== 6s ALL-CPU LOAD ==="
for i in 1 2 3 4 5 6 7 8; do
	timeout 6 sh -c 'while :; do :; done' &
done
wait
sleep 2
echo "=== AFTER ==="
echo "tainted=$(cat /proc/sys/kernel/tainted)"
for c in 0 6; do
	for s in /sys/devices/system/cpu/cpu$c/cpuidle/state*; do
		[ -d "$s" ] || continue
		echo "cpu$c $(basename "$s") name=$(cat "$s/name") usage=$(cat "$s/usage") time=$(cat "$s/time") disable=$(cat "$s/disable")"
	done
done
echo "--- warning counts ---"
for pat in "Oops" "watchdog" "soft lockup" "RCU stall" "hung_task" "failed to PSCI idle"; do
	echo "$pat=$(dmesg 2>/dev/null | grep -ciE "$pat")"
done
echo "--- cpufreq ---"
for p in policy0 policy6; do
	echo "$p cur=$(cat /sys/devices/system/cpu/cpufreq/$p/scaling_cur_freq 2>/dev/null) max=$(cat /sys/devices/system/cpu/cpufreq/$p/scaling_max_freq 2>/dev/null)"
done
echo "=== DONE ==="
