#!/bin/bash
# L7.5: DPMS via phosh idle-delay (real blanking path).
set -u
rubyssh -i "sh -s" <<'EOF'
mount -t proc proc /proc 2>/dev/null
R=/proc/1/root
E="XDG_RUNTIME_DIR=/run/user/0 WAYLAND_DISPLAY=wayland-0 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/0/bus"
echo MARK-GET
chroot $R env $E timeout 8 gsettings get org.gnome.desktop.session idle-delay 2>&1
echo MARK-SET
chroot $R env $E timeout 8 gsettings set org.gnome.desktop.session idle-delay 8 2>&1
echo set_rc=$?
echo MARK-DPMS-BEFORE
chroot $R cat /sys/class/drm/card1-DSI-1/dpms
echo MARK-WAIT-14S
sleep 14
echo MARK-DPMS-AFTER
chroot $R cat /sys/class/drm/card1-DSI-1/dpms /sys/class/drm/card1-DSI-1/enabled
echo MARK-JOURNAL
chroot $R journalctl -b --no-pager -t phoc --since "-40 s" 2>/dev/null | grep -av Flushing | tail -6
echo MARK-RESTORE
chroot $R env $E timeout 8 gsettings set org.gnome.desktop.session idle-delay 300 2>&1
chroot $R env $E timeout 8 gsettings get org.gnome.desktop.session idle-delay 2>&1
EOF
