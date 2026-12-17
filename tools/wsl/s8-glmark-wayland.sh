#!/bin/bash
# S8 acceptance: run glmark2-es2-wayland against the staged Mesa (four-piece env)
# and print renderer/version/score. Usage: s8-glmark-wayland.sh [duration_s]
set -u
DUR=${1:-2}
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/s8-mesa-lib.sh"

s8_log "glmark2-es2-wayland -b :duration=$DUR"
rubyssh -i "sh -s" <<EOF
mount -t proc proc /proc 2>/dev/null
R=/proc/1/root
L=/opt/mesa263-wayland/usr/lib/aarch64-linux-gnu
timeout 900 chroot \$R env \
	XDG_RUNTIME_DIR=/run/user/0 WAYLAND_DISPLAY=wayland-0 \
	__EGL_VENDOR_LIBRARY_FILENAMES=/opt/mesa263-wayland/mesa.json \
	LD_LIBRARY_PATH=\$L LIBGL_DRIVERS_PATH=\$L/dri GBM_BACKENDS_PATH=\$L/gbm \
	glmark2-es2-wayland -b :duration=$DUR > \$R/root/glmark2-wayland-s8.log 2>&1
echo glmark_rc=\$?
grep -aE "GL_RENDERER|GL_VERSION|glmark2 Score" \$R/root/glmark2-wayland-s8.log | tail -4
tail -5 \$R/root/glmark2-wayland-s8.log
EOF
echo S8_GLMARK_DONE