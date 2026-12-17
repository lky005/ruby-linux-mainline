#!/bin/bash
# Verify safety-critical paths are byte-identical to the v7.3.7 baseline,
# unless the diff is explicitly acknowledged.
set -u
BASE=${BASE:-v7.3.7}
SAFETY_FILE="$(dirname "$0")/safety-paths.txt"

cd /path/to/ruby-linux-src || { echo "kernel repo not found"; exit 2; }

fail=0
while IFS= read -r path; do
    [ -z "$path" ] && continue
    case "$path" in \#*) continue ;; esac
    d=$(git diff "$BASE" -- "$path" | wc -l)
    if [ "$d" -ne 0 ]; then
        echo "CHANGED  $path  ($d diff lines)"
        fail=1
    else
        echo "clean    $path"
    fi
done < "$SAFETY_FILE"

if [ "$fail" -ne 0 ]; then
    echo ""
    echo "RESULT: safety paths differ from $BASE."
    echo "Each must have Safety-Review: in the commit message."
    exit 1
fi
echo ""
echo "RESULT: all safety paths clean vs $BASE"
