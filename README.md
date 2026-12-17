# ruby-linux

Mainline Linux 7.3.7 bring-up for Redmi Note 12 Pro 5G (`ruby`, MediaTek MT6877V/TTZA).

This repository collects kernel patch series, device-tree and config fragments, build/rootfs tooling, and verified bring-up documentation. The goal is an independent device tree and upstream-style subsystem drivers instead of runtime modification of the stock DTBO.

[中文说明](README.zh-CN.md)

## Reference hardware

Actual components observed on the reference unit. Other units of the same model may use different parts; verify the IDs before applying DTS, regulator or GPIO changes.

| Component | Reference unit ID / vendor |
|---|---|
| SoC | MediaTek MT6877V/TTZA (2x Cortex-A78 + 6x Cortex-A55) |
| GPU | ARM Mali-G68 MC4 (Panfrost) |
| PMIC / regulators | MediaTek MT6359P (pwrap) + MediaTek MT6315 (SPMI regulator) |
| Charger | MediaTek MT6360 (I2C `0x34`, charge telemetry read-only) |
| Battery gauge | Texas Instruments BQ28Z610 (I2C11 `0x55`) |
| Touch | Goodix GT9916R (SPI, modalias `spi:gt9916`, driver `goodix-berlin-spi`) |
| Display panel | `m16_36_02_0b` DSI/DSC VDO panel (60/120 Hz) |
| Storage | Samsung KM8F9001JM-B813 UFS (`rev 0700`) |
| Wi-Fi / Bluetooth | MediaTek MT6635 / CONNAC2X SOC5_0 combo (chip ID `0x66358a11`; local private build only) |

## Status

Verified on one reference device with Linux 7.3.7. Compatibility boundaries and hardcoded assumptions are in [docs/en/compatibility.md](docs/en/compatibility.md).

| Area | Status | Notes |
|---|---|---|
| Boot and initramfs | Verified | Independent mainline DTB plus LK adaptation layer; systemd rootfs boot |
| UFS and PMIC | Verified | UFS host/PHY, pwrap, MT6359 MFD and regulators, runtime PM |
| Display | Verified | DSI/DSC panel at 60/120 Hz, GCE, backlight, display IOMMU/SMI, DISP power domain |
| GPU | Verified | Panfrost Mali-G68, MFG PLL/clocks, devfreq 385/670/890/950 MHz, GPU OPP with per-device EEMGPU calibration |
| Input | Verified | Goodix GT9916R touch, volume keys, power key |
| Connectivity | Local private build only | Wi-Fi 2.4/5 GHz and Bluetooth HCI verified in a local private build; the vendor connectivity G0 stack is not included in this public repository |
| Power and battery | Verified | MT6360 charger (read-only), TI BQ28Z610 gauge and temperature |
| Thermal | Verified | LVTS zones and hardware protection, CPU/GPU passive trips and cooling maps |
| CPU DVFS | Verified | MCUPM-managed little/big cluster DVFS with schedutil and capacity-dmips; MCUPM/MBOX options enabled in the public config |
| Kernel features | Verified | ZRAM (zstd) swap, PSI, userfaultfd, binfmt_misc, FUSE/bridge/VLAN, nftables/iptables/conntrack and socket diagnostics; larger helpers are loadable modules installed under `/lib/modules/<release>` |
| Userland | Verified | Ubuntu 26.04 + Plasma Mobile 6.6.5, Mesa Panfrost, KWin GPU rendering |
| Platform suspend | Not enabled | Sleep targets masked; requires separate validation |
| Audio, modem, camera | Not covered | Out of scope for this stage |
| Upstream submission | Not started | Patches are local and have not been sent upstream |

## Known issues and boundaries

Short summary; detailed symptoms, failure meanings and recovery steps are in [docs/en/compatibility.md](docs/en/compatibility.md#known-issues-and-boundaries).

| Issue / boundary | Status | What to know |
|---|---|---|
| Blue then green screen at boot | Expected | `pack-boot.py` shim paints blue (`0xff102030`) then green (`0xff00a000`) to the LK framebuffer. Normal path: LK logo → blue → green → boot console. Stuck blue = shim/copy/TOPRGU; stuck green = kernel early hang (no external UART). |
| Occasional boot garble and USB not enumerating | Known, not fixed | Early-boot fbcon/IOMMU race (OVL0/larb0 port2 fault → vblank/flip_done timeout, ~64 s). May also be a non-fatal fault log. Reboot or reflash a known-good image; keep slot A stock. |
| First-frame garble on USB-triggered boot | Known, intermittent | After `poweroff` with USB attached, VBUS wake (`bootreason=usb`) is a separate display path; garbled console usually clears at the lock screen. |
| Pure white screen / desktop hard hang | Rare, open | Observed once after scroll + brightness change; system remained reachable over SSH; recovered by reboot. Not reproduced in short retests. |
| Suspend / deep suspend | Not enabled | Sleep targets are masked; forcing deep suspend can black-screen and need a 10–15 s power press to recover. |
| Refresh rate / brightness boundaries | Known limits | 60/120 Hz supported; DPMS off/on returns to preferred 60 Hz (120 Hz not persisted). Runtime brightness works; early/rapid DCS brightness writes during video start can garble. |
| Other intermittent events | Known, tracked | Occasional GPU `gpu sched timeout` / `AS_ACTIVE` reset, UFS `saved_uic_err 0x2` at boot, and (private connectivity build) `ahb_apb_timeout` log noise. |
| Public build configuration | Boundary | Public `tools/kernel/ruby.config` enables the MCUPM CPU DVFS options (`MTK_MBOX`/`MTK_TINYSYS_IPI`/`MTK_MCUPM`/`MTK_MCUPM_CPUFREQ`) and the modern desktop features (ZRAM/zstd, PSI, userfaultfd, binfmt_misc, FUSE/bridge/VLAN, nftables/iptables/conntrack, socket diagnostics). Because the LK kernel slot is fixed-size, the larger networking/filesystem helpers are loadable modules; install the CI-generated modules tree (`ruby-modules-<release>.tar.gz`) under `/lib/modules/<uname -r>`. The vendor Wi-Fi/Bluetooth stack is not part of the public tree, so its config switches stay commented out in `ruby.config` (default off) and only take effect if you add that stack externally. |

## Device access

- **USB NCM link (default SSH path)**: the device exposes `usb0` with static `192.168.7.2/24` (set by the initramfs and rootfs `ruby-usb0-net.service`; NetworkManager marks `usb0` unmanaged). Configure the host-side USB NCM adapter to static `192.168.7.1/24` — for example `ip addr add 192.168.7.1/24 dev <usb-iface>; ip link set <usb-iface> up` on Linux, or the same IPv4 on the Windows NCM/RNDIS adapter. SSH uses this USB link, not Wi-Fi.
- **SSH**: `root@192.168.7.2`. The public rootfs enables OpenSSH on port 22 (`PermitRootLogin yes`, password authentication; passwords are set at rootfs build time and not shipped). `tools/wsl/rubyssh.sh` defaults to `RUBY_HOST=192.168.7.2`, key `RUBY_KEY=~/.ssh/ruby_key`, password `RUBY_PASS`; it tries the key first, then password, probes port `2222` first and falls back to `22` (`-r` forces 2222, `-i` forces 22). The initramfs dropbear uses port 22 with password authentication only.
- **Device accounts**: `ruby` (UID 1000) and `root`; tty1 autologin is enabled; network service is NetworkManager, with `usb0` excluded from management.

## Build and flash

See [docs/en/build-and-flash.md](docs/en/build-and-flash.md). This is a device-specific bring-up repository; read [docs/en/safety.md](docs/en/safety.md) before writing anything to a device. Back up the stock `boot_a`, `boot_b` and `misc` partitions and verify the device serial before flashing.

## Documentation

- English: [overview](docs/en/overview.md), [compatibility](docs/en/compatibility.md), [features](docs/en/features.md), [build-and-flash](docs/en/build-and-flash.md), [patches](docs/en/patches.md), [tools](docs/en/tools.md), [safety](docs/en/safety.md)
- 中文：[概览](docs/zh-CN/overview.md)、[兼容性与边界](docs/zh-CN/compatibility.md)、[已验证功能](docs/zh-CN/features.md)、[构建与刷机](docs/zh-CN/build-and-flash.md)、[补丁](docs/zh-CN/patches.md)、[工具](docs/zh-CN/tools.md)、[安全与范围](docs/zh-CN/safety.md)
- Index: [docs/README.md](docs/README.md)

## Safety and scope

This is an experimental bring-up project for one device family. It is not affiliated with Xiaomi or MediaTek and comes with no warranty. Do not apply patches or scripts blindly: verify the hardware variant, keep a stock boot image for recovery, and do not write PMIC voltages, charger configuration, Type-C PD state, efuse data, or thermal thresholds without an explicit safety review. See [docs/en/safety.md](docs/en/safety.md).

## License

GPL-2.0-only, the same license as the Linux kernel. Kernel patch series keep their original author and `Signed-off-by` metadata where present.
