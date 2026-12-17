#!/bin/bash
# L8 稳定性复现：扫描最近 N 个 boot 的内核尾部与 warning（找冻结历史特征）。
# 用法：bash l8-freeze-history.sh [N]   # 默认 8
set -u

KEY=~/.ssh/ruby_key
DEV=root@192.168.7.2
SSH="ssh -i $KEY -p 22 -o BatchMode=yes -o ConnectTimeout=6 \
	-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"

N=${1:-8}
for i in $(seq 1 "$N"); do
	echo "===== boot -$i ====="
	$SSH "$DEV" "journalctl -b -$i -k -o short-precise --no-pager 2>/dev/null | tail -5
		echo '-- warning tail:'
		journalctl -b -$i -p warning -o short-precise --no-pager 2>/dev/null | tail -4
		echo '-- warn count:'
		journalctl -b -$i -p warning --no-pager 2>/dev/null | wc -l" 2>&1
done