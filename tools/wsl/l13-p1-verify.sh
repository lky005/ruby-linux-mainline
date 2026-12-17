#!/bin/sh
# L13 P1 verification (read-only + short idle sampling) over SSH.
echo "=== BASIC ==="
uname -a
echo "slot=$(cat /proc/cmdline | tr ' ' '\n' | grep -E '^androidboot.slot=')"
echo "uptime=$(cut -d. -f1 /proc/uptime) tainted=$(cat /proc/sys/kernel/tainted)"
echo "root=$(mount | grep ' on / ' | head -1)"

echo "=== UFS SUPPLIES ==="
for r in /sys/class/regulator/regulator.*; do
	n=$(cat "$r/name" 2>/dev/null)
	case "$n" in
	ldo_vemc_1|ldo_vufs)
		echo "$r name=$n state=$(cat "$r/state" 2>/dev/null) uV=$(cat "$r/microvolts" 2>/dev/null) users=$(cat "$r/num_users" 2>/dev/null)"
		;;
	esac
done
grep -E "ldo_vemc_1|ldo_vufs|11270000\.ufs" /sys/kernel/debug/regulator/regulator_summary 2>/dev/null | head -30

echo "=== UFS PM/QOS ==="
for d in 11270000.ufs 11fa0000.ufs-phy; do
	echo "$d status=$(cat /sys/bus/platform/devices/$d/power/runtime_status 2>/dev/null) control=$(cat /sys/bus/platform/devices/$d/power/control 2>/dev/null)"
done
echo "pm_qos_enable=$(cat /sys/bus/platform/devices/11270000.ufs/pm_qos_enable 2>/dev/null)"
echo "dme_qos_notification=$(cat /sys/bus/platform/devices/11270000.ufs/dme_qos_notification 2>/dev/null)"

echo "=== UFS HEALTH/GEAR ==="
for f in /sys/bus/platform/devices/11270000.ufs/health_descriptor/*; do
	[ -f "$f" ] && echo "$(basename "$f")=$(cat "$f" 2>/dev/null)"
done
for f in /sys/bus/platform/devices/11270000.ufs/power_info/*; do
	[ -f "$f" ] && echo "$(basename "$f")=$(cat "$f" 2>/dev/null)"
done
cat /sys/kernel/debug/ufshcd/11270000.ufs/stats 2>/dev/null | head -20

echo "=== UFS WARN COUNTS (journal current boot) ==="
for pat in "Unbalanced pm_runtime" "Failed to get reset control mphy_rst" "Unable to find vdd-hba" "Unable to find vccq" "unable to find vcc-max-microamp" "unable to find vccq2-max-microamp" "probe failed -517" "find ti,syscon-reset fail" "error" "UFS: "; do
	printf "%s=%s\n" "$pat" "$(journalctl -k -b --no-pager 2>/dev/null | grep -c "$pat")"
done
echo "--- ufs probe lines ---"
journalctl -k -b --no-pager 2>/dev/null | grep -iE "ufshcd-mtk|ufs_mtk|11270000\.ufs|11fa0000\.ufs" | tail -30

echo "=== CPU CAPACITY/FREQ ==="
for c in 0 5 6 7; do
	echo "cpu$c capacity=$(cat /sys/devices/system/cpu/cpu$c/cpu_capacity 2>/dev/null)"
done
for p in policy0 policy6; do
	echo "$p driver=$(cat /sys/devices/system/cpu/cpufreq/$p/scaling_driver 2>/dev/null) gov=$(cat /sys/devices/system/cpu/cpufreq/$p/scaling_governor 2>/dev/null) min=$(cat /sys/devices/system/cpu/cpufreq/$p/scaling_min_freq 2>/dev/null) max=$(cat /sys/devices/system/cpu/cpufreq/$p/scaling_max_freq 2>/dev/null) cur=$(cat /sys/devices/system/cpu/cpufreq/$p/scaling_cur_freq 2>/dev/null)"
done

echo "=== CPUIDLE ==="
echo "current_driver=$(cat /sys/devices/system/cpu/cpuidle/current_driver 2>/dev/null)"
for c in 0 6; do
	echo "--- cpu$c ---"
	for s in /sys/devices/system/cpu/cpu$c/cpuidle/state*; do
		[ -d "$s" ] || continue
		echo "$(basename "$s") name=$(cat "$s/name" 2>/dev/null) usage=$(cat "$s/usage" 2>/dev/null) time=$(cat "$s/time" 2>/dev/null) disable=$(cat "$s/disable" 2>/dev/null)"
	done
done
echo "--- 3s idle sample ---"
sleep 3
for c in 0 6; do
	for s in /sys/devices/system/cpu/cpu$c/cpuidle/state*; do
		[ -d "$s" ] || continue
		echo "cpu$c $(basename "$s") usage=$(cat "$s/usage" 2>/dev/null) time=$(cat "$s/time" 2>/dev/null)"
	done
done
journalctl -k -b --no-pager 2>/dev/null | grep -iE "cpuidle|psci" | tail -20

echo "=== CONN_BUS NOISE ==="
for pat in "CONN_BUS_C" "CONN_BUS_A" "CONN_BUS_B" "rc_trace" "rc_timer"; do
	printf "%s_journal=%s\n" "$pat" "$(journalctl -k -b --no-pager 2>/dev/null | grep -c "$pat")"
done
printf "CONN_BUS_C_dmesg=%s\n" "$(dmesg 2>/dev/null | grep -c CONN_BUS_C)"

echo "=== GPU/USERLAND ==="
echo "gpu_timeouts=$(dmesg 2>/dev/null | grep -c 'gpu sched timeout')"
pgrep -x kwin_wayland >/dev/null && echo kwin=RUNNING || echo kwin=DOWN
pgrep -x plasmashell >/dev/null && echo plasmashell=RUNNING || echo plasmashell=DOWN
echo "gpu_freq=$(cat /sys/class/devfreq/13000000.gpu/cur_freq 2>/dev/null)"
