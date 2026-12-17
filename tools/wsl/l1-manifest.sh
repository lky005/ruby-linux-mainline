#!/bin/bash
# Generate sha256 manifest for L1 artifacts.
set -u
ART=/path/to/artifacts/l1
cd "$ART" || exit 2
echo "=== L1 artifacts ==="
ls -la *.img *.cpio patches/* 2>/dev/null
echo ""
echo "=== sha256 ==="
sha256sum *.img *.cpio patches/* 2>/dev/null | tee MANIFEST.sha256
