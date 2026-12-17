# Tools

[中文](../zh-CN/tools.md)

## Layout

| Path | Purpose |
|---|---|
| `tools/kernel/` | `ruby.config` fragment, DTS fragments, `safety-paths.txt`, gate-A scripts, minimal init source |
| `tools/rootfs/` | Ubuntu 26.04 + Plasma Mobile rootfs build, overlay, wrappers, EGL shim |
| `tools/wsl/` | Curated host-side build, pack, patch-apply and verification scripts |
| `tools/win/` | PowerShell helpers for serial-checked flashing and reverting to Android |

## Curated `tools/wsl/` scripts

The public repository keeps the scripts needed to reproduce the main flow. The large set of one-off probing and debugging scripts used during bring-up is not included.

- Base setup and build: `p0-clone.sh`, `p0-tools*.sh`, `p0-build.sh`, `p0-fragment.sh`, `p0-verify-dts.sh`, `p0-dts-smoke.sh`.
- Boot image packing: `dtbo-wrap.sh`, `pack-boot.py`, `pack-boot-zopfli.py`, `dtb-section-analyze.py`.
- Device access and helpers: `rubyssh.sh`, `wait-device.sh`, `ruby-reboot-toprgu.sh`, `dev-push-boot.sh`, `reg-dump.sh`, `devmem.c`, `regdump.c`.
- L1–L3 bring-up: `l1-*.sh`, `l1-*.py`, `l3-build-ufs.sh`, `l3_5-*.sh`.
- L8–L9: `l8-build-*.sh`, `l8-gate-a.sh`, `l8-s5-*.sh`, `l9-build-*.sh`.
- L11–L12 rootfs and keys: `l11-*.sh`, `l12-*.sh`, `l12-*.py`.
- L13 platform work: `l13-*-apply.py`, `l13-*-verify.sh`, `l13-*-stress.sh`, `l13-vblank-rate.py`, `l13-jank2-monitor.c`.
- Reference analysis/forensics: `l13-monitor*.c/py`, `l13-scene-analyze.py`, `l13-jank2-*.py`, `l13-touchlog.py`, `l8-freeze-*.sh`, `l8-s4-capture.sh`, `l8-s5-probe.sh`, `l7-touch-verify2.sh`, `l7-touch-caps.sh`, `l7-dpms-idle-test.sh`, `l7-glmark-gpu.sh`, `l6-chgstat.c`, `l6-lvts-dump.c`, `l3_5-inspect-pinctrl.sh`, `l4-2-stability.sh`.
- Mesa/glmark: `s8-mesa-*.sh`, `s8-mesa-lock.env`, `s8-glmark-wayland.sh`, `l7-glmark-wayland-new.sh`.

Paths inside the scripts are generic placeholders (`/path/to/...`). Set the corresponding variables or edit the paths before use. Passwords must be supplied through environment variables (`RUBY_PASS`, `RUBY_USER_PASSWORD`).

## Device helpers

`tools/win/flash.ps1`, `check-usb.ps1` and `revert-android.ps1` accept a serial parameter whose default is `YOUR_DEVICE_SERIAL`; replace it with the target device serial and verify it before flashing. The USB NCM debug address `192.168.7.2/24` is used by the rootfs overlay and `rubyssh.sh`.
