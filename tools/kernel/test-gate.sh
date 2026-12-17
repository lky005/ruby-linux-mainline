#!/bin/bash
# P0: verify the pre-commit safety gate actually blocks dangerous paths.
# Runs in a throwaway clone-ish check using the real hook + a temp index.
set -uo pipefail
HOOK=/path/to/ruby-linux/.githooks/pre-commit
cd /path/to/ruby-linux-src || exit 2

echo "== case 1: safe path (scripts/) should PASS =="
echo "# test" >> scripts/checkpatch.pl.dummy
git add scripts/checkpatch.pl.dummy
echo "test safe" > /tmp/msg1
git -c core.hooksPath="$(dirname "$HOOK")" commit --allow-empty-message -F /tmp/msg1 -m "test: safe path" --dry-run >/dev/null 2>&1
bash "$HOOK" >/dev/null 2>&1; echo "hook rc=$? (expect 0)"
git reset -q HEAD scripts/checkpatch.pl.dummy; rm -f scripts/checkpatch.pl.dummy

echo "== case 2: dangerous path should BLOCK (no trailer) =="
mkdir -p drivers/regulator
echo "/* test */" >> drivers/regulator/test-gate.c
git add drivers/regulator/test-gate.c
# simulate commit message without trailer
gitdir=$(git rev-parse --git-dir)
echo "test: touch regulator" > "$gitdir/COMMIT_EDITMSG"
bash "$HOOK"; echo "hook rc=$? (expect 1)"
git reset -q HEAD drivers/regulator/test-gate.c; rm -f drivers/regulator/test-gate.c

echo "== case 3: dangerous path with trailer should PASS =="
mkdir -p drivers/regulator
echo "/* test */" >> drivers/regulator/test-gate.c
git add drivers/regulator/test-gate.c
echo "test: touch regulator" > "$gitdir/COMMIT_EDITMSG"
echo "Safety-Review: docs/en/safety.md" >> "$gitdir/COMMIT_EDITMSG"
bash "$HOOK"; echo "hook rc=$? (expect 0)"
git reset -q HEAD drivers/regulator/test-gate.c; rm -f drivers/regulator/test-gate.c

echo "== cleanup =="
git status --short | head
