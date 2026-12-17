#!/bin/bash
# L8 稳定性复现：主机侧实时记录 + 冻结判定（WSL 运行，测试期间保持）。
#   - 持续流: journal 内核日志、ruby-sampler 采样（断线自动重连，断点有主机时间戳）
#   - 每 15s 探活: ping + 轻量 ssh（不碰 ps/dmesg，二者冻结时会挂）
#   - ping 通但 ssh 超时 = FREEZE-SUSPECT；首次判定时尝试 sysrq w/l 抓栈
# 用法：
#   bash l8-freeze-watch.sh                          # 默认无限，输出到 artifacts
#   bash l8-freeze-watch.sh --interval 15 --duration 60   # 冒烟
#   bash l8-freeze-watch.sh --reboot-after 6         # 连续 6 次冻结后 sysrq b（默认关）
set -u

KEY=~/.ssh/ruby_key
DEV=root@192.168.7.2
SSH="ssh -i $KEY -p 22 -o BatchMode=yes -o ConnectTimeout=5 \
	-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"
FOLLOW="-o ServerAliveInterval=15 -o ServerAliveCountMax=4"

INTERVAL=15
DURATION=0
REBOOT_AFTER=0
OUT=
while [ $# -gt 0 ]; do
	case "$1" in
	--interval) INTERVAL=$2; shift 2 ;;
	--duration) DURATION=$2; shift 2 ;;
	--reboot-after) REBOOT_AFTER=$2; shift 2 ;;
	--out) OUT=$2; shift 2 ;;
	*) echo "unknown arg: $1"; exit 1 ;;
	esac
done
OUT=${OUT:-/path/to/artifacts/l8-freeze-watch-$(date +%Y%m%d-%H%M%S)}
mkdir -p "$OUT"
KLOG=$OUT/kernel-stream.log
SLOG=$OUT/sampler-stream.log
PLOG=$OUT/probe.log

note() { printf '[%s] %s\n' "$(date '+%F %T')" "$*" | tee -a "$PLOG"; }

PROBE_CMD='cut -d" " -f1 /proc/uptime; cat /proc/sys/kernel/random/boot_id; \
for f in /sys/class/drm/card*-DSI-1/dpms; do \
  printf "%s=%s " "$(basename "$(dirname "$f")")" "$(cat "$f" 2>/dev/null)"; done; \
cut -d" " -f1 /sys/class/thermal/thermal_zone0/temp 2>/dev/null'

stream_loop() {
	local file=$1
	shift
	while :; do
		note "stream $(basename "$file") connecting"
		$SSH $FOLLOW "$DEV" "$@" 2>&1 |
			while IFS= read -r line; do
				printf '[%s] %s\n' "$(date '+%H:%M:%S')" "$line"
			done >>"$file"
		note "stream $(basename "$file") disconnected (lines above are last words)"
		sleep 3
	done
}

cleanup() {
	trap - INT TERM
	note "watch stop; killing streams"
	kill $(jobs -p) 2>/dev/null
	wait 2>/dev/null
	note "out=$OUT"
	exit 0
}
trap cleanup INT TERM

note "watch start out=$OUT interval=${INTERVAL}s reboot_after=${REBOOT_AFTER}"
dev_epoch=$(timeout 8 $SSH "$DEV" 'date +%s' 2>/dev/null)
if [ -n "${dev_epoch:-}" ]; then
	note "device clock offset: $(( $(date +%s) - dev_epoch ))s (host - device)"
else
	note "WARN: device clock unavailable"
fi

# stdbuf -oL：远端 journalctl 管道下默认块缓冲，冻结时会丢最后数 KB
stream_loop "$KLOG" stdbuf -oL journalctl -f -o short-precise --no-pager -k &
stream_loop "$SLOG" stdbuf -oL journalctl -f -o short-precise --no-pager -t ruby-sampler &

prev_boot=
prev_up=
freeze=0
ping_down=0
start=$SECONDS
while :; do
	net=up
	ping -c1 -W1 192.168.7.2 >/dev/null 2>&1 || net=DOWN
	if [ "$net" = up ]; then ping_down=0; else ping_down=$((ping_down + 1)); fi

	probe=$(timeout 8 $SSH -o ConnectTimeout=4 "$DEV" "$PROBE_CMD" 2>/dev/null)

	if [ -n "$probe" ]; then
		freeze=0
		up=$(printf '%s\n' "$probe" | sed -n 1p)
		boot=$(printf '%s\n' "$probe" | sed -n 2p)
		state=$(printf '%s\n' "$probe" | sed -n 3p)
		if [ -n "$prev_boot" ] && [ "$boot" != "$prev_boot" ]; then
			note "REBOOT detected: boot ${prev_boot:0:8} -> ${boot:0:8} (prev_uptime=${prev_up:-?}s)"
		fi
		prev_boot=$boot
		prev_up=$up
		note "OK net=$net up=${up}s boot=${boot:0:8} dpms=[$state]"
	elif [ "$net" = up ]; then
		freeze=$((freeze + 1))
		note "FREEZE-SUSPECT #$freeze: ping=up but ssh probe failed/timeout"
		if [ "$freeze" -eq 1 ]; then
			note "attempt sysrq w (blocked-task dump)"
			timeout 10 $SSH -o ConnectTimeout=3 "$DEV" 'echo w > /proc/sysrq-trigger' 2>/dev/null &&
				note "sysrq w accepted" || note "sysrq w failed"
			note "attempt sysrq l (backtrace all CPUs)"
			timeout 10 $SSH -o ConnectTimeout=3 "$DEV" 'echo l > /proc/sysrq-trigger' 2>/dev/null &&
				note "sysrq l accepted" || note "sysrq l failed"
			timeout 10 $SSH -o ConnectTimeout=3 "$DEV" 'tail -n 40 /dev/kmsg' 2>/dev/null |
				while IFS= read -r line; do
					printf '[%s] (kmsg-tail) %s\n' "$(date '+%H:%M:%S')" "$line"
				done >>"$KLOG"
		fi
		if [ "$REBOOT_AFTER" -gt 0 ] && [ "$freeze" -ge "$REBOOT_AFTER" ]; then
			note "auto reboot: sysrq b"
			timeout 8 $SSH "$DEV" 'echo b > /proc/sysrq-trigger' 2>/dev/null &&
				note "sysrq b accepted" || note "sysrq b send failed"
			freeze=0
		fi
	else
		note "net=DOWN ping_down=$ping_down (reboot/poweroff/link-down?)"
	fi

	if [ "$DURATION" -gt 0 ] && [ $((SECONDS - start)) -ge "$DURATION" ]; then
		note "duration ${DURATION}s reached"
		break
	fi
	sleep "$INTERVAL"
done
cleanup