#!/bin/bash
# ruby first boot: grow rootfs to the 17G userdata partition, regenerate
# identity, and install the NVRAM fallback if present.
set -u

ROOTDEV=$(findmnt -n -o SOURCE / 2>/dev/null || true)
if [ -n "$ROOTDEV" ] && [ -b "$ROOTDEV" ]; then
	resize2fs "$ROOTDEV" >/var/log/ruby-firstboot-grow.log 2>&1 || true
fi

if [ ! -s /etc/machine-id ]; then
	systemd-machine-id-setup >/dev/null 2>&1 || true
fi

ssh-keygen -A >/dev/null 2>&1 || true

mkdir -p /lib/firmware/mediatek/mt6895 /data/nvram/APCFG/APRDEB
# BT_Addr is optional: the public kernel does not include the vendor wireless
# stack; this path only applies when using an out-of-tree Bluetooth driver.
for f in WIFI WIFI_CUSTOM BT_Addr; do
	if [ -f "/data/nvram/APCFG/APRDEB/$f" ]; then
		cp -f "/data/nvram/APCFG/APRDEB/$f" "/lib/firmware/mediatek/mt6895/$f" || true
	fi
done

touch /var/lib/ruby-firstboot.done
