# Safety and scope

[中文](../zh-CN/safety.md)

## Scope

This repository is an experimental mainline bring-up for a specific Redmi Note 12 Pro 5G hardware variant. It is not an official distribution and is not affiliated with Xiaomi or MediaTek. No warranty is provided.

## Power and hardware red lines

Do not add or run code that:

- writes PMIC voltages or regulator settings outside the reviewed patch series;
- configures or writes the charger IC or Type-C PD state;
- writes efuse data;
- changes thermal thresholds or hardware protection settings without explicit review;
- enables DVFS/OPP voltage scaling without a reviewed safety note.

The patch series in this repository include reviewed changes in these areas and carry their own `Signed-off-by` and safety review notes. Do not apply them blindly to a different device or hardware revision.

## Flashing precautions

- Back up `boot_a`, `boot_b` and `misc` before the first flash and keep a stock boot image available.
- Verify the device serial with `fastboot devices`; an empty command output is not proof of success.
- Keep slot A on the stock image so the bootloader can fall back.
- Use the correct slot and `misc` image; avoid repeated failed boots that exhaust the bootloader retry counter.
- Keep the device on a stable USB connection and battery above 50%.
- If a test hangs, recover with the documented power-button/fastboot procedure before flashing a known-good image.

## Environment notes

- `tools/wsl/` scripts expect a Linux/WSL host and generic placeholder paths; set variables or edit paths before use.
- Firmware, NVRAM and device-specific calibration data are not included in this repository.
- Kernel patch series are development snapshots and have not been submitted upstream.
