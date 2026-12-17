#!/bin/bash
# L8 稳定性复现：设备侧取证布防。
#   持久 journald（SyncIntervalSec=10s、不限速）+ 30s 状态采样器（ruby-sampler）。
# 用法（WSL）：
#   bash l8-freeze-arm.sh --check     # 只读检查当前状态，不改动
#   bash l8-freeze-arm.sh             # 布防（可重复执行）
#   bash l8-freeze-arm.sh --disarm    # 撤防（保留已产生的 journal）
set -u

SSH="ssh -i ~/.ssh/ruby_key -p 22 -o BatchMode=yes \
	-o ConnectTimeout=6 -o StrictHostKeyChecking=no \
	-o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"
DEV=root@192.168.7.2
SAMP=/path/to/ruby-linux/tools/wsl/l8-freeze-sampler.sh
MODE=${1:-arm}

remote() { $SSH "$DEV" "$@"; }

check() {
	remote 'sh -s' <<'EOF'
echo "== date/sync =="; date '+%F %T %z'; timedatectl show -p NTPSynchronized --value 2>/dev/null
echo "== uname =="; uname -a
echo "== uptime/boot =="; cut -d' ' -f1 /proc/uptime; cat /proc/sys/kernel/random/boot_id
echo "== cmdline =="; cat /proc/cmdline
echo "== pstore =="; ls -la /sys/fs/pstore 2>&1
echo "== journald =="; systemctl is-active systemd-journald
	journalctl --disk-usage 2>/dev/null
	grep -hE '^(Storage|SyncIntervalSec|RateLimit)' /etc/systemd/journald.conf /etc/systemd/journald.conf.d/*.conf 2>/dev/null
	ls -d /var/log/journal 2>&1
	journalctl --list-boots --no-pager 2>/dev/null | tail -4
echo "== drm dpms =="
	for f in /sys/class/drm/card*-DSI-1/dpms; do
		[ -r "$f" ] && echo "$f=$(cat "$f")"
	done
	for f in /sys/class/drm/card*/status; do
		[ -r "$f" ] && echo "$f=$(cat "$f")"
	done
echo "== backlight =="
	for f in /sys/class/backlight/*/brightness; do [ -r "$f" ] && echo "$f=$(cat "$f")"; done
echo "== thermal =="; ls /sys/class/thermal/ | grep -c thermal_zone; cat /sys/class/thermal/thermal_zone*/type 2>/dev/null | sort -u | head
echo "== gpu =="
	ls -l /sys/bus/platform/devices/*.gpu 2>&1
	for p in /sys/bus/platform/devices/*.gpu; do
		[ -e "$p" ] && echo "$p runtime=$(cat "$p/power/runtime_status" 2>/dev/null) control=$(cat "$p/power/control" 2>/dev/null)"
	done
	ls /sys/class/devfreq/ 2>&1
echo "== procs =="; ps -eo pid,stat,etimes,comm | grep -E 'phoc|phosh|gnome-session|Xwayland|sshd' | grep -v grep
echo "== sampler =="; systemctl list-timers 'ruby-*' --no-pager 2>&1 | head -3
echo "== dmesg tail =="; dmesg | tail -5
EOF
}

arm() {
	echo "== 1/4 install journald drop-in =="
	remote 'mkdir -p /etc/systemd/journald.conf.d /var/log/journal' || exit 1
	$SSH "$DEV" 'cat > /etc/systemd/journald.conf.d/99-ruby-freeze-forensics.conf' <<'EOF'
[Journal]
Storage=persistent
SyncIntervalSec=10s
RateLimitIntervalSec=0
RateLimitBurst=0
SystemMaxUse=2G
EOF
	remote 'systemctl restart systemd-journald' || exit 1

	echo "== 2/4 install sampler =="
	$SSH "$DEV" 'cat > /usr/local/bin/ruby-freeze-sampler' < "$SAMP" || exit 1
	remote 'chmod 755 /usr/local/bin/ruby-freeze-sampler' || exit 1
	$SSH "$DEV" 'cat > /etc/systemd/system/ruby-freeze-sampler.service' <<'EOF'
[Unit]
Description=ruby freeze forensics sampler

[Service]
Type=oneshot
ExecStart=/usr/local/bin/ruby-freeze-sampler
Nice=10
EOF
	$SSH "$DEV" 'cat > /etc/systemd/system/ruby-freeze-sampler.timer' <<'EOF'
[Unit]
Description=ruby freeze forensics sampler timer

[Timer]
OnBootSec=20s
OnUnitActiveSec=30s
AccuracySec=1s

[Install]
WantedBy=timers.target
EOF

	echo "== 3/4 enable timer =="
	remote 'systemctl daemon-reload && systemctl enable --now ruby-freeze-sampler.timer' || exit 1

	echo "== 4/4 verify =="
	sleep 2
	remote 'systemctl list-timers ruby-freeze-sampler.timer --no-pager | head -3; logger -t ruby-forensics "ARMED boot_id=$(cat /proc/sys/kernel/random/boot_id) uname=$(uname -r)"; journalctl -t ruby-sampler -t ruby-forensics -n 4 --no-pager' || exit 1
	echo
	echo "布防完成。测试流程见 docs/zh-CN/tools.md"
	echo "  1) 先复启一次：rubyssh 'systemctl reboot'（watchen 会记录重启）"
	echo "  2) 测试期间保持 l8-freeze-watch.sh 运行"
	echo "  3) 冻结后（若需主动重启）rubyssh 'echo b > /proc/sysrq-trigger'"
	echo "  4) 回启后跑 l8-freeze-collect.sh"
}

disarm() {
	echo "== disarm =="
	remote 'systemctl disable --now ruby-freeze-sampler.timer 2>/dev/null;
		rm -f /etc/systemd/system/ruby-freeze-sampler.timer \
		      /etc/systemd/system/ruby-freeze-sampler.service \
		      /usr/local/bin/ruby-freeze-sampler;
		rm -f /etc/systemd/journald.conf.d/99-ruby-freeze-forensics.conf;
		systemctl daemon-reload;
		systemctl restart systemd-journald;
		echo DISARMED; systemctl is-active systemd-journald'
	echo "journald 已恢复默认配置；/var/log/journal 与历史日志保留。"
}

case "$MODE" in
--check) check ;;
--disarm) disarm ;;
arm | *) arm ;;
esac