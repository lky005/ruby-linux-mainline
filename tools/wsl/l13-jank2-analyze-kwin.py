#!/usr/bin/env python3
import re, datetime, sys, statistics
from collections import Counter, defaultdict

base = sys.argv[1] if len(sys.argv) > 1 else "."
lines = open(base + "/kwin-ioctl-test.log", errors="ignore").read().splitlines()

# strace -ttt: "tid  epoch.frac ioctl(...")"
atoms = []
for l in lines:
    if "DRM_IOCTL_MODE_ATOMIC" not in l:
        continue
    if "<unfinished" in l:
        continue
    if not re.search(r"=\s*0\s*$", l):
        continue
    m = re.match(r"^(\d+)\s+(\d+\.\d+)\s", l)
    if not m:
        continue
    atoms.append((float(m.group(2)), int(m.group(1))))

print("atomic commits (completed):", len(atoms))
if not atoms:
    sys.exit(0)
print("span %.3fs, t0=%s" % (atoms[-1][0] - atoms[0][0],
      datetime.datetime.fromtimestamp(atoms[0][0]).strftime("%H:%M:%S.%f")[:-3]))
per = defaultdict(list)
for t, tid in atoms:
    per[tid].append(t)
for tid, ts in per.items():
    ds = [round((b - a) * 1000, 1) for a, b in zip(ts, ts[1:])]
    print(f"\nthread {tid}: {len(ts)} commits, median={statistics.median(ds) if ds else 0:.1f}ms "
          f"max={max(ds) if ds else 0:.1f}ms")
    print("  delta hist:", Counter(ds).most_common(10))
    print("  gaps>20ms:", [(round(ts[i] - ts[0], 3), d) for i, d in enumerate(ds) if d > 20][:30])

print("\n== commits per 100ms (all threads) ==")
t0 = atoms[0][0]
bins = Counter()
for t, _ in atoms:
    bins[round((t - t0) * 10) / 10] += 1
for b in sorted(bins):
    print(f"{b:6.1f}s: {'#' * bins[b]} ({bins[b]})")

print("\n== kwin main-thread CPU (from /tmp/kwin-cpu.csv) ==")
rows = []
for l in open(base + "/kwin-cpu.csv"):
    p = l.split()
    if len(p) >= 4:
        t = int(p[0])
        # date +%s%3N produced epoch nanoseconds here
        t /= 1e9
        rows.append((t, int(p[1]), int(p[2]), int(p[3])))
for i in range(1, len(rows)):
    t0r, c0, g0, m0 = rows[i - 1]
    t1, c1, g1, m1 = rows[i]
    dt = t1 - t0r
    if dt <= 0:
        continue
    print(datetime.datetime.fromtimestamp(t1).strftime("%H:%M:%S.%f")[:-3],
          f"dt={dt*1000:4.0f}ms cpu={100*(c1-c0)/100/dt:5.1f}% gpu={g1/1e6:.0f}MHz gmin={m1/1e6:.0f}")
