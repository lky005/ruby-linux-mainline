#!/bin/sh
# Single-connection memory bandwidth/latency test on the ruby device.
echo "=== env ==="
uname -r
nproc
echo "policy0:"; cat /sys/devices/system/cpu/cpufreq/policy0/scaling_cur_freq 2>/dev/null
cat /sys/devices/system/cpu/cpufreq/policy0/scaling_driver 2>/dev/null
echo "policy6:"; cat /sys/devices/system/cpu/cpufreq/policy6/scaling_cur_freq 2>/dev/null
echo "mem:"; grep -E "MemTotal|MemAvailable|CmaTotal" /proc/meminfo
echo
echo "=== mbw pinned cpu0 (A55), 128MB, 3 runs ==="
taskset -c 0 mbw -n 3 -t0 -q 128 2>&1
echo
echo "=== mbw pinned cpu6 (A78), 128MB, 3 runs ==="
taskset -c 6 mbw -n 3 -t0 -q 128 2>&1
echo
echo "=== mbw 2x parallel cpu6+cpu7, 128MB ==="
taskset -c 6 mbw -n 3 -t0 -q 128 2>&1 | sed 's/^/cpu6 /' &
taskset -c 7 mbw -n 3 -t0 -q 128 2>&1 | sed 's/^/cpu7 /' &
wait
echo
echo "=== mbw 4x parallel cpu6+cpu7+cpu4+cpu5, 64MB ==="
for c in 6 7 4 5; do taskset -c $c mbw -n 2 -t0 -q 64 2>&1 | sed "s/^/cpu$c /" & done
wait
echo
echo "=== lmbench lat_mem_rd 128MB stride 128 ==="
lat_mem_rd 128 128 2>&1 | head -30
echo
echo "=== freqs after ==="
cat /sys/devices/system/cpu/cpufreq/policy0/scaling_cur_freq 2>/dev/null
cat /sys/devices/system/cpu/cpufreq/policy6/scaling_cur_freq 2>/dev/null
