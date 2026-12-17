#!/bin/bash
# L8 Gate A: checkpatch all L8 patch files in sequence.
set -u
cd /path/to/ruby-linux-src || exit 1
export PATH="$HOME/.local/bin:$PATH"
P=/path/to/ruby-linux/patches

rc=0
for f in "$P"/l8-dts-cleanup/*.patch "$P"/l8-mfgao/*.patch "$P"/l8-panfrost/*.patch; do
	echo "=== $(basename "$f")"
	scripts/checkpatch.pl --strict --no-tree "$f" > /tmp/checkpatch.out 2>&1 || rc=1
	grep -E "^(total:|NOTE:|ERROR:|WARNING:)" /tmp/checkpatch.out | head -6
done
exit $rc
