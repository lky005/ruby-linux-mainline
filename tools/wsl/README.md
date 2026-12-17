# tools/wsl

Curated host-side scripts for building, packing, applying patches and verifying the ruby bring-up. One-off probing/debugging scripts from the development tree are intentionally omitted from this public repository.

## Included groups

- Base setup and build: `p0-clone.sh`, `p0-tools*.sh`, `p0-build.sh`, `p0-fragment.sh`, `p0-verify-dts.sh`, `p0-dts-smoke.sh`.
- Boot image packing: `dtbo-wrap.sh`, `pack-boot.py`, `pack-boot-zopfli.py`, `dtb-section-analyze.py`.
- Device helpers: `rubyssh.sh`, `wait-device.sh`, `ruby-reboot-toprgu.sh`, `dev-push-boot.sh`, `reg-dump.sh`, `devmem.c`, `regdump.c`.
- L1–L3: `l1-*`, `l3-*`, `l3_5-*`.
- L8–L9: `l8-build-*`, `l8-gate-a.sh`, `l8-s5-*`, `l9-build-*`.
- L11–L12: `l11-*`, `l12-*`.
- L13: `l13-*-apply.py`, `l13-*-verify.sh`, `l13-*-stress.sh`, `l13-vblank-rate.py`, `l13-jank2-monitor.c`, `l13-mem-bw.sh`.
- Reference analysis/forensics: `l13-monitor.c`, `l13-monitor-analyze.py`, `l13-monitor-window.py`, `l13-scene-analyze.py`, `l13-jank2-analyze-kwin.py`, `l13-jank2-cadence.py`, `l13-jank2-showfps-shot.sh`, `l13-touchlog.py`, `l8-freeze-*.sh`, `l8-s4-capture.sh`, `l8-s5-probe.sh`, `l7-touch-verify2.sh`, `l7-touch-caps.sh`, `l7-dpms-idle-test.sh`, `l7-glmark-gpu.sh`, `l6-chgstat.c`, `l6-lvts-dump.c`, `l3_5-inspect-pinctrl.sh`, `l4-2-stability.sh`.
- Mesa/glmark: `s8-mesa-*`, `s8-glmark-wayland.sh`, `l7-glmark-wayland-new.sh`.

## Notes

- Paths inside the scripts use generic placeholders (`/path/to/...`). Adjust them or set the corresponding variables for your host.
- Password-based SSH/rootfs scripts require environment variables: `RUBY_PASS`, `RUBY_USER_PASSWORD` (and optionally `RUBY_ROOT_PASSWORD`).
- Device serial defaults are `YOUR_DEVICE_SERIAL`; replace them with the target device serial and verify before flashing.
- See [docs/en/tools.md](../../docs/en/tools.md) and [docs/zh-CN/tools.md](../../docs/zh-CN/tools.md).
