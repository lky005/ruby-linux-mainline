#!/bin/bash
# Import the active WiFi calibration files from the MTK nvdata partition.
# nvdata is a separate ext4 partition (/dev/sdc6 on ruby) and is not touched
# when userdata is reflashed. Read-only mount; WIFI_M16U is the active file
# selected by the raw nvram table.
set -u

/usr/bin/udevadm settle --timeout=10 2>/dev/null || true
SRC=/dev/disk/by-partlabel/nvdata
[ -b "$SRC" ] || SRC=/dev/sdc6
for _ in 1 2 3 4 5 6 7 8 9 10; do
	[ -b "$SRC" ] && break
	sleep 1
done
if [ ! -b "$SRC" ]; then
	echo "ruby-nvram: nvdata block device not found" >&2
	exit 0
fi

MNT=/run/ruby-nvdata
mkdir -p "$MNT" /lib/firmware/mediatek/mt6895 /data/nvram/APCFG/APRDEB
if ! mount -t ext4 -o ro,noload "$SRC" "$MNT" 2>/dev/null; then
	if ! mount -t ext4 -o ro "$SRC" "$MNT" 2>/dev/null; then
		echo "ruby-nvram: cannot mount $SRC" >&2
		exit 0
	fi
fi

copied=0
for base in "$MNT/APCFG/APRDEB" "$MNT/nvdata/APCFG/APRDEB"; do
	[ -d "$base" ] || continue
	# WIFI_M16U is the active file per the nvram table; WIFI is the fallback.
	if [ -f "$base/WIFI_M16U" ]; then
		install -m 0644 "$base/WIFI_M16U" /lib/firmware/mediatek/mt6895/WIFI
		install -m 0644 "$base/WIFI_M16U" /data/nvram/APCFG/APRDEB/WIFI
		copied=1
	elif [ -f "$base/WIFI" ]; then
		install -m 0644 "$base/WIFI" /lib/firmware/mediatek/mt6895/WIFI
		install -m 0644 "$base/WIFI" /data/nvram/APCFG/APRDEB/WIFI
		copied=1
	fi
	if [ -f "$base/WIFI_CUSTOM" ]; then
		install -m 0644 "$base/WIFI_CUSTOM" /lib/firmware/mediatek/mt6895/WIFI_CUSTOM
		install -m 0644 "$base/WIFI_CUSTOM" /data/nvram/APCFG/APRDEB/WIFI_CUSTOM
		copied=1
	fi
	# Optional BT address for an out-of-tree Bluetooth driver; the public
	# kernel does not include the vendor wireless stack.
	if [ -f "$base/BT_Addr" ]; then
		install -m 0644 "$base/BT_Addr" /lib/firmware/mediatek/mt6895/BT_Addr
		install -m 0644 "$base/BT_Addr" /data/nvram/APCFG/APRDEB/BT_Addr
		copied=1
	fi
done

sync
umount "$MNT" 2>/dev/null || true
if [ "$copied" = 1 ]; then
	touch /var/lib/ruby-nvram-import.done
else
	echo "ruby-nvram: no WIFI/WIFI_M16U/WIFI_CUSTOM files found" >&2
fi
