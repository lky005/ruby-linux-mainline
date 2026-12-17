# Overview

[中文](../zh-CN/overview.md)

## Target and baseline

- Device: Redmi Note 12 Pro 5G (`ruby`), DT model `MT6877V/TTZA`
- SoC: MediaTek MT6877V/TTZA (2x Cortex-A78 + 6x Cortex-A55), ARM Mali-G68 MC4
- Kernel baseline: Linux 7.3.7 (`v7.3.7`)
- Reference components: MT6359P + MT6315 PMICs, MT6360 charger, TI BQ28Z610 gauge, Goodix GT9916R touch, `m16_36_02_0b` panel, Samsung KM8F9001JM-B813 UFS, MT6635 combo (local private build only)

The project builds a standalone mainline device tree and drives the hardware through standard kernel subsystems. It does not rely on runtime modification of the stock DTBO. Actual component IDs and compatibility boundaries are listed in [compatibility.md](compatibility.md).

## Boot chain

The LK bootloader on this device imposes hard constraints on the boot image:

- the ramdisk slot must be non-empty;
- the kernel slot is a fixed-size gzip stream matching the stock kernel slot;
- the payload must start with a valid arm64 Image header and preserve the FDT pointer in `x0`;
- the device tree is supplied as a standalone DTB / DTBO wrapper.

The `pack-boot.py` and `dtbo-wrap.sh` tools implement this adaptation layer. The device tree files in `tools/kernel/dts/` provide the mainline DTS, the display include, and the LK adaptation include.

The `pack-boot.py` shim paints the LK framebuffer blue then green as boot-stage markers before the kernel console starts; this is expected. A stuck blue/green screen indicates a boot failure. See [compatibility.md](compatibility.md#known-issues-and-boundaries) for the boot-screen and display issue details.

## Kernel organization

- `patches/` contains topic-based patch series against Linux 7.3.7.
- `tools/kernel/ruby.config` is the configuration fragment merged on top of the arm64 defconfig.
- `tools/kernel/build-modules.sh` builds the loadable modules required by `ruby.config` and stages `/lib/modules/<release>` (modules.builtin, modules.order and depmod output).
- `tools/kernel/safety-paths.txt` lists power, regulator, thermal and similar paths that require explicit review.
- `tools/rootfs/` builds the Ubuntu 26.04 + Plasma Mobile rootfs and provides the overlay, wrappers and EGL shim.
- `tools/wsl/` contains curated build, pack, patch-apply and verification scripts.

## Subsystems

The bring-up covers UFS and PMIC integration, DSI/DSC display with GCE and display IOMMU, Panfrost GPU with clock and voltage scaling, touch and keys, Wi-Fi/Bluetooth, charger and battery gauge, LVTS thermal management, and MCUPM-managed CPU DVFS. The kernel config also enables modern desktop features (ZRAM/zstd, PSI, userfaultfd, binfmt_misc, FUSE/bridge/VLAN, nftables/iptables/conntrack, socket diagnostics). See [features.md](features.md) for the verified matrix.

## Scope and boundaries

- The work is device-specific and tested on one reference unit; actual component IDs are listed in [compatibility.md](compatibility.md).
- Known open issues (occasional boot garble/USB non-enumeration, USB-triggered first-frame garble, rare white-screen hang, boot-screen markers) are documented in [compatibility.md](compatibility.md#known-issues-and-boundaries).
- Platform suspend/deep suspend is not enabled.
- Default SSH path is the USB NCM `usb0` static link (`192.168.7.2/24`; host `192.168.7.1/24`); see [build-and-flash.md](build-and-flash.md#device-access-and-ssh).
- Audio, modem and camera are not covered.
- Patches have not been submitted upstream; they remain development series.
