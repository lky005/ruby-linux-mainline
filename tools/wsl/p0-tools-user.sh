#!/bin/bash
# P0: install dtschema + b4 for the current user (not root), TUNA mirror.
set -uo pipefail
export PIP_INDEX_URL=https://pypi.tuna.tsinghua.edu.cn/simple
export PIP_TRUSTED_HOST=pypi.tuna.tsinghua.edu.cn
export PATH="$HOME/.local/bin:$PATH"

echo "== remove root symlinks (they point into /root, unusable by the user) =="
sudo -n rm -f /usr/local/bin/dt-validate /usr/local/bin/dt-doc-validate \
    /usr/local/bin/dt-mk-schema /usr/local/bin/dt-extract-example /usr/local/bin/b4 2>/dev/null || true

echo "== pipx install as current user =="
pipx install --force dtschema 2>&1 | tail -4
pipx install --force b4 2>&1 | tail -3

echo "== versions =="
dt-validate --version 2>&1 | head -1
dt-mk-schema --version 2>&1 | head -1
b4 --version 2>&1 | head -1
echo DONE
