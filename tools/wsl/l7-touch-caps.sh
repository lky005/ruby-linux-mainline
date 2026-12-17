#!/bin/bash
# L7.5: touch device capabilities (abs/key/prop bits).
set -u
rubyssh -i "sh -s" <<'EOF'
mount -t proc proc /proc 2>/dev/null
R=/proc/1/root
echo MARK-CAPS
chroot $R sh -c 'cat /sys/class/input/input0/capabilities/abs /sys/class/input/input0/capabilities/key /sys/class/input/input0/capabilities/prop 2>/dev/null'
echo MARK-DEVICES-BLOCK
chroot $R sh -c 'grep -A6 "Goodix" /proc/bus/input/devices'
EOF
