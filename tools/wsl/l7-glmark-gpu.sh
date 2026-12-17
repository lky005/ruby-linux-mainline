#!/bin/bash
# L7.5: glmark2 baseline with the 4-piece Mesa staging env.
set -u
rubyssh -i "sh -s" <<'EOF'
mount -t proc proc /proc 2>/dev/null
R=/proc/1/root
L=/opt/mesa263/usr/lib/aarch64-linux-gnu
timeout 600 chroot $R env \
	XDG_RUNTIME_DIR=/run/user/0 WAYLAND_DISPLAY=wayland-0 \
	__EGL_VENDOR_LIBRARY_FILENAMES=/opt/mesa263/mesa.json \
	LD_LIBRARY_PATH=$L LIBGL_DRIVERS_PATH=$L/dri GBM_BACKENDS_PATH=$L/gbm \
	glmark2-es2-wayland -b :duration=2 > $R/root/glmark2-gpu.log 2>&1
echo glmark_rc=$?
grep -aE "GL_RENDERER|GL_VERSION|glmark2 Score" $R/root/glmark2-gpu.log | tail -4
EOF
