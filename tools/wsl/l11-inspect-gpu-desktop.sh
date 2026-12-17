#!/bin/bash
# L11 现场诊断：GPU 加速暴露 + Plasma 桌面应用显示
# 用法：MSYS_NO_PATHCONV=1 wsl -d Ubuntu-26.04 -- bash /path/to/ruby-linux/tools/wsl/l11-inspect-gpu-desktop.sh
set -u
export SSHPASS="${RUBY_PASS:?set RUBY_PASS}"
SSH="sshpass -e ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=8 root@192.168.7.2"

$SSH 'bash -s' <<'REMOTE'
echo "===== SYSTEM ====="
uname -a
uptime
echo
echo "===== DRM DEVICES ====="
ls -l /dev/dri/ 2>&1
for c in /sys/class/drm/card*/device/uevent; do echo "--- $c"; cat "$c" 2>/dev/null; done
echo
for st in /sys/class/drm/card*-*/status; do echo "$st: $(cat $st 2>/dev/null)"; done
echo
echo "===== PANFROST/MALI DMESG ====="
dmesg | grep -iE 'panfrost|mali|G68|mfg' | tail -30
echo
echo "===== DRM/DSI/GPU ERRORS ====="
dmesg | grep -iE 'drm|dsi|gpu|gce' | grep -iE 'error|fail|warn|timeout|reset' | tail -30
echo
echo "===== PLASMA SESSION ====="
loginctl list-sessions --no-legend 2>&1
echo
ps -eo pid,user,etimes,pcpu,pmem,args | grep -E 'kwin|plasmashell|plasma|startplasma|Xwayland|ksmserver' | grep -v grep
echo
echo "===== KWIN ENV (GPU RELATED) ====="
for p in $(pgrep -f kwin_wayland); do
  echo "--- pid $p: $(tr '\0' ' ' </proc/$p/cmdline)"
  tr '\0' '\n' </proc/$p/environ | grep -E '^(LD_LIBRARY_PATH|GBM_BACKENDS_PATH|EGL_PLATFORM|EGL_VENDOR|MESA_LOADER|LIBGL_DRIVERS_PATH|KWIN_COMPOSE|KWIN_DRM|XDG_SESSION_TYPE|WAYLAND_DISPLAY|QT_QPA_PLATFORM)=' | sort
done
echo
echo "===== KWIN JOURNAL (current boot) ====="
journalctl -b --no-pager -o cat 2>/dev/null | grep -iE 'kwin|kms|gpu|opengl|egl|gbm|drm' | grep -viE 'ahb_apb|CONN_BUS' | tail -80
echo
echo "===== PLASMASHELL JOURNAL ====="
journalctl -b --no-pager -o cat 2>/dev/null | grep -iE 'plasmashell|plasma-mobile|plasmoid|kbuildsycoca|kf\.|qml|application' | tail -100
echo
echo "===== FAILED UNITS ====="
systemctl --failed --no-legend --no-pager 2>&1
echo
echo "===== DESKTOP FILES ====="
echo "system .desktop count: $(ls /usr/share/applications/*.desktop 2>/dev/null | wc -l)"
echo "user .desktop count:   $(ls /home/ruby/.local/share/applications/*.desktop 2>/dev/null | wc -l)"
ls /usr/share/applications/ 2>/dev/null | head -40
echo
echo "===== PLASMA MOBILE LAUNCHER CONFIG ====="
ls -la /home/ruby/.config/ 2>/dev/null | head -40
echo
echo "===== MESA STAGING ====="
ls -la /opt/mesa263 2>/dev/null | head
ldconfig -p 2>/dev/null | grep -iE 'gallium|EGL|GLES|gbm' | head -20
echo
echo "===== GL RENDERER PROBE ====="
command -v eglinfo || true
command -v glmark2-es2-wayland || true
echo
echo "===== MEMORY / CMA ====="
grep -E 'MemTotal|MemAvailable|CmaTotal|CmaFree' /proc/meminfo
REMOTE
