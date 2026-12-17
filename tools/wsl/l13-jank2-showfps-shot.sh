#!/bin/sh
export XDG_RUNTIME_DIR=/run/user/1000
export DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus
export WAYLAND_DISPLAY=wayland-0
export QT_QPA_PLATFORM=wayland
echo "== enable showfps =="
runuser -u ruby --preserve-environment -- gdbus call --session --dest org.kde.KWin \
  --object-path /Effects --method org.kde.kwin.Effects.loadEffect showfps 2>&1
sleep 3
echo "== screenshot =="
runuser -u ruby --preserve-environment -- spectacle -b -n -o /tmp/fps.png 2>&1 | head -5
sleep 2
ls -l /tmp/fps.png 2>/dev/null
echo "== disable showfps =="
runuser -u ruby --preserve-environment -- gdbus call --session --dest org.kde.KWin \
  --object-path /Effects --method org.kde.kwin.Effects.unloadEffect showfps 2>&1
