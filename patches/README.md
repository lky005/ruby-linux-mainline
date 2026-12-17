# Patches

Kernel patch series based on Linux 7.3.7 (`v7.3.7`). See [docs/en/patches.md](../docs/en/patches.md) / [docs/zh-CN/patches.md](../docs/zh-CN/patches.md) for the topic table.

- Apply the patches in the explicit order listed in `series.order` (132 entries). It interleaves the base bring-up series (`base/`) with the topic series and places `l6-input-mt6877/0003` before `0005`.
- `base/` contains the 46 non-connectivity base bring-up commits (DT, clocks, pinctrl, display, UFS, CPU DVFS, thermal, keys, gauge, etc.) exported from the local v7.3.7-based tree.
- The vendor connectivity G0 stack is not included in this public repository because parts of it carry restrictive or missing license notices; the 10 patches touching that stack are omitted (`l13-p1/0006`, `l13-wifi-single-sta/*`, `l13-c1c3-g1/{0001,0002,0006,0007}`, `l13-cleanups/{0002,0005,0007}`). Six patches (`base/0042`, `l13-p1/0003`, `l13-disp-pmdomain/0002`, `l13-disp-pmdomain/0003`, `l13-c1c3-g1/0005`, `l13-c1c3-g1/0009`) were re-exported against the tree without the G0/G1 changes so the ordered series applies cleanly.
- Most directories are topic snapshots generated with `git format-patch`; `l11/` is a plain source diff for the Plasma Settings build patch.
- Debug-only series are not included in this public repository.
- Patch metadata is preserved as exported; not every historical/local snapshot carries `Signed-off-by`. The project is licensed GPL-2.0-only.
