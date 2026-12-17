#!/bin/sh
# ruby-freeze-sampler: 每 30s 向 journal 写一行设备状态（tag ruby-sampler）。
# 由 l8-freeze-arm.sh 安装为 /usr/local/bin/ruby-freeze-sampler + systemd timer。
# 禁忌：不读 /sys/kernel/debug/clk/clk_summary（历史坑：会留 D 状态进程）。
TAG=ruby-sampler

up=$(cut -d' ' -f1 /proc/uptime)
load=$(cut -d' ' -f1-3 /proc/loadavg)
mem=$(awk '/^MemAvailable:/{print $2}' /proc/meminfo)

drm=
for f in /sys/class/drm/card*-DSI-1/dpms; do
	[ -r "$f" ] || continue
	drm="$drm $(basename "$(dirname "$f")")=$(cat "$f" 2>/dev/null)"
done

bl=
for f in /sys/class/backlight/*/brightness; do
	[ -r "$f" ] || continue
	bl="$bl $(basename "$(dirname "$f")")=$(cat "$f" 2>/dev/null)"
done

tmax=0
tzone=
for f in /sys/class/thermal/thermal_zone*/temp; do
	[ -r "$f" ] || continue
	v=$(cat "$f" 2>/dev/null) || continue
	[ -n "$v" ] || continue
	if [ "$v" -gt "$tmax" ]; then
		tmax=$v
		tzone=$(basename "$(dirname "$f")")
	fi
done

gpu=
for p in /sys/bus/platform/devices/*.gpu; do
	[ -e "$p/power/runtime_status" ] || continue
	gpu="$gpu $(basename "$p")=$(cat "$p/power/runtime_status" 2>/dev/null)"
done

df=
for f in /sys/class/devfreq/*/cur_freq; do
	[ -r "$f" ] || continue
	df="$df $(basename "$(dirname "$f")")=$(cat "$f" 2>/dev/null)"
done

# 用 pgrep+/proc 代替 ps：clk 锁死时 ps 会挂住，/proc 单文件读不受影响
procs=
for n in phoc phosh sshd gnome-session-c gnome-session-s gnome-session-i Xwayland; do
	p=$(pgrep -x "$n" 2>/dev/null | head -1)
	[ -n "${p:-}" ] || continue
	procs="$procs $n/$p/$(awk '{print $3}' "/proc/$p/stat" 2>/dev/null)"
done

psi=
for f in /proc/pressure/io /proc/pressure/cpu; do
	[ -r "$f" ] || continue
	psi="$psi $(basename "$f")=$(awk '{print $1" "$2}' "$f" 2>/dev/null)"
done

logger -t "$TAG" "up=$up load=$load memavail=$mem drm:[$drm] bl:[$bl] tmax=$tmax($tzone) gpu:[$gpu] devfreq:[$df] psi:[$psi] procs:[$procs]"