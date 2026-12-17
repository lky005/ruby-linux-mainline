#!/bin/bash
# S4 trace 抓取：完整 dmesg + S4T 序列 + 当前显示状态。
set -u

KEY=~/.ssh/ruby_key
DEV=root@192.168.7.2
SSH="ssh -i $KEY -p 22 -o BatchMode=yes -o ConnectTimeout=5 \
	-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"

D=/path/to/artifacts/l8-s4trace-$(date +%Y%m%d-%H%M%S)
mkdir -p "$D"

timeout 20 $SSH "$DEV" 'dmesg' >"$D/dmesg-full.log" 2>&1
echo "out=$D"
echo "== S4T sequence =="
grep -a "S4T" "$D/dmesg-full.log"
echo
echo "== state =="
$SSH "$DEV" 'sh -s' <<'EOF'
echo "dpms=$(cat /sys/class/drm/card1-DSI-1/dpms) enabled=$(cat /sys/class/drm/card1-DSI-1/enabled)"
echo "brightness=$(cat /sys/class/backlight/panel/brightness) bl_power=$(cat /sys/class/backlight/panel/bl_power)"
echo "gpu=$(cat /sys/bus/platform/devices/13000000.gpu/power/runtime_status) tainted=$(cat /proc/sys/kernel/tainted)"
EOF