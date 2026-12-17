#!/bin/bash
set -u
export SSHPASS="${RUBY_PASS:?set RUBY_PASS}"
SSH="sshpass -e ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=8 root@192.168.7.2"
$SSH 'bash -s' <<'REMOTE'
R="sudo -u ruby env XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus WAYLAND_DISPLAY=wayland-0"
echo "===== BRIGHTNESS SERVICE ====="
$R qdbus6 org.kde.ScreenBrightness 2>&1 | head -10
$R qdbus6 org.kde.ScreenBrightness /org/kde/ScreenBrightness 2>&1 | head -20
$R qdbus6 org.kde.ScreenBrightness /org/kde/ScreenBrightness org.kde.ScreenBrightness.brightness 2>&1 | head -5
echo
echo "===== PANEL STATE ====="
$R qdbus6 org.kde.plasmashell /Mobile org.kde.plasmashell.panelState 2>&1 | head -5
echo
echo "===== LAUNCH KCALC (GPU Qt app) ====="
KCALC_ENV="LD_LIBRARY_PATH=/opt/mesa263/usr/lib/aarch64-linux-gnu GBM_BACKENDS_PATH=/opt/mesa263/usr/lib/aarch64-linux-gnu/gbm __EGL_VENDOR_LIBRARY_FILENAMES=/opt/mesa263/mesa.json LIBGL_DRIVERS_PATH=/opt/mesa263/usr/lib/aarch64-linux-gnu/dri LD_PRELOAD=/usr/local/lib/ruby/libegl-gl-es-fallback.so QT_OPENGL=es2"
$R env $KCALC_ENV timeout 20 kcalc >/tmp/kcalc.log 2>&1 &
sleep 4
ps -eo pid,etimes,args | grep -E 'kcalc|plasmashell|kwin_wayland' | grep -v grep | head
rm -f /tmp/gpu-kcalc.png
$R timeout 30 spectacle -b -n -f -o /tmp/gpu-kcalc.png >/dev/null 2>&1
ls -la /tmp/gpu-kcalc.png
echo "--- kcalc log:"
cat /tmp/kcalc.log 2>/dev/null | head -20
REMOTE
sshpass -e scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null root@192.168.7.2:/tmp/gpu-kcalc.png /path/to/ruby-linux/artifacts/gpu-kcalc.png 2>/dev/null || true
