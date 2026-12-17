#!/bin/bash
# Set the WiFi regulatory domain to CN only after the MTK WLAN driver has
# finished power-on/pre-cal and NetworkManager is up.  Running
# `iw reg set CN` during early boot races with pre-cal/rtnl (L13-C1).
set -u

LOG=/run/ruby-regdom-cn.log
ready=0
for _ in $(seq 1 60); do
	if [ -e /sys/class/net/wlan0 ] &&
	   nmcli -t -f RUNNING general 2>/dev/null | grep -q '^running$'; then
		ready=1
		break
	fi
	sleep 1
done

if [ "$ready" != 1 ]; then
	echo "ruby-regdom: wlan0/NetworkManager not ready, skip" >"$LOG"
	exit 0
fi

# Let netdev registration/pre-cal settle before touching nl80211.
sleep 3
{
	echo "ruby-regdom: setting CN"
	/usr/sbin/iw reg set CN
	echo "iw reg set CN rc=$?"
	/usr/sbin/iw reg get
} >"$LOG" 2>&1
exit 0
