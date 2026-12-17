#!/bin/bash
# L7.7/P0: glmark2-es2-wayland baseline with the wayland-platform Mesa staging.
set -u
rubyssh -i "sh -s" <<'EOF'
mount -t proc proc /proc 2>/dev/null
R=/proc/1/root
L=/opt/mesa263-wayland/usr/lib/aarch64-linux-gnu
timeout 600 chroot $R env \
	XDG_RUNTIME_DIR=/run/user/0 WAYLAND_DISPLAY=wayland-0 \
	__EGL_VENDOR_LIBRARY_FILENAMES=/opt/mesa263-wayland/mesa.json \
	LD_LIBRARY_PATH=$L LIBGL_DRIVERS_PATH=$L/dri GBM_BACKENDS_PATH=$L/gbm \
	glmark2-es2-wayland -b :duration=2 > $R/root/glmark2-wayland-new.log 2>&1
echo glmark_rc=$?
grep -aE "GL_RENDERER|GL_VERSION|glmark2 Score" $R/root/glmark2-wayland-new.log | tail -4
tail -20 $R/root/glmark2-wayland-new.log
EOF
