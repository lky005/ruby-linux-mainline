#!/usr/bin/env python3
"""Analyze KWin perf CSV + touch CSV for frame pacing.

Usage: l13-scene-analyze.py KWIN_CSV TOUCH_CSV [--min-rng 3000] [--post 0.25]
       [--min-run 15] [--per-second] [--gestures]

Touch gestures with vertical range >= min-rng are treated as scroll gestures;
their [down, up+post] windows are merged for cadence statistics.
Interval classes: 8.27ms = full 120Hz; 16.5_planned = target interval also
2 vblanks; 16.5_missed = target 1 vblank but actual flip late (lateness > 4ms).
"""
import argparse, statistics
from collections import Counter

ap = argparse.ArgumentParser()
ap.add_argument("kwin_csv")
ap.add_argument("touch_csv")
ap.add_argument("--min-rng", type=float, default=3000)
ap.add_argument("--post", type=float, default=0.25)
ap.add_argument("--min-run", type=int, default=15)
ap.add_argument("--t0", type=float, help="ignore gestures starting before this monotonic time (s)")
ap.add_argument("--t1", type=float, help="ignore gestures starting after this monotonic time (s)")
ap.add_argument("--per-second", action="store_true")
ap.add_argument("--gestures", action="store_true")
args = ap.parse_args()

rows = []
for line in open(args.kwin_csv, errors="ignore").read().splitlines()[1:]:
    q = line.split(",")
    if len(q) < 9:
        continue
    try:
        rows.append([int(x) for x in q[:9]])
    except ValueError:
        continue
rows.sort(key=lambda r: r[1])

trows = []
for line in open(args.touch_csv).read().splitlines()[1:]:
    q = line.split(",")
    if len(q) == 6:
        trows.append([int(x) for x in q])

x = y = None
down = None
gest = []
miny = maxy = None
for mono, _s, _us, typ, code, val in trows:
    if typ == 3 and code in (53, 0):
        x = val
    if typ == 3 and code in (54, 1):
        y = val
    if typ == 1 and code == 330:
        if val == 1:
            down = (mono, x, y)
            miny = maxy = y
        elif val == 0 and down:
            gest.append(dict(t0=down[0] / 1e9, t1=mono / 1e9,
                             dur=(mono - down[0]) / 1e6,
                             rng=(maxy - miny) if miny is not None else 0))
            down = None
    if down and y is not None:
        miny = min(miny, y)
        maxy = max(maxy, y)

gest = [g for g in gest
        if (args.t0 is None or g["t0"] >= args.t0)
        and (args.t1 is None or g["t0"] <= args.t1)]
print("kwin frames=%d  touch gestures=%d" % (len(rows), len(gest)))
if not gest:
    raise SystemExit(0)

t_start = min(g["t0"] for g in gest) - 1
t_end = max(g["t1"] for g in gest) + 1.5

if args.per_second:
    print("\n== per-second ==")
    for s in range(int(t_start), int(t_end) + 1):
        fr = [r for r in rows if s * 1e9 <= r[1] < (s + 1) * 1e9]
        if len(fr) < 2:
            continue
        c = Counter()
        for i in range(1, len(fr)):
            df = (fr[i][1] - fr[i - 1][1]) / 1e6
            dt = (fr[i][0] - fr[i - 1][0]) / 1e6
            if df <= 9.5:
                c["8.27"] += 1
            elif df <= 18.2:
                c["planned" if dt > 12 else "missed"] += 1
            elif df <= 27:
                c["24.8"] += 1
            else:
                c["long"] += 1
        rd = [(r[3] - r[2]) / 1e6 for r in fr]
        print("%4d n=%3d 8.27=%3d plan=%3d miss=%3d 24.8=%2d long=%2d | rend med=%.2f max=%5.1f | pred med=%6.1f" % (
            s, len(fr), c["8.27"], c["planned"], c["missed"], c["24.8"], c["long"],
            statistics.median(rd), max(rd), statistics.median(r[8] / 1e6 for r in fr)))

if args.gestures:
    print("\n== gestures ==")
    for i, g in enumerate(gest):
        kind = "TAP" if g["dur"] < 250 and g["rng"] < 300 else ("SCROLL" if g["rng"] >= args.min_rng else "move")
        print("%2d %.3f dur=%5.0fms %-6s rng=%5d" % (i, g["t0"], g["dur"], kind, g["rng"]))

scroll = [g for g in gest if g["rng"] >= args.min_rng]
intervals = sorted((g["t0"], g["t1"] + args.post) for g in scroll)
merged = []
for a, b in intervals:
    if merged and a <= merged[-1][1]:
        merged[-1][1] = max(merged[-1][1], b)
    else:
        merged.append([a, b])

c = Counter()
ai, rend, pred = [], [], []
n = 0
dur = 0.0
for a, b in merged:
    fr = [r for r in rows if a * 1e9 <= r[1] <= b * 1e9]
    n += len(fr)
    dur += b - a
    for r in fr:
        rend.append((r[3] - r[2]) / 1e6)
        pred.append(r[8] / 1e6)
    for i in range(1, len(fr)):
        df = (fr[i][1] - fr[i - 1][1]) / 1e6
        dt = (fr[i][0] - fr[i - 1][0]) / 1e6
        ai.append(df)
        if df <= 9.5:
            c["8.27"] += 1
        elif df <= 18.2:
            c["16.5_planned" if dt > 12 else "16.5_missed"] += 1
        elif df <= 27:
            c["24.8"] += 1
        else:
            c["long"] += 1
tot = sum(c.values()) or 1
print("\n== scroll union: windows=%d frames=%d dur=%.1fs avg=%.1ffps ==" % (
    len(merged), n, dur, n / dur if dur else 0))
print("intervals=%d | 8.27=%d(%.1f%%) 16.5_planned=%d(%.1f%%) 16.5_missed=%d(%.1f%%) 24.8=%d long=%d" % (
    tot, c["8.27"], 100 * c["8.27"] / tot, c["16.5_planned"], 100 * c["16.5_planned"] / tot,
    c["16.5_missed"], 100 * c["16.5_missed"] / tot, c["24.8"], c["long"]))
if ai:
    print("interval med=%.2f p95=%.2f max=%.1f | render med=%.2f p95=%.2f max=%.1f | pred med=%.1f" % (
        statistics.median(ai), sorted(ai)[int(len(ai) * .95)], max(ai),
        statistics.median(rend), sorted(rend)[int(len(rend) * .95)], max(rend),
        statistics.median(pred)))

run = []
prev = None
runs = []
for r in rows:
    t = r[1] / 1e9
    if not (t_start <= t <= t_end):
        prev = r
        run = []
        continue
    if prev and (r[1] - prev[1]) / 1e6 <= 9.5:
        run.append(r)
    else:
        if len(run) >= args.min_run:
            runs.append((run[0][1] / 1e9, run[-1][1] / 1e9, len(run)))
        run = [r]
    prev = r
if len(run) >= args.min_run:
    runs.append((run[0][1] / 1e9, run[-1][1] / 1e9, len(run)))
print("\n== pure 8.27ms runs >=%d frames ==" % args.min_run)
for a, b, k in runs:
    print("  %.3f..%.3f frames=%d dur=%.2fs" % (a, b, k, b - a))
