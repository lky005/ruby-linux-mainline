#!/usr/bin/env python3
"""Summarize a ruby-monitor CSV: benchmark windows, frequencies, temperatures."""
import csv
import sys
from collections import Counter, defaultdict
from datetime import datetime, timezone, timedelta

path = sys.argv[1] if len(sys.argv) > 1 else \
    "/path/to/artifacts/l13/ruby-monitor-20261214-075619.csv"
rows = []
with open(path, newline="") as f:
    rd = csv.DictReader(f)
    for r in rd:
        rows.append(r)
if not rows:
    sys.exit("empty log")

def num(r, k):
    try:
        return float(r[k])
    except (KeyError, ValueError):
        return None

t0 = int(rows[0]["epoch_ms"]) / 1000.0
t1 = int(rows[-1]["epoch_ms"]) / 1000.0
tz = timezone(timedelta(hours=8))
print("log: %s" % path)
print("span: %s .. %s (%.1f s), %d samples" %
      (datetime.fromtimestamp(t0, tz).strftime("%H:%M:%S"),
       datetime.fromtimestamp(t1, tz).strftime("%H:%M:%S"), t1 - t0, len(rows)))

def is_load(r):
    b0 = num(r, "busy0_pct") or 0
    b6 = num(r, "busy6_pct") or 0
    g = num(r, "gpu_hz") or 0
    return b0 >= 15 or b6 >= 15 or g >= 890000000

print("\n== GPU frequency occupancy ==")
gpu = Counter(int(num(r, "gpu_hz") or 0) for r in rows)
for hz, n in sorted(gpu.items(), reverse=True):
    print("  %4.0f MHz: %4d s" % (hz / 1e6, n))

print("\n== CPU policy occupancy ==")
for key in ("cpu0_khz", "cpu6_khz"):
    c = Counter(int(num(r, key) or 0) for r in rows)
    print(" ", key)
    for khz, n in sorted(c.items(), reverse=True):
        print("    %4.0f MHz: %4d s" % (khz / 1000, n))

print("\n== busy / temperature extremes ==")
for key in ("busy0_pct", "busy6_pct"):
    vals = [(num(r, key), int(r["epoch_ms"]) / 1000.0) for r in rows if num(r, key) is not None]
    if vals:
        v, t = max(vals)
        print("  max %s = %.1f%% at %s" % (key, v, datetime.fromtimestamp(t, tz).strftime("%H:%M:%S")))
temp_keys = [k for k in rows[0] if k.startswith("temp_")]
for k in temp_keys:
    vals = [(num(r, k), int(r["epoch_ms"]) / 1000.0) for r in rows if num(r, k) is not None]
    if vals:
        v, t = max(vals)
        print("  max %s = %.1f C at %s" % (k, v / 1000.0, datetime.fromtimestamp(t, tz).strftime("%H:%M:%S")))

# contiguous load segments
segs = []
start = None
for i, r in enumerate(rows):
    if is_load(r):
        if start is None:
            start = i
    else:
        if start is not None:
            segs.append((start, i - 1))
            start = None
if start is not None:
    segs.append((start, len(rows) - 1))

print("\n== load segments (CPU busy>=15%% or GPU>=890MHz) ==")
for a, b in segs:
    if b - a < 2:
        continue
    ts = int(rows[a]["epoch_ms"]) / 1000.0
    te = int(rows[b]["epoch_ms"]) / 1000.0
    sub = rows[a:b + 1]
    gpu_max = max(int(num(r, "gpu_hz") or 0) for r in sub)
    p0_max = max(int(num(r, "cpu0_khz") or 0) for r in sub)
    p6_max = max(int(num(r, "cpu6_khz") or 0) for r in sub)
    b0_max = max((num(r, "busy0_pct") or 0) for r in sub)
    b6_max = max((num(r, "busy6_pct") or 0) for r in sub)
    tmax = 0
    tkey = ""
    for k in temp_keys:
        v = max((num(r, k) or 0) for r in sub)
        if v > tmax:
            tmax, tkey = v, k
    print("  %s..%s (%ds): busy0<=%.1f%% busy6<=%.1f%% p0<=%.0fMHz p6<=%.0fMHz gpu<=%.0fMHz maxT=%.1fC(%s)" % (
        datetime.fromtimestamp(ts, tz).strftime("%H:%M:%S"),
        datetime.fromtimestamp(te, tz).strftime("%H:%M:%S"), te - ts + 1,
        b0_max, b6_max, p0_max / 1000, p6_max / 1000, gpu_max / 1e6,
        tmax / 1000.0, tkey))

# peak window by busy sum
best = (0, None, None)
for i in range(len(rows)):
    s = (num(rows[i], "busy0_pct") or 0) + (num(rows[i], "busy6_pct") or 0)
    if s > best[0]:
        best = (s, i, rows[i])
if best[2]:
    r = best[2]
    print("\n== peak CPU sample ==")
    print("  %s %s" % (datetime.fromtimestamp(int(r["epoch_ms"]) / 1000.0, tz).strftime("%H:%M:%S"), r))
