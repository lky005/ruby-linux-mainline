#!/bin/bash
# Run the gate-A formal checks on the current topic branch vs v7.3.7.
set -u
BASE=${BASE:-v7.3.7}
cd /path/to/ruby-linux-src || exit 2

echo "== range =="
git log --oneline "$BASE"..HEAD

echo ""
echo "== checkpatch --strict on each commit =="
for c in $(git rev-list --reverse "$BASE"..HEAD); do
    subj=$(git log -1 --format=%s "$c")
    out=$(git format-patch -1 --stdout "$c" | ./scripts/checkpatch.pl --strict --no-signoff - 2>&1)
    errs=$(echo "$out" | grep -c "^ERROR")
    warns=$(echo "$out" | grep -c "^WARNING")
    echo "$c  E=$errs W=$warns  $subj"
    if [ "$errs" -ne 0 ]; then
        echo "$out" | grep -A3 "^ERROR" | head -20
    fi
done

echo ""
echo "== upstream-diff (safety paths) =="
bash "$(dirname "$0")/upstream-diff.sh"
