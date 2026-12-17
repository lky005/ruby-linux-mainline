#!/usr/bin/env python3
"""Measure KWin atomic-commit cadence from an ioctl strace log."""
import re, sys, statistics
from collections import defaultdict, Counter

path = sys.argv[1]
lines = open(path, errors="ignore").read().splitlines()
pending = {}
events = []
for l in lines:
    m = re.match(r"^(\d+)\s+(\d+\.\d+)\s+ioctl\((\d+),\s+(.*)$", l)
    if not m:
        continue
    tid = int(m.group(1)); t = float(m.group(2)); body = m.group(4)
    name = body.split(",")[0].strip()
    if "DRM_IOCTL_MODE_ATOMIC" not in name:
        continue
    if "<unfinished ...>" in l:
        pending[tid] = (t,)
    elif l.rstrip().endswith("= 0"):
        if tid in pending:
            entry = pending.pop(tid)[0]
            events.append((tid, entry, t, (t - entry) * 1000))
        else:
            events.append((tid, t, t, 0.0))

print("file:", path)
print("atomic syscalls:", len(events))
per = defaultdict(list)
for tid, a, b, d in events:
    per[tid].append((a, b, d))
for tid, evs in per.items():
    exits = [e[1] for e in evs]
    ds = [round((y - x) * 1000, 1) for x, y in zip(exits, exits[1:])]
    durs = [e[2] for e in evs]
    print(f"\nthread {tid}: n={len(evs)} span={exits[-1]-exits[0]:.2f}s "
          f"exit_delta median={statistics.median(ds) if ds else 0:.1f}ms "
          f"mean={sum(ds)/len(ds) if ds else 0:.1f}ms max={max(ds) if ds else 0:.1f}ms")
    print("  exit delta hist:", Counter(ds).most_common(10))
    print(f"  syscall duration median={statistics.median(durs):.1f}ms max={max(durs):.1f}ms")

# burst segmentation based on entry gaps > 300ms
all_t = sorted([e[1] for e in events])
bursts = []
start = prev = None
for t in all_t:
    if start is None:
        start = prev = t
    elif t - prev > 0.3:
        bursts.append((start, prev))
        start = prev = t
    else:
        prev = t
if start is not None:
    bursts.append((start, prev))
print("\nbursts:")
for a, b in bursts:
    n = sum(1 for e in events if a <= e[1] <= b)
    print(f"  {a:.3f}..{b:.3f} dur={b-a:.2f}s commits={n} rate={n/(b-a) if b>a else 0:.1f}/s")
