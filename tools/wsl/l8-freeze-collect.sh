#!/bin/bash
# L8 稳定性复现：冻结重启后采集上一 boot 的证据（WSL 运行）。
# 拉取：journal 上一 boot 全量/内核/采样/warning、停机间隔分析、当前状态快照。
# 用法：bash l8-freeze-collect.sh [--out DIR]
set -u

KEY=~/.ssh/ruby_key
DEV=root@192.168.7.2
SSH="ssh -i $KEY -p 22 -o BatchMode=yes -o ConnectTimeout=6 \
	-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"

OUT=
[ "${1:-}" = "--out" ] && OUT=${2:-}
OUT=${OUT:-/path/to/artifacts/l8-freeze-collect-$(date +%Y%m%d-%H%M%S)}
mkdir -p "$OUT"

echo "== wait for device ssh =="
ok=0
for i in $(seq 1 90); do
	if timeout 6 $SSH "$DEV" 'echo ready' >/dev/null 2>&1; then ok=1; break; fi
	sleep 2
done
[ "$ok" = 1 ] || { echo "DEVICE_TIMEOUT (180s)"; exit 1; }

echo "== pull previous boot journals =="
$SSH "$DEV" 'journalctl --list-boots --no-pager' >"$OUT/boots.txt" 2>&1
$SSH "$DEV" 'journalctl -b -1 -o short-precise --no-pager' >"$OUT/lastboot-full.log" 2>&1
$SSH "$DEV" 'journalctl -b -1 -k -o short-precise --no-pager' >"$OUT/lastboot-kernel.log" 2>&1
$SSH "$DEV" 'journalctl -b -1 -t ruby-sampler -o short-precise --no-pager' >"$OUT/lastboot-sampler.log" 2>&1
$SSH "$DEV" 'journalctl -b -1 -p warning -o short-precise --no-pager' >"$OUT/lastboot-warn.log" 2>&1
$SSH "$DEV" 'journalctl -b -1 -k -o short-unix --no-pager' >"$OUT/lastboot-kernel.unix.log" 2>&1

# 内核日志停机间隔（>20s 视为静默缺口，冻结时刻通常最后一个缺口）
awk 'NR>1 && $1+0 > prev+20 {printf "GAP %7.1fs before: %s\n", $1-prev, $0}
     {prev=$1+0}' "$OUT/lastboot-kernel.unix.log" >"$OUT/kernel-gaps.txt"

echo "== snapshot current state =="
snap() {
	local name=$1
	shift
	{
		echo "### $name @ $(date '+%F %T')"
		timeout 40 $SSH "$DEV" "$@"
		echo
	} >>"$OUT/snapshot.txt" 2>&1
}
snap uname 'uname -a'
snap boot 'cat /proc/uptime; date; cat /proc/sys/kernel/random/boot_id'
snap cmdline 'cat /proc/cmdline'
snap pstore 'ls -la /sys/fs/pstore 2>&1; for f in /sys/fs/pstore/*; do [ -f "$f" ] && { echo "--- $f"; cat "$f"; }; done'
snap failed 'systemctl --failed --no-pager'
snap tainted 'cat /proc/sys/kernel/tainted'
snap state 'for f in /sys/class/drm/card*-DSI-1/dpms; do echo "$f=$(cat "$f")"; done;
	for f in /sys/class/backlight/*/brightness; do echo "$f=$(cat "$f")"; done;
	for p in /sys/bus/platform/devices/*.gpu; do echo "$p runtime=$(cat "$p/power/runtime_status" 2>/dev/null)"; done;
	dmesg | tail -8'

{
	echo "== lastboot sizes =="
	ls -lh "$OUT"/lastboot-*.log
	echo
	echo "== boots =="
	cat "$OUT/boots.txt"
	echo
	echo "== kernel tail (last boot) =="
	tail -12 "$OUT/lastboot-kernel.log"
	echo
	echo "== sampler tail (last boot) =="
	tail -8 "$OUT/lastboot-sampler.log"
	echo
	echo "== gaps >20s (last boot) =="
	tail -15 "$OUT/kernel-gaps.txt"
} | tee "$OUT/summary.txt"

gzip -f "$OUT/lastboot-full.log" "$OUT/lastboot-kernel.log" \
	"$OUT/lastboot-kernel.unix.log" 2>/dev/null
echo
echo "out=$OUT"
echo "windows: $(wslpath -w "$OUT" 2>/dev/null || echo n/a)"