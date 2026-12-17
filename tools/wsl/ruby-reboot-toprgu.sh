#!/bin/bash
# ruby: TOPRGU WDT soft reset; hold volume-down at reset to enter LK fastboot.
set -euo pipefail

echo "== TOPRGU soft reset (will disconnect SSH) =="
rubyssh -i "busybox devmem 0x10007024 32 0x40002003"
rubyssh -i "busybox devmem 0x10007008 32 0x1971"
rubyssh -i "busybox devmem 0x10007000 32 0x22000014"
echo "-- sending SWRST --"
rubyssh -i "busybox devmem 0x10007014 32 0x1209" || true
echo "reset sent. Hold volume-down + power now if fastboot is required."
