#!/bin/bash
# P0: install kernel validation tooling (run as root in WSL).
set -uo pipefail

echo "== apt update =="
apt-get update -qq

echo "== apt install (sparse, pipx, yaml) =="
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
    sparse pipx python3-pip python3-venv libyaml-dev \
    python3-jsonschema python3-yaml || echo "apt partial fail"

echo "== versions (apt) =="
sparse --version 2>/dev/null | head -1 || echo "sparse missing"
pipx --version 2>/dev/null || echo "pipx missing"

echo "== dtschema via pipx (official) =="
pipx install dtschema 2>&1 | tail -4 || echo "dtschema pipx failed"
pipx install b4 2>&1 | tail -3 || echo "b4 pipx failed"

echo "== versions (pipx) =="
export PATH="$HOME/.local/bin:$PATH"
dt-doc-validate --version 2>/dev/null || echo "dt-doc-validate missing"
dt-mk-schema --version 2>/dev/null || echo "dt-mk-schema missing"
b4 --version 2>/dev/null || echo "b4 missing"
echo "DONE"
