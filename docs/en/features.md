# Verified features

[中文](../zh-CN/features.md)

Status reflects on-device verification with the Linux 7.3.7 baseline. "Verified" means the subsystem was exercised on the reference unit; it does not imply long-term stability or coverage of every hardware variant.

| Area | Status | Verification notes |
|---|---|---|
| Boot / DTB | Verified | Independent mainline DTB with LK adaptation layer; boots to systemd rootfs |
| UFS | Verified | UFS host and PHY enumerate storage; MT6359 `ldo_vemc_1`/`ldo_vufs` supplies; runtime PM cycles |
| PMIC / pinctrl | Verified | pwrap read, MT6359 MFD and regulator set, pinctrl/GPIO/EINT |
| Display | Verified | DSI/DSC panel, 60/120 Hz modes, backlight, GCE stream start, display IOMMU/SMI and DISP power domain |
| GPU | Verified | Panfrost Mali-G68; MFG PLL/clocks; devfreq 385/670/890/950 MHz; GPU OPP voltage with per-device EEMGPU calibration |
| Touch | Verified | Goodix GT9916R over SPI3 reports touch events |
| Keys | Verified | Volume up/down and power key events |
| Wi-Fi | Verified (local private build only) | 2.4/5 GHz scan and association; single STA netdev; CN regulatory domain service; vendor G0 stack and firmware/NVRAM not in public repo |
| Bluetooth | Verified (local private build only) | HCI device up, discovery and peer connectivity; vendor BTIF/G0 stack not in public repo |
| Charger | Verified | MT6360 charger telemetry (read-only) |
| Battery gauge | Verified | TI BQ28Z610 voltage, current, state of charge and temperature |
| Thermal | Verified | LVTS zones, 117°C hardware protection, CPU/GPU passive trips at 75°C with 10°C hysteresis and critical trip at 113.5°C |
| CPU DVFS | Verified | MCUPM-managed little cluster 500–2000 MHz and big cluster 650–2600 MHz with schedutil; capacity-dmips set; MCUPM/MBOX options enabled in the public config |
| Modern desktop kernel | Verified | ZRAM (zstd) swap, PSI, userfaultfd, binfmt_misc, FUSE, bridge/VLAN, nftables/iptables/conntrack, socket diagnostics; loadable modules are staged under `/lib/modules/<release>` |
| Userland | Verified | Ubuntu 26.04 + Plasma Mobile 6.6.5; Mesa Panfrost; KWin and Plasma render on GPU |

## Known limitations

These are known open issues or hard boundaries; see
[compatibility.md](compatibility.md#known-issues-and-boundaries) for symptoms, failure meanings and
recovery steps.

- **Boot screen colors**: the shim intentionally paints blue then green before the kernel console;
  stuck blue/green indicates a boot failure (no external UART).
- **Early-boot fbcon/IOMMU race**: intermittent garbled display and non-enumerating USB (~64 s
  timeout), not fixed.
- **USB-triggered boot**: may show intermittent first-frame garble (`bootreason=usb`), usually
  self-clearing at the lock screen.
- **White-screen hard hang**: one pure-white desktop hang was observed after scroll + brightness
  change (system stayed alive over SSH); rare and open.
- **Platform suspend/deep suspend**: not enabled and masked; forcing it can black-screen.
- **Display boundaries**: 120 Hz is not persisted across DPMS; early/rapid brightness DCS writes
  during video start can garble.
- **Other intermittent events**: occasional GPU `gpu sched timeout` and UFS `saved_uic_err 0x2`
  logs are tracked but not fully fixed.
- **Public build configuration**: the public `ruby.config` enables the MCUPM/MBOX CPU DVFS
  options and the modern desktop features (ZRAM/zstd, PSI, userfaultfd, binfmt_misc,
  FUSE/bridge/VLAN, nftables/iptables/conntrack, socket diagnostics). The larger helpers are
  loadable modules built by `tools/kernel/build-modules.sh` and included in the CI artifact as
  `ruby-modules-<release>.tar.gz`; install them under `/lib/modules/$(uname -r)` or FUSE,
  bridge/VLAN, iptables and nft ct/nat/masq will not be available. The vendor Wi-Fi/Bluetooth
  stack is not included, and its config switches stay commented out (default off) - enable them
  only if you add that stack externally.
- Audio, modem and camera are not implemented.
- Patches are local development series and have not been submitted upstream.
- Verification was performed on a single reference device; other hardware revisions may differ.
