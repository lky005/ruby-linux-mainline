#!/bin/bash
# Wrapper for the L11 rootfs build. Run from Windows:
#   MSYS_NO_PATHCONV=1 wsl -d Ubuntu-26.04 -u root -- bash /mnt/c/.../tools/wsl/l11-build-rootfs.sh
# Env: BASE_ONLY=1 / SKIP_BOOTSTRAP=1 / SKIP_IMAGE=1 / IMG_SIZE=12G / OUTDIR=...
set -e
SRC=/path/to/ruby-linux/tools/rootfs/build-rootfs.sh
sed -i 's/\r$//' "$SRC"
exec env -u http_proxy -u https_proxy -u all_proxy \
  -u HTTP_PROXY -u HTTPS_PROXY -u ALL_PROXY \
  bash "$SRC" "$@"
