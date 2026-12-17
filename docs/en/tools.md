# Tools

[中文](../zh-CN/tools.md)

## Layout

| Path | Purpose |
|---|---|
| `tools/kernel/` | `ruby.config` fragment, loadable module build/stage script (`build-modules.sh`), DTS fragments, `safety-paths.txt`, gate-A scripts, minimal init source |
| `tools/rootfs/` | Ubuntu 26.04 + Plasma Mobile rootfs build, overlay, wrappers, EGL shim, `verify-rootfs.sh` and `build-manifest.sh` |
| `tools/ci/` | rootfs static gate (`rootfs-lint.sh`) and privacy scan (`privacy-scan.sh`) |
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

`tools/win/flash.ps1`, `check-usb.ps1` and `revert-android.ps1` accept a serial parameter whose
default is `YOUR_DEVICE_SERIAL`; replace it with the target device serial and verify it before
flashing. The helper scripts expect the stock boot image and matching `misc-slot-*` image under
the paths configured at the top of each script.

Default device access (also summarized in [build-and-flash.md](build-and-flash.md#device-access-and-ssh)):

- **USB NCM link**: device `usb0` static `192.168.7.2/24` (NetworkManager leaves `usb0` unmanaged);
  host USB NCM adapter static `192.168.7.1/24`. SSH uses this link, not Wi-Fi.
- **`rubyssh.sh` defaults**: `RUBY_HOST=192.168.7.2`, `RUBY_KEY=~/.ssh/ruby_key`, `RUBY_PASS`
  (password fallback; no default shipped). Auth tries key then password; port is auto-probed
  `2222` then `22`, `-r` forces 2222 and `-i` forces 22. The rootfs OpenSSH listens on 22 in the
  public build; the initramfs dropbear listens on 22 with password-only auth.
- **`dev-push-boot.sh`**: defaults to port `2222`, `root@192.168.7.2`; pass the port explicitly
  (`22`) when the rootfs OpenSSH is listening there.
