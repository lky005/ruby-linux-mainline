#!/bin/sh
# 45 s all-core soak with a temperature sample every 15 s (read-only).
echo "== baseline =="
for z in /sys/class/thermal/thermal_zone*; do
	echo "$(cat "$z/type"): $(cat "$z/temp")"
done

for c in 0 1 2 3 4 5 6 7; do
	taskset -c "$c" timeout 50 sha256sum /dev/zero >/dev/null 2>&1 &
done

for s in 0 15 30 45; do
	sleep 15
	echo "== sample +${s}s =="
	echo "p0=$(cat /sys/devices/system/cpu/cpufreq/policy0/scaling_cur_freq) p6=$(cat /sys/devices/system/cpu/cpufreq/policy6/scaling_cur_freq)"
	for z in /sys/class/thermal/thermal_zone*; do
		echo "$(cat "$z/type"): $(cat "$z/temp")"
	done
done
wait
sleep 3
echo "== recovered =="
echo "p0=$(cat /sys/devices/system/cpu/cpufreq/policy0/scaling_cur_freq) p6=$(cat /sys/devices/system/cpu/cpufreq/policy6/scaling_cur_freq)"
cat /proc/sys/kernel/tainted
