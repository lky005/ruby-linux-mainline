#!/usr/bin/env python3
"""Detailed stats for the active benchmark window."""
import csv
from collections import Counter
from datetime import datetime, timezone, timedelta
import sys

path = sys.argv[1]
start_s = sys.argv[2] if len(sys.argv) > 2 else "07:59:50"
end_s = sys.argv[3] if len(sys.argv) > 3 else "08:08:56"
tz = timezone(timedelta(hours=8))

def secs(hms):
    h, m, s = map(int, hms.split(":"))
    return h * 3600 + m * 60 + s

lo, hi = secs(start_s), secs(end_s)
rows = []
with open(path, newline="") as f:
    for r in csv.DictReader(f):
        d = datetime.fromtimestamp(int(r["epoch_ms"]) / 1000.0, tz)
        ss = d.hour * 3600 + d.minute * 60 + d.second
        if lo <= ss <= hi:
            rows.append(r)

def vals(k):
    return [float(r[k]) for r in rows if r.get(k) not in (None, "")]

print("window %s..%s: %d samples" % (start_s, end_s, len(rows)))
for k in ("cpu0_khz", "cpu6_khz", "gpu_hz"):
    v = vals(k)
    c = Counter(int(x) for x in v)
    print("\n%s: min=%.0f avg=%.0f max=%.0f" % (k, min(v), sum(v)/len(v), max(v)))
    for x, n in sorted(c.items(), reverse=True)[:8]:
        unit = 1e6 if k == "gpu_hz" else 1000
        print("  %6.0f MHz: %d s" % (x / unit, n))
for k in ("busy0_pct", "busy6_pct"):
    v = vals(k)
    print("\n%s: avg=%.1f%% max=%.1f%%" % (k, sum(v)/len(v), max(v)))
print("\nCUR vs WFI (firmware follow)")
for c in range(3):
    pairs = [(int(r["cur%d" % c]), int(r["wfi%d" % c])) for r in rows]
    eq = sum(1 for a, b in pairs if a == b)
    print("  cluster%d: equal %d/%d (%.1f%%), mismatches=%s" %
          (c, eq, len(pairs), 100.0 * eq / len(pairs),
           Counter((a, b) for a, b in pairs if a != b).most_common(5)))
print("\nTemperature maxima:")
for k in [k for k in rows[0] if k.startswith("temp_")]:
    v = vals(k)
    print("  %s: max %.1f C, avg %.1f C" % (k, max(v)/1000.0, sum(v)/len(v)/1000.0))
