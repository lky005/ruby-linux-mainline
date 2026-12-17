#!/bin/bash
# Repack an already configured rootfs directory into a shrunk ext4 image + zst.
# Env: ROOT=... IMG=... IMG_SIZE=12G OUTDIR=/path/to/images BASE=...
set -euo pipefail

ROOT="${ROOT:-/path/to/ruby-rootfs-build/root}"
IMG="${IMG:-/path/to/ruby-rootfs-build/ruby-rootfs-26.04-plasma-mobile.img}"
IMG_SIZE="${IMG_SIZE:-12G}"
OUTDIR="${OUTDIR:-/path/to/images}"
BASE="${BASE:-ruby-rootfs-26.04-plasma-mobile-$(date +%Y%m%d)}"
MNT="${MNT:-/path/to/ruby-rootfs-build/mnt}"

[ "$(id -u)" = 0 ] || { echo "must run as root" >&2; exit 1; }
[ -d "$ROOT" ] || { echo "missing ROOT=$ROOT" >&2; exit 1; }

umount "$MNT" 2>/dev/null || true
rm -f "$IMG"
truncate -s "$IMG_SIZE" "$IMG"
mkfs.ext4 -F -L ruby-rootfs -E lazy_itable_init=0 "$IMG"
mkdir -p "$MNT"
mount -o loop "$IMG" "$MNT"
rsync -aHAX --numeric-ids \
  --exclude='/proc/*' --exclude='/sys/*' --exclude='/dev/*' \
  "$ROOT"/ "$MNT"/
sync
umount "$MNT"
e2fsck -f -y "$IMG"
resize2fs -M "$IMG"
tune2fs -c 0 -i 0 -L ruby-rootfs "$IMG"
mkdir -p "$OUTDIR"
zstd -T0 -12 -f "$IMG" -o "$OUTDIR/$BASE.img.zst"
sha256sum "$IMG" > "$OUTDIR/$BASE.img.sha256"
sha256sum "$OUTDIR/$BASE.img.zst" >> "$OUTDIR/$BASE.img.sha256"
ls -lh "$IMG" "$OUTDIR/$BASE.img.zst" "$OUTDIR/$BASE.img.sha256"
echo "IMAGE_DONE $OUTDIR/$BASE.img.zst"
