# ruby-linux

Mainline Linux 7.3.7 bring-up for Redmi Note 12 Pro 5G (`ruby`, MediaTek MT6877).

This repository collects kernel patch series, device-tree and config fragments, build/rootfs tooling, and verified bring-up documentation. The goal is an independent device tree and upstream-style subsystem drivers instead of runtime modification of the stock DTBO.

[中文说明](README.zh-CN.md)

## Status

Verified on one reference device with Linux 7.3.7. Compatibility boundaries and hardcoded assumptions are listed in [docs/en/compatibility.md](docs/en/compatibility.md).

| Area | Status | Notes |
|---|---|---|
| Boot and initramfs | Verified | Independent mainline DTB plus LK adaptation layer; systemd rootfs boot |
| UFS and PMIC | Verified | UFS host/PHY, pwrap, MT6359 MFD and regulators, runtime PM |
| Display | Verified | DSI/DSC panel at 60/120 Hz, GCE, backlight, display IOMMU/SMI, DISP power domain |
| GPU | Verified | Panfrost Mali-G68, MFG PLL/clocks, devfreq 385/670/890/950 MHz, GPU OPP voltage with per-device EEMGPU calibration |
| Input | Verified | Goodix GT9916R touch, volume keys, power key |
| Connectivity | Verified in local private build only | Wi-Fi 2.4/5 GHz (single STA, CN regulatory) and Bluetooth HCI verified in a local private build; the vendor connectivity G0 stack is not included in this public repository (see [compatibility.md](docs/en/compatibility.md)) |
| Power and battery | Verified | MT6360 charger (read-only), TI BQ28Z610 battery gauge and temperature |
| Thermal | Verified | LVTS zones and hardware protection, CPU/GPU passive trips and cooling maps |
| CPU DVFS | Verified | MCUPM-managed little/big cluster DVFS with schedutil and capacity-dmips |
| Userland | Verified | Ubuntu 26.04 + Plasma Mobile 6.6.5, Mesa Panfrost, KWin GPU rendering |
| Platform suspend | Not enabled | Sleep targets masked; requires separate validation |
| Audio, modem, camera | Not covered | Out of scope for this stage |
| Upstream submission | Not started | Patches are local and have not been sent upstream |

## Repository layout

| Path | Contents |
|---|---|
| `patches/` | Kernel patch series grouped by topic, based on Linux 7.3.7; apply in `patches/series.order` order |
| `tools/kernel/` | Config fragment, device-tree fragments, safety path list, gate scripts |
| `tools/rootfs/` | Rootfs build scripts, overlay files, EGL shim, package list |
| `tools/wsl/` | Curated build, pack, apply and verification scripts |
| `tools/win/` | Fastboot flash and Android revert helpers |
| `docs/` | Concise bilingual documentation (`en/` and `zh-CN/`) |
| `.github/workflows/` | CI: kernel build on `ubuntu-26.04` (x64 cross) and Mesa build on `ubuntu-26.04-arm` |
| `LICENSE` | GPL-2.0-only |

## Build and flash

See [docs/en/build-and-flash.md](docs/en/build-and-flash.md). This is a device-specific bring-up repository; read [docs/en/safety.md](docs/en/safety.md) before writing anything to a device. Back up the stock partitions and verify the device serial before flashing.

## Documentation

- English: [docs/en/overview.md](docs/en/overview.md), [compatibility.md](docs/en/compatibility.md), [features.md](docs/en/features.md), [build-and-flash.md](docs/en/build-and-flash.md), [patches.md](docs/en/patches.md), [tools.md](docs/en/tools.md), [safety.md](docs/en/safety.md)
- 中文: [docs/zh-CN/overview.md](docs/zh-CN/overview.md)、[compatibility.md](docs/zh-CN/compatibility.md)、[features.md](docs/zh-CN/features.md)、[build-and-flash.md](docs/zh-CN/build-and-flash.md)、[patches.md](docs/zh-CN/patches.md)、[tools.md](docs/zh-CN/tools.md)、[safety.md](docs/zh-CN/safety.md)
- Index: [docs/README.md](docs/README.md)

## Safety and scope

This is an experimental bring-up project for one device family. It is not affiliated with Xiaomi or MediaTek and comes with no warranty. Do not apply patches or scripts blindly: verify the hardware variant, keep a stock boot image for recovery, and do not write PMIC voltages, charger configuration, Type-C PD state, efuse data, or thermal thresholds without an explicit safety review. See [docs/en/safety.md](docs/en/safety.md).

## License

GPL-2.0-only, the same license as the Linux kernel. Kernel patch series keep their original author and `Signed-off-by` metadata where present.
