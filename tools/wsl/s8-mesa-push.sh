#!/bin/bash
# S8: push the pinned wayland staging tar to the device (/opt/mesa263-wayland).
# Backs up the previous tree once (…bak-s8), verifies sha on device, extracts,
# writes EGL vendor json. Uses the rescue-safe /proc/1/root path (works on both
# initramfs-rescue and standard systemd boots).
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/s8-mesa-lib.sh"

LOCAL=$S8_STAGE_TAR
[ -s "$LOCAL" ] || s8_die "missing $LOCAL (run s8-mesa-stage.sh)"
SHA=$(s8_sha "$LOCAL")
echo "local tar sha=$SHA size=$(stat -c%s "$LOCAL")"

s8_log "push tar"
rubyssh -i "mount -t proc proc /proc 2>/dev/null; rm -f /proc/1/root/tmp/mesa263-wayland-stage.tar.gz; cat > /proc/1/root/tmp/mesa263-wayland-stage.tar.gz" < "$LOCAL" || \
	s8_die "push failed"

s8_log "verify on device + extract"
rubyssh -i "sh -s" <<EOF || s8_die "remote extract failed"
mount -t proc proc /proc 2>/dev/null
R=/proc/1/root
T=/tmp/mesa263-wayland-stage.tar.gz
echo "device sha=\$(sha256sum \$T | cut -d' ' -f1) expected=$SHA"
[ "\$(sha256sum \$T | cut -d' ' -f1)" = "$SHA" ] || { echo SHA_MISMATCH; exit 1; }
mkdir -p "\$R/opt/mesa263-wayland"
if [ -d "\$R/opt/mesa263-wayland/usr" ] && [ ! -d "\$R/opt/mesa263-wayland.bak-s8" ]; then
	cp -a "\$R/opt/mesa263-wayland" "\$R/opt/mesa263-wayland.bak-s8"
	echo backup_done
fi
rm -rf "\$R/opt/mesa263-wayland/usr"
chroot "\$R" tar -C /opt/mesa263-wayland -xzf /tmp/mesa263-wayland-stage.tar.gz
rm -f "\$T"
chown -R 0:0 "\$R/opt/mesa263-wayland"
cat > "\$R/opt/mesa263-wayland/mesa.json" <<'JSON'
{
  "file_format_version": "1.0.0",
  "ICD": { "library_path": "/opt/mesa263-wayland/usr/lib/aarch64-linux-gnu/libEGL_mesa.so.0" }
}
JSON
sha256sum "\$R/opt/mesa263-wayland/usr/lib/aarch64-linux-gnu/libgallium-26.3.2.so"
head -5 "\$R/opt/mesa263-wayland/BUILD-INFO"
EOF
echo PUSH_DONE