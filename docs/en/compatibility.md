# Compatibility and hardcoded assumptions

[中文](../zh-CN/compatibility.md)

This project targets one device and one kernel baseline. It is not a generic MT6877 distribution. This page lists what is verified, what is device-specific or hardcoded, and what is a local workaround.

## Tested configuration

| Component | Tested value | Compatibility boundary |
|---|---|---|
| Device | Redmi Note 12 Pro 5G (`ruby`), DT model `MT6877V/TTZA` | Other models sharing MT6877 are not supported or tested |
| SoC | MediaTek MT6877V/TTZA (2x Cortex-A78 + 6x Cortex-A55) | Board DTS, clocks, regulators, thermal and GPU values are SoC/board-specific |
| Kernel | Linux 7.3.7 (`v7.3.7`) | Patches are generated against `v7.3.7`; other kernel versions require rebasing and re-testing |
| Bootloader | Stock LK with A/B slots | Boot image layout and LK adaptation assume this stock bootloader and stock boot image |
| Display panel | `m16_36_02_0b` DSI/DSC VDO panel, 60/120 Hz | Panel compatible string, timings, DSC and GPIOs are hardcoded for this panel |
| Touch | Goodix GT9916R on SPI3 (`spi0.0`, modalias `spi:gt9916`, driver `goodix-berlin-spi`) | Other touch controllers/GPIOs are not covered |
| PMIC / regulators | MediaTek MT6359P on pwrap (`10026000.pwrap:mt6359-pmic`) and MediaTek MT6315 on SPMI (`mt6315-regulator`, probed at `spmi-0` address `0-06`) | Different PMIC/SPMI wiring is not verified |
| Charger | MediaTek MT6360 (`i2c 0-0034`, compatible `mediatek,mt6360`), charge telemetry read-only | Charger writes, Type-C PD, OTG, LED and ADC paths are not enabled |
| Battery gauge | Texas Instruments BQ28Z610 (`i2c11`, address `0x55`, sysfs `bq28z610-0`); MT6359 gauge disabled | Different gauge wiring or calibration is not verified |
| GPU | ARM Mali-G68 MC4 (`13000000.gpu`, Panfrost) | MFG clocks/OPP and EEMGPU calibration are board-specific |
| Connectivity | MediaTek MT6635 / CONNAC2X SOC5_0 combo (chip ID `0x66358a11`) | Verified in a local private build only; the vendor connectivity G0 stack is not included in this public repository and matching firmware/NVRAM files are not included |
| Storage | Samsung KM8F9001JM-B813 UFS (`rev 0700`); tested on a 256 GB unit | Other UFS parts are not verified; partition layout, `nvdata` label/device path and rootfs placement are device-specific |
| Memory map | Device-specific reserved memory, CMA and ramoops regions | Changing RAM size or reserved-memory layout requires DTS changes and re-testing |
| Host / toolchain | WSL2 Ubuntu 26.04, aarch64-linux-gnu-gcc 15.2.0, dtc 1.7.2 | Other hosts/toolchains may work but are not verified |
| Userland | Ubuntu 26.04 + Plasma Mobile 6.6.5, Mesa Panfrost staging | Package list and build scripts assume this Ubuntu release and external Mesa/deb inputs |

The IDs above are observed on the single reference unit. Other units of the same model may use
different subsystem vendors; re-check the IDs from the device tree or `/sys` before applying DTS,
regulator, GPIO or firmware changes.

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
| Modern desktop kernel features | Implemented, module split | ZRAM (zstd), PSI, userfaultfd, nftables core, VETH and socket diagnostics built in; FUSE, bridge/VLAN, binfmt_misc, conntrack/NAT and legacy iptables filter tables are loadable modules because the LK kernel slot is fixed-size; install them under `/lib/modules/<release>` |
| Display pipeline | Implemented with panel-specific setup | DSI/DSC timings, 60/120 Hz modes, GCE stream-start sequencing and DISP power domain are board-specific |
| Rootfs user/network/locale | Hardcoded defaults | User `ruby` (UID 1000), `zh_CN.UTF-8`, tty1 autologin, USB NCM `usb0` static `192.168.7.2/24` (host side `192.168.7.1/24`), `nvdata` import and firmware path `/lib/firmware/mediatek/mt6895/` |
| Rootfs SSH access | Hardcoded defaults | OpenSSH on port 22 (`PermitRootLogin yes`, password auth); passwords are supplied at rootfs build time (`RUBY_USER_PASSWORD`, optional `RUBY_ROOT_PASSWORD`); `rubyssh.sh` defaults to `RUBY_HOST=192.168.7.2`, `RUBY_KEY=~/.ssh/ruby_key`, `RUBY_PASS` and probes port 2222 then 22 |
| Rootfs desktop workarounds | Local workarounds | EGL GL→ES fallback shim with `LD_PRELOAD`, lockscreen software rendering wrapper, patched `plasma-settings` deb and pinned Mesa staging; not upstream. Mixing in other Mesa/Qt staging can reintroduce white windows |
| Platform suspend | Not implemented | Sleep targets are masked; deep suspend is not supported and can leave a black screen |
| Early-boot fbcon/IOMMU race | Known issue, not fixed | Intermittent boot garble and/or USB not enumerating (D0); see [Known issues and boundaries](#known-issues-and-boundaries) |
| Audio / modem / camera | Not implemented | Out of scope for this stage |
| Upstream submission | Not started | Patches remain local development series |

## Known issues and boundaries

These behaviors were observed on the reference unit. "Verified" in the feature matrix means the
subsystem was exercised; it does not mean these issues are fixed.

### Boot screen colors (blue / green)

- `pack-boot.py`'s shim paints the LK framebuffer (`0x7cdfc000`, size `0x9f6e00`) solid blue
  (`0xff102030`) at entry and solid green (`0xff00a000`) after relocating the kernel.
- Normal sequence: **LK logo → blue → green → boot console (black)**. A short blue/green flash on
  every boot is expected, not a failure.
- **Stuck on blue**: the shim did not complete (relocation/copy/TOPRGU problem). **Stuck on green**:
  the kernel was entered but hung early before the display/console driver came up. `ruby` has no
  externally accessible UART; use the screen state plus `journalctl -b -1` / ramoops when available.
- The historical green flash / green boot segment (OVL0 `BGCLR_IN_SEL` leaving the background green)
  is fixed by `patches/base/0037-drm-mediatek-mt6877-force-OVL-background-to-ROI-color.patch`.
  The current series should not show a persistent green frame; seeing one means an old image or a
  missing patch.

### Intermittent boot garble and USB enumeration (D0 fbcon/IOMMU race)

- **Symptom**: occasionally at boot the display shows garble/artifacts and `usb0` does not enumerate
  for roughly 64 s, or the kernel logs an `mtk-iommu` fault but continues normally.
- **Cause seen**: fbcon takes over the framebuffer inside `mtk_drm_bind()` and commits while OVL0
  (`larb0` port 2) still points at the LK framebuffer; `mtk-iommu` raises a translation fault and
  vblank/flip_done times out (~64 s).
- **Status**: known, intermittent, not fixed. It is not tied to GPU OPP/voltage or thermal settings.
  Recover by rebooting or reflashing a known-good image; keep slot A stock. Capture
  `journalctl -b -1` after an event; the stock LK ramoops region is rewritten on each boot, so
  pstore may be empty. The fault can also be non-fatal (several log lines, boot continues).

### USB-triggered boot first-frame garble

- **Symptom**: after `poweroff` with USB still attached, VBUS wake (`androidboot.bootreason=usb`)
  may show a garbled first frame during the boot console; it usually clears by the lock screen.
- This is a separate boot/display path from cold boot, fastboot reboot and soft reboot; clean
  cold-boot runs do not cover it. Status: intermittent, not fixed. Record
  `androidboot.bootreason` when capturing it.

### White-screen hard hang (desktop userland)

- **Symptom**: observed once on Plasma Mobile after scrolling and dragging the brightness slider:
  the display became pure white while the system stayed alive over SSH; a reboot recovered it.
  Not reproduced in short retests; status open.
- The rootfs desktop workarounds (EGL GL→ES shim, software-rendered lock screen wrapper, patched
  `plasma-settings`, pinned Mesa staging) exist to avoid separate white-window / Qt EGL issues;
  mixing other Mesa/Qt staging can bring those back.

### Refresh-rate, DPMS and brightness boundaries

- 60 Hz and 120 Hz modes are supported; runtime switching uses DCS `0x2F` over the DSI VM command
  channel.
- After DPMS off/on (including wake), the mode falls back to the preferred 60 Hz; 120 Hz is not
  persisted across DPMS cycles.
- Brightness via DCS `0x51` works in prepare/disable and runtime updates, but issuing brightness
  DCS right after starting the video stream can garble the panel; the driver avoids DCS I/O in
  that window. Some desktop brightness widgets are userland issues, not kernel backlight failures.

### Platform suspend / resume

- Platform suspend and deep suspend are not implemented; sleep targets are masked in the rootfs.
  Forcing deep suspend can leave a black screen with no wake path; recover with a 10–15 s power
  press. Do not rely on automatic suspend (desktop power management should stay masked).

### Other intermittent events and device boundaries

- **GPU**: occasional `gpu sched timeout` / `AS_ACTIVE bit stuck` / reset loops have been observed;
  not fully root-caused. The GPU OPP has a fixed 700 mV floor at 950 MHz and boot-time EEMGPU
  calibration only (no continuous thermal/aging monitor).
- **UFS / boot slots**: occasional `saved_uic_err 0x2` / `No active UIC command` messages at boot
  (boot continues). UFS boot partitions are write-protected from Linux (`DATA PROTECT`), so boot
  images must be written with `fastboot`. A/B retry counters are consumed by failed boots,
  including silent hangs; reflash the matching `misc-slot-*` image after a failed experiment and
  keep slot A stock.
- **Debug access**: no external UART. Avoid reading `/sys/kernel/debug/clk/clk_summary` or
  `imp_iic_wrap_c` registers on the running reference unit; those accesses have caused a SEA panic.
  The reference cmdline uses `clk_ignore_unused`, `mtk_pmic_wrap.skip_init=1` and
  `fw_devlink=permissive` as bring-up workarounds (not upstreamable).
- **Connectivity (local private build only)**: matching firmware and NVRAM must be present before
  boot; `conninfra.cfg` and `regulatory.db` are in the initramfs; NVRAM can take up to about 120 s
  to become visible to the rootfs; occasional `ahb_apb_timeout` log lines are non-fatal. The public
  tree omits the G0 stack and the 10 dependent patches.
- **Public build configuration**: `tools/kernel/ruby.config` enables the MCUPM CPU DVFS
  options (`CONFIG_MTK_MBOX`, `CONFIG_MTK_TINYSYS_IPI`, `CONFIG_MTK_MCUPM`,
  `CONFIG_MTK_MCUPM_CPUFREQ`), aligned with the reference build, and the modern desktop
  features (ZRAM/zstd, PSI, userfaultfd, binfmt_misc, FUSE/bridge/VLAN,
  nftables/iptables/conntrack, socket diagnostics). The MCUPM firmware is loaded by the
  bootloader, so public builds include CPU frequency scaling and the CPU thermal cooling maps
  work. Because the LK kernel slot is fixed-size, the larger networking/filesystem helpers are
  built as loadable modules by `tools/kernel/build-modules.sh` and shipped in the CI artifact as
  `ruby-modules-<release>.tar.gz`; install them under `/lib/modules/$(uname -r)` to use FUSE,
  bridge/VLAN, binfmt_misc, iptables or nft ct/nat/masq. `MTK_COMBO*`, `MTK_BTIF` and
  `MTK_COMBO_BT` stay commented out in the fragment (default off): the vendor connectivity stack
  is not part of the public tree, and those switches only take effect if you add the stack
  externally and uncomment them. The public build also keeps the default AppArmor LSM and
  leaves `CONFIG_PANIC_ON_OOPS` and the lockup / hung-task detectors off, unlike the diagnostic
  reference build (`CONFIG_DEFAULT_SECURITY_DAC=y`, `CONFIG_PANIC_ON_OOPS=y`).

## Scripts and placeholders

- All script paths are generic placeholders (`/path/to/...`); set variables or edit paths for your host.
- Device serial defaults to `YOUR_DEVICE_SERIAL`; verify the real serial before flashing.
- Passwords are supplied through `RUBY_PASS`, `RUBY_USER_PASSWORD` and optionally `RUBY_ROOT_PASSWORD`; no default password is shipped.
- `tools/win/` scripts default to `C:\platform-tools\fastboot.exe`; adjust if fastboot is installed elsewhere.
- `tools/rootfs/build-rootfs.sh` defaults to the Ubuntu `resolute` suite and the USTC mirror; change `SUITE`/`MIRROR` for another environment. The `/etc/fstab` root entry defaults to `LABEL=ruby-rootfs`; pass `ROOT_PARTUUID` to write a `PARTUUID=` entry instead. `KMOD_STAGE` may point to the `build-modules.sh` `OUT` root or its `OUT/lib/modules` directory.
- `tools/rootfs/verify-rootfs.sh <root>` checks the userspace/rootfs invariants (pass `EXPECT_PARTUUID` when using a PARTUUID fstab entry); `tools/rootfs/build-manifest.sh <root> [out]` runs the verifier and writes a deterministic manifest (relative paths and hashes only); `build-rootfs.sh` invokes it automatically.
- `tools/ci/rootfs-lint.sh` is the static gate (shell syntax, shellcheck, LF line endings, executable bits, privacy scan); `tools/ci/privacy-scan.sh` prints only `file:line` and a rule id, never the matched text.
- `tools/kernel/build-modules.sh` reads `SRC` (patched Linux source tree), `B` (kernel build directory) and optional `OUT` (staging directory, default `$B/kmod-stage`); it stages `OUT/lib/modules/<release>` for installation into the rootfs.
- Firmware, NVRAM, Mesa staging tarball and patched `plasma-settings` deb are external inputs and are not included in this repository.

## Firmware, NVRAM and license boundary

- This repository does not contain binary Wi-Fi/Bluetooth firmware, MCUPM firmware, NVRAM calibration files or other proprietary blobs. Only source code, patches, scripts and text documentation are tracked.
- Firmware names and paths in scripts/docs (for example `/lib/firmware/mediatek/mt6895/`, `WIFI`, `WIFI_CUSTOM`, `BT_Addr`, `conninfra.cfg`) are references only. `tools/rootfs/build-rootfs.sh` copies firmware/NVRAM from the external `FIRMWARE_DIR`/`NVRAM_DIR` directories you provide; `ruby-nvram-import.sh` reads the device's own `nvdata` partition. `BT_Addr` is only an optional path for an out-of-tree Bluetooth driver; the public kernel does not include the vendor wireless stack by default.
- `overlay/etc/modules-load.d/fuse.conf` loads the `fuse` module at boot; it takes effect only when the kernel module tree is installed (`KMOD_STAGE`) or `CONFIG_FUSE_FS=y` is built in.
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
