#!/bin/bash
# L8 稳定性监控：设备健康快照 + D 状态任务扫描（只读，全部走 /proc，不用 ps）。
set -u

KEY=~/.ssh/ruby_key
DEV=root@192.168.7.2
SSH="ssh -i $KEY -p 22 -o BatchMode=yes -o ConnectTimeout=5 \
	-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"

OUT=/path/to/artifacts/l8-status-$(date +%Y%m%d-%H%M%S)
mkdir -p "$OUT"

$SSH "$DEV" 'sh -s' <<'EOF' 2>&1 | tee "$OUT/status.txt"
echo "== basic =="
date '+%F %T %z'
echo "uptime=$(cut -d' ' -f1 /proc/uptime)"
echo "boot=$(cat /proc/sys/kernel/random/boot_id)"
echo "tainted=$(cat /proc/sys/kernel/tainted)"
echo "failed_units=$(systemctl --failed --no-legend 2>/dev/null | wc -l)"

echo "== drm/backlight =="
for f in /sys/class/drm/card1-DSI-1/dpms /sys/class/drm/card1-DSI-1/status /sys/class/drm/card1-DSI-1/enabled \
         /sys/class/backlight/panel/brightness /sys/class/backlight/panel/bl_power; do
	[ -r "$f" ] && echo "$f=$(cat "$f")"
done

echo "== phoc =="
p=$(pgrep -x phoc | head -1)
if [ -n "$p" ]; then
	echo "pid=$p comm=$(cat /proc/$p/comm) state=$(awk '{print $3}' /proc/$p/stat) wchan=$(cat /proc/$p/wchan)"
	cat /proc/$p/stack 2>/dev/null | head -8
else
	echo "phoc not running"
fi

echo "== D-state tasks =="
n=0
for d in /proc/[0-9]*; do
	s=$(awk '{print $3}' "$d/stat" 2>/dev/null) || continue
	if [ "$s" = D ]; then
		n=$((n + 1))
		echo "pid=$(basename "$d") comm=$(cat "$d/comm" 2>/dev/null) wchan=$(cat "$d/wchan" 2>/dev/null)"
	fi
done
echo "D_count=$n"

echo "== kernel warn tail =="
dmesg | grep -iE 'warn|error|abort|timeout|hung|blocked|lockup|oops' | tail -12

echo "== journal warnings (10 min) =="
journalctl -p warning --since '10 min ago' -o short-precise --no-pager 2>/dev/null | tail -12

echo "== sampler last =="
journalctl -t ruby-sampler -n 2 -o short-precise --no-pager 2>/dev/null
EOF

echo
echo "out=$OUT"