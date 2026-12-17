#!/bin/bash
# Verify patched plasma-settings no longer segfaults (L11-8). No reboot.
set -u
export SSHPASS="${RUBY_PASS:?set RUBY_PASS}"
SSH="sshpass -e ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=8 root@192.168.7.2"
$SSH 'bash -s' <<'REMOTE'
R="sudo -u ruby env XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus WAYLAND_DISPLAY=wayland-0 __EGL_VENDOR_LIBRARY_FILENAMES=/opt/mesa263/mesa.json LD_LIBRARY_PATH=/opt/mesa263/usr/lib/aarch64-linux-gnu GBM_BACKENDS_PATH=/opt/mesa263/usr/lib/aarch64-linux-gnu/gbm LIBGL_DRIVERS_PATH=/opt/mesa263/usr/lib/aarch64-linux-gnu/dri LD_PRELOAD=/usr/local/lib/ruby/libegl-gl-es-fallback.so QT_OPENGL=es2"
echo "installed: $(dpkg-query -W -f='${Version}' plasma-settings)"
crash=0; ok=0
for i in 1 2 3 4 5 6 7 8; do
  timeout 8 $R /usr/bin/plasma-settings -x all >/tmp/ps-v-$i.log 2>&1
  rc=$?
  [ $rc -eq 139 ] && crash=$((crash+1))
  [ $rc -eq 124 ] && ok=$((ok+1))
  echo "gpu run$i rc=$rc"
done
crash2=0; ok2=0
for i in 1 2 3 4; do
  timeout 8 $R env QT_QUICK_BACKEND=software /usr/bin/plasma-settings -x all >/tmp/ps-v-sw-$i.log 2>&1
  rc=$?
  [ $rc -eq 139 ] && crash2=$((crash2+1))
  [ $rc -eq 124 ] && ok2=$((ok2+1))
  echo "sw  run$i rc=$rc"
done
if [ $crash -eq 0 ] && [ $crash2 -eq 0 ]; then echo "RESULT PASS gpu_ok=$ok sw_ok=$ok2"; else echo "RESULT FAIL gpu_crash=$crash sw_crash=$crash2"; fi
for p in $(pgrep -f '^/usr/bin/plasma-settings'); do kill "$p" 2>/dev/null || true; done
REMOTE
