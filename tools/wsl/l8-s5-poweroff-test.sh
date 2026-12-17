#!/bin/bash
# S5 poweroff test: host-side observation of ping / USB / fastboot.
echo "== t0 usb =="
pnputil /enum-devices /connected 2>/dev/null | grep -i "1D6B" || echo "no 1D6B"
echo "== t0 ping =="
ping -n 1 -w 1500 192.168.7.2 >/dev/null 2>&1 && echo UP || echo DOWN

MSYS_NO_PATHCONV=1 wsl -d Ubuntu-26.04 -- bash /path/to/ruby-linux/tools/wsl/l8-s5-trigger-poweroff.sh

for t in $(seq 1 30); do
	if ping -n 1 -w 1000 192.168.7.2 >/dev/null 2>&1; then st=UP; else st=DOWN; fi
	echo "t=$((t*3))s ping=$st"
	if [ $((t % 6)) -eq 0 ]; then
		echo "-- usb check:"
		pnputil /enum-devices /connected 2>/dev/null | grep -i "1D6B" || echo "   no 1D6B device"
		echo "-- fastboot check:"
		timeout 5 fastboot devices 2>/dev/null | grep YOUR_DEVICE_SERIAL || echo "   no fastboot device"
	fi
	sleep 3
done
echo TEST_WINDOW_DONE