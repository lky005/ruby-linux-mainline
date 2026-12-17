# 工具

[English](../en/tools.md)

## 目录

| 路径 | 用途 |
|---|---|
| `tools/kernel/` | `ruby.config` 片段、DTS 片段、`safety-paths.txt`、gate-A 脚本、极简 init 源码 |
| `tools/rootfs/` | Ubuntu 26.04 + Plasma Mobile rootfs 构建、overlay、wrapper、EGL shim |
| `tools/wsl/` | 精选的主机侧构建、打包、打补丁与验证脚本 |
| `tools/win/` | 带序列号校验的 fastboot 刷机与回退 Android PowerShell 脚本 |

## 精选的 `tools/wsl/` 脚本

公开仓库保留复现主流程所需的脚本；bring-up 期间大量一次性的探测与调试脚本未纳入。

- 基础环境与构建：`p0-clone.sh`、`p0-tools*.sh`、`p0-build.sh`、`p0-fragment.sh`、`p0-verify-dts.sh`、`p0-dts-smoke.sh`。
- boot 镜像打包：`dtbo-wrap.sh`、`pack-boot.py`、`pack-boot-zopfli.py`、`dtb-section-analyze.py`。
- 设备访问与辅助：`rubyssh.sh`、`wait-device.sh`、`ruby-reboot-toprgu.sh`、`dev-push-boot.sh`、`reg-dump.sh`、`devmem.c`、`regdump.c`。
- L1–L3 bring-up：`l1-*.sh`、`l1-*.py`、`l3-build-ufs.sh`、`l3_5-*.sh`。
- L8–L9：`l8-build-*.sh`、`l8-gate-a.sh`、`l8-s5-*.sh`、`l9-build-*.sh`。
- L11–L12 rootfs 与按键：`l11-*.sh`、`l12-*.sh`、`l12-*.py`。
- L13 平台工作：`l13-*-apply.py`、`l13-*-verify.sh`、`l13-*-stress.sh`、`l13-vblank-rate.py`、`l13-jank2-monitor.c`。
- 参考分析/取证脚本：`l13-monitor*.c/py`、`l13-scene-analyze.py`、`l13-jank2-*.py`、`l13-touchlog.py`、`l8-freeze-*.sh`、`l8-s4-capture.sh`、`l8-s5-probe.sh`、`l7-touch-verify2.sh`、`l7-touch-caps.sh`、`l7-dpms-idle-test.sh`、`l7-glmark-gpu.sh`、`l6-chgstat.c`、`l6-lvts-dump.c`、`l3_5-inspect-pinctrl.sh`、`l4-2-stability.sh`。
- Mesa/glmark：`s8-mesa-*.sh`、`s8-mesa-lock.env`、`s8-glmark-wayland.sh`、`l7-glmark-wayland-new.sh`。

脚本内路径已改为通用占位符（`/path/to/...`），使用前请按环境设置变量或修改路径。密码需通过环境变量提供（`RUBY_PASS`、`RUBY_USER_PASSWORD`）。

## 设备辅助

`tools/win/flash.ps1`、`check-usb.ps1`、`revert-android.ps1` 接受序列号参数，默认值为 `YOUR_DEVICE_SERIAL`；刷机前请替换为目标设备序列号并核对。rootfs overlay 与 `rubyssh.sh` 使用 USB NCM 调试地址 `192.168.7.2/24`。
