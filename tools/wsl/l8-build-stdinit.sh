#!/bin/bash
# L8 std-init: build a boot image with a minimal standard initramfs.
# /init mounts the UFS rootfs and switch_root()s to systemd; no rescue
# shell, no dropbear/telnet, no custom framebuffer console.
set -euo pipefail
K=/path/to/ruby-linux-src
B=/path/to/ruby-linux-build
WIN_TOOLS=/path/to/ruby-linux/tools
ART=/path/to/artifacts/l8
OLD=/path/to/ruby-mainline/artifacts/m1
LOG=/path/to/artifacts/logs
CPIO_L7=/path/to/artifacts/l7/l7-initramfs.cpio
mkdir -p "$ART" "$LOG"
cd "$K"

echo "== Image/DTB current =="
sha256sum "$B/arch/arm64/boot/Image" \
	"$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb"

echo "== build minimal initramfs =="
ST=/tmp/l8-stdinit-root
rm -rf "$ST"
mkdir -p "$ST/bin" "$ST/dev" "$ST/proc" "$ST/sys" "$ST/newroot"

# Reuse the static busybox from the validated L7 initramfs.
rm -rf /tmp/l7-cpio-extract && mkdir -p /tmp/l7-cpio-extract
( cd /tmp/l7-cpio-extract && cpio -idm --quiet < "$CPIO_L7" )
cp /tmp/l7-cpio-extract/bin/busybox "$ST/bin/busybox"
chmod 755 "$ST/bin/busybox"
for a in sh mount mkdir sleep switch_root findfs ln; do
	ln -sf busybox "$ST/bin/$a"
done

cat > "$ST/init" <<'INIT'
#!/bin/sh
PATH=/bin:/sbin
export PATH

/bin/mount -t devtmpfs devtmpfs /dev 2>/dev/null
/bin/mount -t proc proc /proc 2>/dev/null
/bin/mount -t sysfs sysfs /sys 2>/dev/null
/bin/mkdir -p /newroot

i=0
ROOTDEV=
while [ -z "$ROOTDEV" ]; do
	ROOTDEV=$(/bin/findfs LABEL=ruby-rootfs 2>/dev/null)
	if [ -n "$ROOTDEV" ] && [ -b "$ROOTDEV" ]; then
		break
	fi
	ROOTDEV=
	if [ -b /dev/sdc78 ]; then
		ROOTDEV=/dev/sdc78
		break
	fi
	i=$((i + 1))
	if [ "$i" -gt 120 ]; then
		echo "std-init: root device (LABEL=ruby-rootfs) not found"
		exec /bin/sh
	fi
	/bin/sleep 1
done

echo "std-init: root device $ROOTDEV"
/bin/mount -t ext4 -o rw,relatime "$ROOTDEV" /newroot || {
	echo "std-init: cannot mount $ROOTDEV"
	exec /bin/sh
}

# fstab uses LABEL=ruby-rootfs by default; if a build writes a PARTUUID=
# root entry, create the matching /dev/disk/by-partuuid link here.

exec /bin/switch_root /newroot /sbin/init
INIT
chmod 755 "$ST/init"

( cd "$ST" && find . | cpio -o -H newc --quiet ) > "$ART/stdinit.cpio"
ls -la "$ART/stdinit.cpio"

echo "== pack boot-l8-stdinit.img =="
python3 "$WIN_TOOLS/wsl/pack-boot.py" \
	--base "$OLD/backup/boot_a-stock.img" \
	--image "$B/arch/arm64/boot/Image" \
	--cpio "$ART/stdinit.cpio" \
	--dtb "$B/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dtb" \
	--cmdline-append "panic=15 pstore clk_ignore_unused mtk_pmic_wrap.skip_init=1 fw_devlink=permissive" \
	--out "$ART/boot-l8-stdinit.img" 2>&1 | tail -4
cp "$ART/boot-l8-stdinit.img" /path/to/images/boot-l8-stdinit.img
sha256sum "$ART/boot-l8-stdinit.img" /path/to/images/boot-l8-stdinit.img
echo BUILD_DONE
