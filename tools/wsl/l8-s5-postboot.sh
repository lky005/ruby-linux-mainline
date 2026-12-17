#!/bin/sh
export PATH=/usr/local/bin:$PATH
for i in $(seq 1 20); do
	if ping -c1 -W1 192.168.7.2 >/dev/null 2>&1; then
		echo "UP at try $i"
		break
	fi
	sleep 3
done
echo "== uname =="
timeout 20 rubyssh "uname -r; systemctl is-system-running" 2>&1 | tail -3
echo "== driver =="
timeout 20 rubyssh "ls /sys/bus/platform/drivers/mt6359-pwrc/; ls /sys/bus/platform/devices/ | grep -i pwrc" 2>&1 | tail -6
echo "== dmesg =="
timeout 20 rubyssh "dmesg | grep -iE 'mt6359|pwrc|power off' | tail -8" 2>&1 | tail -10