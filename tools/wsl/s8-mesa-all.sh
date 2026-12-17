#!/bin/bash
# S8 orchestrator: host-only chain (env check -> sysroot -> native tools ->
# clean cross build -> staging tar). Push/benchmark: s8-mesa-push.sh,
# s8-glmark-wayland.sh.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)

for s in s8-mesa-env-check.sh s8-mesa-sysroot.sh s8-mesa-native-tools.sh \
	 s8-mesa-build.sh s8-mesa-stage.sh; do
	echo "==================== $s ===================="
	bash "$HERE/$s" || { echo "S8_CHAIN_FAILED_AT=$s"; exit 1; }
done
echo S8_MESA_ALL_DONE