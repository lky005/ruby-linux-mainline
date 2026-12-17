#!/bin/bash
set -u
export SSHPASS="${RUBY_PASS:?set RUBY_PASS}"
SSH="sshpass -e ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=8 root@192.168.7.2"
# wait for plasma session
for i in $(seq 1 40); do
  if $SSH 'pgrep -f "/usr/bin/plasmashell" >/dev/null && pgrep -f "kwin_wayland" >/dev/null' 2>/dev/null; then
    break
  fi
  sleep 3
done
sleep 12
$SSH 'bash -s' <<'REMOTE'
R="sudo -u ruby env XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus WAYLAND_DISPLAY=wayland-0"
echo "===== PROCS ====="
ps -eo pid,stat,pcpu,args | grep -E 'kwin_wayland|plasmashell' | grep -v grep
echo
echo "===== UNITS ====="
$R systemctl --user is-active plasma-kwin_wayland.service plasma-plasmashell.service
echo
echo "===== KWIN RENDERER ====="
$R qdbus6 org.kde.KWin /KWin org.kde.KWin.supportInformation 2>&1 | grep -E 'Compositing Type|OpenGL renderer|OpenGL version|Direct rendering' | head -6
echo
echo "===== PLASMASHELL ENV ====="
P=$(pgrep -f '/usr/bin/plasmashell' | head -1)
tr '\0' '\n' </proc/$P/environ | grep -E 'LD_PRELOAD|EGL_VENDOR|LD_LIBRARY_PATH|QSG_INFO' | sort
echo
echo "===== JOURNAL THIS BOOT (EGL/QRhi) ====="
journalctl -b -o short 2>/dev/null | grep -iE 'plasmashell|kwin_wayland' | grep -iE 'EGL not|Cannot find EGLConfig|EGL surface|software backend|RENDERER|Created QRhi|Fallback' | tail -20
echo
echo "===== SCREENSHOT HOME ====="
rm -f /tmp/cold-home.png
$R timeout 30 spectacle -b -n -f -o /tmp/cold-home.png >/dev/null 2>&1
ls -la /tmp/cold-home.png
echo "===== OPEN DRAWER + SCREENSHOT ====="
$R qdbus6 org.kde.plasmashell /Mobile org.kde.plasmashell.openHomeScreen
sleep 3
rm -f /tmp/cold-drawer.png
$R timeout 30 spectacle -b -n -f -o /tmp/cold-drawer.png >/dev/null 2>&1
ls -la /tmp/cold-drawer.png
REMOTE
sshpass -e scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null root@192.168.7.2:/tmp/cold-home.png /path/to/ruby-linux/artifacts/cold-home.png 2>/dev/null || true
sshpass -e scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null root@192.168.7.2:/tmp/cold-drawer.png /path/to/ruby-linux/artifacts/cold-drawer.png 2>/dev/null || true
