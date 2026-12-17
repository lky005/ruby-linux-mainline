#!/bin/bash
set -euo pipefail
SSH="rubyssh"
OUT=/path/to/artifacts/l1/expdb-selfdtb.img

echo "== find expdb partition =="
PART=$($SSH 'grep -l "PARTNAME=expdb" /sys/block/sd*/sd*/uevent /sys/block/mmcblk*/mmcblk*p*/uevent 2>/dev/null | head -1 | xargs -r dirname | xargs -r basename' || true)
echo "PART=$PART"
if [ -z "$PART" ]; then
    $SSH 'ls -la /dev/block/by-name/ /dev/disk/by-partlabel/ 2>&1 || grep -H PARTNAME /sys/block/*/*/uevent 2>/dev/null | head -40'
    exit 1
fi

echo "== dump /dev/$PART to $OUT =="
$SSH "dd if=/dev/$PART bs=1M 2>/dev/null" > "$OUT"
ls -lh "$OUT"

echo "== LK panics / asserts / dtb / overlay errors =="
rg -a -n -B6 -A4 "panic \(caller|ASSERT at|data_abort|prefetch abort|undefined instruction|fdt|dtb|dtbo|overlay|ufdt|fail|not found" "$OUT" | tail -n 120 || true
