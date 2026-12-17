#!/bin/bash
# Static gate for tools/rootfs (no rootfs build): syntax, line endings, modes, privacy.
set -euo pipefail
REPO=$(cd "$(dirname "$0")/../.." && pwd)
cd "$REPO"

fail=0
scripts=()
for f in tools/rootfs/*.sh tools/rootfs/overlay/usr/local/sbin/*.sh \
	tools/rootfs/overlay/usr/local/bin/* tools/ci/*.sh; do
	[ -f "$f" ] && scripts+=("$f")
done

for f in "${scripts[@]}"; do
	if ! bash -n "$f"; then
		echo "lint: bash -n failed: $f" >&2
		fail=1
	fi
done

if command -v shellcheck >/dev/null 2>&1; then
	if ! shellcheck -S error "${scripts[@]}"; then
		echo "lint: shellcheck failed" >&2
		fail=1
	fi
else
	echo "lint: shellcheck not installed (skipped)"
fi

if grep -rlI $'\r' tools/rootfs tools/ci .github/workflows 2>/dev/null | grep -q .; then
	echo "lint: CRLF line endings found:" >&2
	grep -rlI $'\r' tools/rootfs tools/ci .github/workflows 2>/dev/null >&2
	fail=1
fi

for f in "${scripts[@]}"; do
	if [ ! -x "$f" ]; then
		echo "lint: not executable: $f" >&2
		fail=1
	fi
done

if ! bash tools/ci/privacy-scan.sh; then
	fail=1
fi

if [ "$fail" -ne 0 ]; then
	echo "rootfs-lint: FAIL" >&2
	exit 1
fi
echo "rootfs-lint: PASS (${#scripts[@]} scripts)"
