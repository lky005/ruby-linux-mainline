#!/bin/bash
# Wait for the ruby device initramfs dropbear :22. Quiet until ready.
set -u
for i in $(seq 1 180); do
	if ping -c 1 -W 1 192.168.7.2 >/dev/null 2>&1 &&
	   python3 -c "import socket; s=socket.socket(); s.settimeout(2); s.connect(('192.168.7.2',22))" 2>/dev/null; then
		echo "SSH_22_READY after ${i}s"
		exit 0
	fi
	sleep 1
done
echo "DEVICE_TIMEOUT"
exit 1
