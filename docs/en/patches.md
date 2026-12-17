# Patch series

[中文](../zh-CN/patches.md)

All series are based on Linux 7.3.7 (`v7.3.7`). Apply them in the explicit order in `patches/series.order` (132 patches); some later series depend on earlier ones. Always run `git apply --check` and `tools/kernel/gate-a.sh` before building.

## Early bring-up series

| Directory | Files | Topic |
|---|---|---|
| `base/` | 46 | Non-connectivity base bring-up commits (DT, clocks, pinctrl, display, UFS, CPU DVFS, thermal, keys, gauge, etc.) |
| `l6-input-mt6877/` | 10 | pinctrl macros and Goodix touch input |
| `l7-gpu-runtime/` | 3 | Panfrost runtime PM / GPU bring-up |
| `l7-display-align/` | 1 | display alignment fixes |
| `l7-touch-abs/` | 1 | touch ABS fixes |
| `l7-pwrkey/` | 1 | power key wakeup |
| `l7-thermal-protect/` | 1 | LVTS hardware protection |
| `l8-mfgao/` | 6 | MFG PLL provider and clock setup |
| `l8-gce/` | 3 | GCE bring-up and stream start sequencing |
| `l8-display/` | 2 | display fixes |
| `l8-panfrost/` | 1 | Panfrost G68 support |
| `l8-dts-cleanup/` | 2 | device-tree cleanup |
| `l8-poweroff/` | 3 | MT6359 poweroff |
| `l9-gauge/` | 4 | battery gauge integration |
| `l11/` | 1 | Plasma Settings fix |
| `s8-mesa/` | 1 | Mesa build-chain patch |

## L13 performance and platform series

| Directory | Files | Topic |
|---|---|---|
| `l13-b3-mcupm/` | 10 | MCUPM mailbox, DVFS and CPU thermal |
| `l13-p0/` | 4 | UFS runtime PM and GPU boost fixes |
| `l13-p1/` | 5 | UFS supplies, CPU idle states, capacity and noise cleanup |
| `l13-display-fix/` | 2 | display refresh-rate and vblank fixes |
| `l13-gpu-boost/` | 1 | GPU devfreq boost |
| `l13-display-iommu/` | 7 | display IOMMU/SMI and larb port table |
| `l13-disp-pmdomain/` | 4 | DISP power domain and DSI IRQ ordering |
| `l13-c1c3-g1/` | 7 | i2c11 battery gauge, dual-battery fix, Bluetooth core fixes |
| `l13-cleanups/` | 4 | FQMTR calibration, Bluetooth HCI cleanup, gauge cleanup |
| `l13-thermal/` | 1 | CPU/GPU thermal trips and cooling maps |
| `l13-gpu-opp/` | 4 | GPU OPP voltage and per-device EEMGPU calibration |

Debug-only series used during bring-up are not included in this public repository. The vendor connectivity G0 stack is also omitted because parts of it carry restrictive or missing license notices; the 10 patches that touch it (`l13-p1/0006`, `l13-wifi-single-sta/*`, `l13-c1c3-g1/{0001,0002,0006,0007}`, `l13-cleanups/{0002,0005,0007}`) are not included, and Wi-Fi/Bluetooth are verified only in a local private build.
