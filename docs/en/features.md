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
| Wi-Fi | Verified | 2.4/5 GHz scan and association; single STA netdev; CN regulatory domain service |
| Bluetooth | Verified | HCI device up, discovery and peer connectivity |
| Charger | Verified | MT6360 charger telemetry (read-only) |
| Battery gauge | Verified | TI BQ28Z610 voltage, current, state of charge and temperature |
| Thermal | Verified | LVTS zones, 117°C hardware protection, CPU/GPU passive trips at 75°C with 10°C hysteresis and critical trip at 113.5°C |
| CPU DVFS | Verified | MCUPM-managed little cluster 500–2000 MHz and big cluster 650–2600 MHz with schedutil; capacity-dmips set |
| Userland | Verified | Ubuntu 26.04 + Plasma Mobile 6.6.5; Mesa Panfrost; KWin and Plasma render on GPU |

## Known limitations

- Intermittent fbcon/IOMMU race during early boot has been observed and is not fully fixed.
- Platform suspend and deep suspend are disabled; sleep targets are masked.
- Audio, modem and camera are not implemented.
- Patches are local development series and have not been submitted upstream.
- Verification was performed on a single reference device; other hardware revisions may differ.
