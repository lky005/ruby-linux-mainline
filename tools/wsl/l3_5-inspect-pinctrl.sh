#!/bin/bash
# L3.5a: read-only pinctrl/GPIO inspection over rubyssh.
set -u
echo "== kernel =="
rubyssh 'uname -a'
echo "== cmdline slot =="
rubyssh 'cat /proc/cmdline | tr " " "\n" | grep -E "slot_suffix|androidboot.slot="'
echo "== pinctrl dmesg =="
rubyssh 'dmesg | grep -iE "pinctrl|mt6877-pinctrl|gpiochip|EINT" | tail -40'
echo "== pinctrl debugfs =="
rubyssh 'ls /sys/kernel/debug/pinctrl'
echo "== gpio chips =="
rubyssh 'cat /sys/kernel/debug/gpio'
echo "== panel/pmic pins =="
rubyssh 'for f in /sys/kernel/debug/pinctrl/*/pinconf-pins; do echo "--- $f"; grep -E "pin (9|40|107|108|122|167) " "$f"; done'
echo "== pinmux =="
rubyssh 'for f in /sys/kernel/debug/pinctrl/*/pinmux-pins; do echo "--- $f"; grep -E "GPIO(9|40|107|108|122|167)" "$f"; done'
