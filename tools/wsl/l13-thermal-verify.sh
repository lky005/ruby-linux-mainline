#!/bin/sh
# Report the thermal zones/trips and cooling devices after the b5a boot.
for z in /sys/class/thermal/thermal_zone*; do
	t=$(cat "$z/type" 2>/dev/null)
	case "$t" in
	*vp0*|*vp1*)
		echo "== $z $t temp=$(cat "$z/temp" 2>/dev/null) =="
		for p in "$z"/trip_point_*_temp; do
			[ -f "$p" ] || continue
			n=${p##*trip_point_}
			n=${n%_temp}
			echo "  trip[$n] temp=$(cat "$p") type=$(cat "$z/trip_point_${n}_type" 2>/dev/null)"
		done
		;;
	esac
done
echo "== cooling devices =="
for c in /sys/class/thermal/cooling_device*; do
	echo "$(cat "$c/type" 2>/dev/null): cur=$(cat "$c/cur_state" 2>/dev/null) max=$(cat "$c/max_state" 2>/dev/null)"
done
echo "== cpufreq =="
cat /sys/devices/system/cpu/cpufreq/policy0/scaling_driver /sys/devices/system/cpu/cpufreq/policy0/scaling_cur_freq
cat /sys/devices/system/cpu/cpufreq/policy6/scaling_driver /sys/devices/system/cpu/cpufreq/policy6/scaling_cur_freq
cat /proc/sys/kernel/tainted
