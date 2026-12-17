#!/usr/bin/env python3
import glob
import re
import subprocess

lkp = glob.glob("/path/to/stock-firmware/images/lk.img")[0]
lk = open(lkp, "rb").read()
lk_strs = set(m.group(0).decode() for m in re.finditer(rb"[a-zA-Z0-9_.-]+,[a-zA-Z0-9_.,-]+", lk))

dts = subprocess.check_output(
    ["dtc", "-I", "dtb", "-O", "dts", "/path/to/ruby-mainline/artifacts/m2/boot-m2.dtb"],
    stderr=subprocess.DEVNULL,
).decode()

adapt = open("/path/to/ruby-linux/tools/kernel/dts/mt6877-xiaomi-ruby-lk-adapt.dtsi").read()
main_dts = open("/path/to/ruby-linux/tools/kernel/dts/mt6877.dtsi").read() + "\n" + open("/path/to/ruby-linux/tools/kernel/dts/mt6877-xiaomi-ruby.dts").read()

lines = dts.splitlines()
i = 0
need = []
while i < len(lines):
    l = lines[i]
    if l.startswith("\t") and not l.startswith("\t\t") and l.endswith(" {"):
        name = l.strip()[:-2]
        depth = 0
        j = i
        compat = []
        while j < len(lines):
            s = lines[j].strip()
            if s.startswith("compatible ="):
                compat.extend(re.findall(r'"([^"]+)"', s))
            depth += lines[j].count("{") - lines[j].count("}")
            if depth == 0:
                break
            j += 1
        matched = [c for c in compat if c in lk_strs]
        if matched:
            need.append((name, matched))
        i = j + 1
    else:
        i += 1

print(f"Top nodes in boot-m2.dtb whose compatible is in lk.img: {len(need)}")
missing = [(n, c) for n, c in need if f"\t{n} {{" not in adapt and f": {n} {{" not in adapt and n not in ("psci", "timer", "cpus", "chosen", "reserved-memory", "memory")]
print(f"Missing from lk-adapt.dtsi ({len(missing)}):")
for n, c in missing:
    print(f"  {n}: {c}")
PY = None
