#!/bin/bash
set -u
export SSHPASS="${RUBY_PASS:?set RUBY_PASS}"
SSH="sshpass -e ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=8 root@192.168.7.2"
$SSH 'bash -s' <<'REMOTE'
R="sudo -u ruby env XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus WAYLAND_DISPLAY=wayland-0"
snap() {
  rm -f /tmp/gpu-$1.png
  $R timeout 30 spectacle -b -n -f -o /tmp/gpu-$1.png >/dev/null 2>&1
  ls -la /tmp/gpu-$1.png
}
echo "===== HOME ====="
snap home
echo "===== OPEN DRAWER ====="
$R qdbus6 org.kde.plasmashell /Mobile org.kde.plasmashell.openHomeScreen
sleep 3
snap drawer
echo "===== CLOSE DRAWER ====="
$R qdbus6 org.kde.plasmashell /Mobile org.kde.plasmashell.openHomeScreen
sleep 2
snap closed
echo
journalctl -b -o short --since '2 minutes ago' 2>/dev/null | grep -iE 'plasmashell|EGLConfig|EGL not|software backend|RENDERER' | tail -10
REMOTE
for x in home drawer closed; do sshpass -e scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null root@192.168.7.2:/tmp/gpu-$x.png /path/to/ruby-linux/artifacts/gpu-$x.png 2>/dev/null || true; done
