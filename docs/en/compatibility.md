# Compatibility and hardcoded assumptions

[中文](../zh-CN/compatibility.md)

This project targets one device and one kernel baseline. It is not a generic MT6877 distribution. This page lists what is verified, what is device-specific or hardcoded, and what is a local workaround.

## Tested configuration

| Component | Tested value | Compatibility boundary |
|---|---|---|
| Device | Redmi Note 12 Pro 5G (`ruby`) | Other models sharing MT6877 are not supported or tested |
| SoC | MediaTek MT6877 (2x A78 + 6x A55, Mali-G68 MC4) | Board DTS, clocks, regulators, thermal and GPU values are SoC/board-specific |
| Kernel | Linux 7.3.7 (`v7.3.7`) | Patches are generated against `v7.3.7`; other kernel versions require rebasing and re-testing |
| Bootloader | Stock LK with A/B slots | Boot image layout and LK adaptation assume this stock bootloader and stock boot image |
| Display panel | `m16_36_02_0b` DSI/DSC VDO panel, 60/120 Hz | Panel compatible string, timings, DSC and GPIOs are hardcoded for this panel |
| Touch | Goodix GT9916R on SPI3 | Other touch controllers/GPIOs are not covered |
| PMIC / charger / gauge | MT6359P, MT6360 (charger read-only), TI BQ28Z610 on i2c11 | Different PMIC, charger or gauge wiring is not verified |
| Connectivity | MT6635 combo (Wi-Fi + Bluetooth) | Verified in a local private build only; the vendor connectivity G0 stack is not included in this public repository and matching firmware/NVRAM files are not included |
| Storage | UFS; tested on a 256 GB unit | Partition layout, `nvdata` label/device path and rootfs placement are device-specific |
| Memory map | Device-specific reserved memory, CMA and ramoops regions | Changing RAM size or reserved-memory layout requires DTS changes and re-testing |
| Host / toolchain | WSL2 Ubuntu 26.04, aarch64-linux-gnu-gcc 15.2.0, dtc 1.7.2 | Other hosts/toolchains may work but are not verified |
| Userland | Ubuntu 26.04 + Plasma Mobile 6.6.5, Mesa Panfrost staging | Package list and build scripts assume this Ubuntu release and external Mesa/deb inputs |

## What is implemented, what is hardcoded, and what is a workaround

| Item | State | Notes |
|---|---|---|
| Kernel drivers and bindings | Implemented in patch series | Upstream-style patches; not submitted upstream |
| Board DTS and device tree fragments | Implemented, device-specific | Register bases, GPIOs, IRQs, clocks, supplies, OPP and thermal values are hardcoded for `ruby` |
| LK boot adaptation | Implemented, local-only | `dtbo-wrap.sh`, `pack-boot.py` and `mt6877-xiaomi-ruby-lk-adapt.dtsi` implement the stock LK constraints (fixed-size gzip kernel slot, arm64 shim, non-empty ramdisk slot, DTBO wrapper); not upstreamable |
| Vendor connectivity G0 stack | Omitted from public repository | The vendor CONNAC2X SOC5_0 Wi-Fi/Bluetooth stack contains restrictive or unlicensed files, so it is not included; the 10 patches that depend on it are omitted from `patches/`. Wi-Fi/Bluetooth status refers to a local private build only |
| GPU OPP / EEMGPU | Implemented with fixed policy | Boot-time EEMGPU calibration; 950 MHz has a hardcoded 700 mV floor; no continuous temperature/aging monitor |
| Thermal policy | Implemented with fixed trips | 75°C passive trip with 10°C hysteresis, 113.5°C critical trip, 117°C LVTS hardware protection |
| CPU DVFS | Implemented via MCUPM | Little cluster 500–2000 MHz, big cluster 650–2600 MHz; capacity-dmips values hardcoded |
| Display pipeline | Implemented with panel-specific setup | DSI/DSC timings, 60/120 Hz modes, GCE stream-start sequencing and DISP power domain are board-specific |
| Rootfs user/network/locale | Hardcoded defaults | User `ruby` (UID 1000), `zh_CN.UTF-8`, tty1 autologin, USB NCM `192.168.7.2/24`, `nvdata` import and firmware path `/lib/firmware/mediatek/mt6895/` |
| Rootfs desktop workarounds | Local workarounds | EGL GL→ES fallback shim with `LD_PRELOAD`, lockscreen software rendering wrapper, patched `plasma-settings` deb and pinned Mesa staging; not upstream |
| Platform suspend | Not implemented | Sleep targets are masked; deep suspend is not supported |
| Early-boot fbcon/IOMMU race | Known issue, not fixed | Intermittent display/IOMMU race observed during boot; keep recovery image available |
| Audio / modem / camera | Not implemented | Out of scope for this stage |
| Upstream submission | Not started | Patches remain local development series |

## Scripts and placeholders

- All script paths are generic placeholders (`/path/to/...`); set variables or edit paths for your host.
- Device serial defaults to `YOUR_DEVICE_SERIAL`; verify the real serial before flashing.
- Passwords are supplied through `RUBY_PASS`, `RUBY_USER_PASSWORD` and optionally `RUBY_ROOT_PASSWORD`; no default password is shipped.
- `tools/win/` scripts default to `C:\platform-tools\fastboot.exe`; adjust if fastboot is installed elsewhere.
- `tools/rootfs/build-rootfs.sh` defaults to the Ubuntu `resolute` suite and the USTC mirror; change `SUITE`/`MIRROR` for another environment.
- Firmware, NVRAM, Mesa staging tarball and patched `plasma-settings` deb are external inputs and are not included in this repository.

## Firmware, NVRAM and license boundary

- This repository does not contain binary Wi-Fi/Bluetooth firmware, MCUPM firmware, NVRAM calibration files or other proprietary blobs. Only source code, patches, scripts and text documentation are tracked.
- Firmware names and paths in scripts/docs (for example `/lib/firmware/mediatek/mt6895/`, `WIFI`, `WIFI_CUSTOM`, `conninfra.cfg`) are references only. `tools/rootfs/build-rootfs.sh` copies firmware/NVRAM from the external `FIRMWARE_DIR`/`NVRAM_DIR` directories you provide; `ruby-nvram-import.sh` reads the device's own `nvdata` partition.
- GPL-2.0-only in this repository applies to the project's own source code and patches. Vendor firmware, NVRAM/calibration data and stock firmware images are governed by their own vendor/license terms; GPL-2.0 does not grant redistribution rights for them. Obtain them from your own device or an authorized source and do not redistribute them unless permitted.
- The vendor connectivity G0 stack is not part of this public repository because parts of it carry restrictive or missing license notices (for example MediaTek "strictly prohibited except in accordance with a Software License Agreement" text, an Inprocomm restriction in `tkip_mic.c`, and auto-generated CODA headers without a license grant). The 10 patches that touch that stack are omitted as well; Wi-Fi/Bluetooth are verified only in a local private build.

## Third-party software and patches

- The repository does not contain Mesa source or binaries, the Mesa staging tarball, `plasma-settings` `.deb` packages, Ubuntu rootfs images, or other third-party binaries. Scripts fetch upstream sources and Ubuntu packages at build time; `MESA_TAR` and `PS_FIX_DEB` are external user-provided inputs.
- Source patches under `patches/` include diffs against third-party projects (`s8-mesa/` for Mesa's `meson.build`, `l11/` for KDE `plasma-settings`). Those upstream projects keep their own licenses (Mesa is MIT; KDE packages use their upstream licenses; see each package's copyright file). The repository's `GPL-2.0-only` does not relicense third-party code.
- The EGL GL→ES fallback shim, rootfs overlay, wrappers and scripts in this repository are project-authored source/config files. Files with their own SPDX headers remain under those headers.
- If you distribute a built rootfs image or rebuilt package later, you are responsible for complying with the licenses of the included components (license notices, source availability for GPL/LGPL components, MIT notice for Mesa, etc.). This is not legal advice.

## Before adapting to another device or variant

1. Confirm SoC, PMIC, charger, gauge, panel, touch controller, connectivity combo and storage layout match.
2. Verify the bootloader constraints and keep a stock boot image for recovery.
3. Re-check memory map, reserved memory, CMA and ramoops addresses in the DTS.
4. Re-check panel timings, GPIOs, IRQs, clocks, regulator supplies, OPP and thermal trips.
5. Provide matching firmware/NVRAM and adjust rootfs user/network/firmware paths.
6. Re-run validation (checkpatch, dt-validate, gate-A, on-device feature checks) and a safety review before writing power/thermal changes.
