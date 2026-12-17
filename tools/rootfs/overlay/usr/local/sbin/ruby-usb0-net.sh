#!/bin/bash
# ruby USB NCM debug link: static 192.168.7.2/24 for SSH from the PC.
set -u
for _ in 1 2 3 4 5 6 7 8 9 10; do
	[ -d /sys/class/net/usb0 ] && break
	sleep 1
done
[ -d /sys/class/net/usb0 ] || exit 0
ip addr add 192.168.7.2/24 dev usb0 2>/dev/null || true
ip link set usb0 up
