#!/bin/sh
# Create the ruby USB NCM gadget from configfs.
set -u
CFG=/sys/kernel/config
mkdir -p "$CFG"
mount -t configfs configfs "$CFG" 2>/dev/null || true
G="$CFG/usb_gadget/g1"

mkdir -p "$G/strings/0x409" "$G/configs/c.1/strings/0x409" \
	"$G/functions/ncm.usb0"
echo 0x1d6b > "$G/idVendor"
echo 0x0104 > "$G/idProduct"
echo 0x0200 > "$G/bcdUSB"
echo 0x0100 > "$G/bcdDevice"
echo ruby0001 > "$G/strings/0x409/serialnumber"
echo ruby > "$G/strings/0x409/manufacturer"
echo ruby-m1 > "$G/strings/0x409/product"
echo NCM > "$G/configs/c.1/strings/0x409/configuration"
ln -sf "$G/functions/ncm.usb0" "$G/configs/c.1/ncm.usb0" 2>/dev/null || true

for u in /sys/class/udc/*; do
	[ -e "$u" ] || continue
	echo "$(basename "$u")" > "$G/UDC"
	break
done

if [ -e "$G/UDC" ] && [ -n "$(cat "$G/UDC")" ]; then
	echo disconnect > "$G/soft_connect" 2>/dev/null || true
	usleep 150000 2>/dev/null || sleep 1
	echo connect > "$G/soft_connect" 2>/dev/null || true
fi
