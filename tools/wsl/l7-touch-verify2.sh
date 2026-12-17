#!/bin/bash
# L7.5: verify touch ABS range after DTS fix + session state.
set -u
echo "== wait for device =="
for i in $(seq 1 30); do
	timeout 6 rubyssh -i "mount -t proc proc /proc 2>/dev/null; echo up" >/dev/null 2>&1 && break
	sleep 5
done
for i in $(seq 1 24); do
	comm=$(timeout 6 rubyssh -i "cat /proc/1/comm" 2>/dev/null | tr -d '\r')
	[ "$comm" = "systemd" ] && { echo "systemd up"; break; }
	sleep 5
done
rubyssh -i "sh -s" <<'EOF'
mount -t proc proc /proc 2>/dev/null
R=/proc/1/root
echo MARK-ABS
chroot $R python3 /root/absinfo.py 2>/dev/null | grep -E "ABS_MT_POSITION|ABS_X"
echo MARK-TAGS
chroot $R udevadm info -q all /dev/input/event0 2>&1 | grep -E "TAGS|WL_OUTPUT"
echo MARK-PHOC
PID=$(chroot $R pidof phoc 2>/dev/null | awk '{print $1}')
echo "phoc=$PID"
chroot $R journalctl -b --no-pager -t phoc 2>/dev/null | grep -aE "Adding Goodix|Mapping touch" | tail -3
EOF
