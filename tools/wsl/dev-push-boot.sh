#!/bin/bash
# Push a boot image to the ruby device over SSH and verify its hash.
# Usage: dev-push-boot.sh <local.img> <remote-path> [port]
set -eo pipefail
IMG=$1
DST=$2
PORT=${3:-2222}
RC=0
ssh -i ~/.ssh/ruby_key -o BatchMode=yes \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    -p "$PORT" root@192.168.7.2 "dd of=$DST bs=1M" < "$IMG" || RC=$?
echo "dd rc=$RC"
ssh -i ~/.ssh/ruby_key -o BatchMode=yes \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    -p "$PORT" root@192.168.7.2 "sha256sum $DST"
sha256sum "$IMG"