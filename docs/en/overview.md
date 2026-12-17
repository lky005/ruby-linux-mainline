# Overview

[中文](../zh-CN/overview.md)

## Target and baseline

- Device: Redmi Note 12 Pro 5G (`ruby`)
- SoC: MediaTek MT6877 (2x Cortex-A78 + 6x Cortex-A55, Mali-G68 MC4)
- Kernel baseline: Linux 7.3.7 (`v7.3.7`)
- PMIC: MT6359P; charger: MT6360; battery gauge: TI BQ28Z610; connectivity: MT6635 combo

The project builds a standalone mainline device tree and drives the hardware through standard kernel subsystems. It does not rely on runtime modification of the stock DTBO.

## Boot chain

The LK bootloader on this device imposes hard constraints on the boot image:

- the ramdisk slot must be non-empty;
- the kernel slot is a fixed-size gzip stream matching the stock kernel slot;
- the payload must start with a valid arm64 Image header and preserve the FDT pointer in `x0`;
- the device tree is supplied as a standalone DTB / DTBO wrapper.

The `pack-boot.py` and `dtbo-wrap.sh` tools implement this adaptation layer. The device tree files in `tools/kernel/dts/` provide the mainline DTS, the display include, and the LK adaptation include.

## Kernel organization

- `patches/` contains topic-based patch series against Linux 7.3.7.
- `tools/kernel/ruby.config` is the configuration fragment merged on top of the arm64 defconfig.
- `tools/kernel/safety-paths.txt` lists power, regulator, thermal and similar paths that require explicit review.
- `tools/rootfs/` builds the Ubuntu 26.04 + Plasma Mobile rootfs and provides the overlay, wrappers and EGL shim.
- `tools/wsl/` contains curated build, pack, patch-apply and verification scripts.

## Subsystems

The bring-up covers UFS and PMIC integration, DSI/DSC display with GCE and display IOMMU, Panfrost GPU with clock and voltage scaling, touch and keys, Wi-Fi/Bluetooth, charger and battery gauge, LVTS thermal management, and MCUPM-managed CPU DVFS. See [features.md](features.md) for the verified matrix.

## Scope and boundaries

- The work is device-specific and tested on one reference unit.
- Platform suspend/deep suspend is not enabled.
- Audio, modem and camera are not covered.
- Patches have not been submitted upstream; they remain development series.
