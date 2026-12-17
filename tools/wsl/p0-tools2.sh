#!/bin/bash
# P0: install dtschema + b4 via pipx with TUNA mirror (run as root in WSL).
set -uo pipefail
export PIP_INDEX_URL=https://pypi.tuna.tsinghua.edu.cn/simple
export PIP_TRUSTED_HOST=pypi.tuna.tsinghua.edu.cn

pkill -f "pipx install" 2>/dev/null || true
pkill -f "pip --no-input install" 2>/dev/null || true
sleep 1

echo "== pipx install dtschema =="
pipx install --force dtschema 2>&1 | tail -6

echo "== pipx install b4 =="
pipx install --force b4 2>&1 | tail -4

echo "== versions =="
/root/.local/bin/dt-doc-validate --version 2>/dev/null || echo "dt-doc-validate missing"
/root/.local/bin/dt-mk-schema --version 2>/dev/null || echo "dt-mk-schema missing"
/root/.local/bin/b4 --version 2>/dev/null | head -1 || echo "b4 missing"
echo DONE
