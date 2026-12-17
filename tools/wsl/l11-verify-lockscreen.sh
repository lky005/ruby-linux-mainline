#!/bin/bash
# Verify the ruby lockscreen fix on the live device:
# - lock via org.freedesktop.ScreenSaver.Lock
# - confirm kscreenlocker_greet runs with QT_QUICK_BACKEND=software wrapper
# - screenshot lockscreen and desktop after unlock
# No reboot (B-slot tries must be preserved).
set -u
export SSHPASS="${RUBY_PASS:?set RUBY_PASS}"
SSH="sshpass -e ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=8 root@192.168.7.2"
$SSH 'bash -s' <<'REMOTE'
R="sudo -u ruby env XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus WAYLAND_DISPLAY=wayland-0"
snap(){ rm -f /tmp/$1.png; $R env LD_PRELOAD=/usr/local/lib/ruby/libegl-gl-es-fallback.so timeout 30 spectacle -b -n -f -o /tmp/$1.png >/dev/null 2>&1; ls -la /tmp/$1.png; }
$R qdbus6 org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver.Lock 2>&1 || true
sleep 6
loginctl show-session 1 -p LockedHint
pgrep -af '/libexec/kscreenlocker_greet' || true
snap lockscreen
loginctl unlock-session 1 2>&1 || true
sleep 3
for p in $(pgrep -f '/libexec/kscreenlocker_greet'); do kill "$p" 2>/dev/null || true; done
$R systemctl --user restart plasma-plasmashell.service
sleep 8
snap desktop
REMOTE
for x in lockscreen desktop; do sshpass -e scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null root@192.168.7.2:/tmp/$x.png /path/to/ruby-linux/artifacts/verify-$x.png 2>/dev/null || true; done
