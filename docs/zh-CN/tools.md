# 工具

[English](../en/tools.md)

## 目录

| 路径 | 用途 |
|---|---|
| `tools/kernel/` | `ruby.config` 片段、可加载模块构建/暂存脚本（`build-modules.sh`）、DTS 片段、`safety-paths.txt`、gate-A 脚本、极简 init 源码 |
| `tools/rootfs/` | Ubuntu 26.04 + Plasma Mobile rootfs 构建、overlay、wrapper、EGL shim、`verify-rootfs.sh` 与 `build-manifest.sh` |
| `tools/ci/` | rootfs 静态门控（`rootfs-lint.sh`）与隐私扫描（`privacy-scan.sh`） |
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

`tools/win/flash.ps1`、`check-usb.ps1`、`revert-android.ps1` 接受序列号参数，默认值为
`YOUR_DEVICE_SERIAL`；刷机前请替换为目标设备序列号并核对。这些脚本假定原厂 boot 镜像与对应
`misc-slot-*` 镜像放在脚本顶部配置的路径下。

默认设备访问方式（另见 [build-and-flash.md](build-and-flash.md#设备访问与-ssh)）：

- **USB NCM 链路**：设备侧 `usb0` 静态 `192.168.7.2/24`（NetworkManager 将 `usb0` 设为
  unmanaged）；主机侧 USB NCM 网卡静态 `192.168.7.1/24`。SSH 走该链路，不走 Wi-Fi。
- **`rubyssh.sh` 默认值**：`RUBY_HOST=192.168.7.2`、密钥 `RUBY_KEY=~/.ssh/ruby_key`、密码
  `RUBY_PASS`（密码回退；仓库不含默认密码）。认证先试密钥再试密码；端口自动探测 `2222` 后
  回落 `22`，`-r` 强制 2222，`-i` 强制 22。公开构建的 rootfs OpenSSH 监听 22 端口；initramfs
  的 dropbear 监听 22 端口，仅接受密码认证。
- **`dev-push-boot.sh`**：默认端口 `2222`、`root@192.168.7.2`；rootfs OpenSSH 监听 22 时请显式
  传入端口 `22`。
