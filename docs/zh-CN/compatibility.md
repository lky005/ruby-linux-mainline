# 兼容性与写死假设

[English](../en/compatibility.md)

本项目只面向一台设备和一条内核基线，不是通用 MT6877 发行版。本页说明已验证范围、哪些是设备相关/写死项、以及哪些是本地 workaround。

## 已验证配置

| 组件 | 已验证值 | 兼容性边界 |
|---|---|---|
| 设备 | Redmi Note 12 Pro 5G（`ruby`） | 其他同 SoC 机型不支持、未验证 |
| SoC | 联发科 MT6877（2×A78 + 6×A55，Mali-G68 MC4） | 板级 DTS、时钟、regulator、温控与 GPU 参数均与 SoC/板级绑定 |
| 内核 | Linux 7.3.7（`v7.3.7`） | 补丁基于 `v7.3.7` 生成，其他内核版本需要 rebase 并重新验证 |
| 引导 | 原厂 LK + A/B 槽 | boot 镜像布局与 LK 适配假设使用该原厂引导和原厂 boot 镜像 |
| 显示面板 | `m16_36_02_0b` DSI/DSC VDO 面板，60/120Hz | 面板 compatible、时序、DSC 与 GPIO 均按该面板写死 |
| 触摸 | SPI3 上的 Goodix GT9916R | 其他触摸控制器/GPIO 未覆盖 |
| PMIC / 充电 / 电量计 | MT6359P、MT6360（充电只读）、i2c11 上的 TI BQ28Z610 | 不同 PMIC、充电或电量计接线未验证 |
| 连通 | MT6635 combo（Wi-Fi + 蓝牙） | 仅在本地私有构建中验证；公开仓未纳入原厂 connectivity G0 栈，仓库也不包含匹配的固件/NVRAM 文件 |
| 存储 | UFS，在 256GB 版本上验证 | 分区布局、`nvdata` label/设备路径与 rootfs 写入位置为设备相关 |
| 内存布局 | 设备相关的 reserved-memory、CMA 与 ramoops 区域 | 更换 RAM 容量或保留内存布局需修改 DTS 并重新验证 |
| 主机 / 工具链 | WSL2 Ubuntu 26.04、aarch64-linux-gnu-gcc 15.2.0、dtc 1.7.2 | 其他主机/工具链可能可用但未验证 |
| 用户态 | Ubuntu 26.04 + Plasma Mobile 6.6.5、Mesa Panfrost staging | 包清单与构建脚本假设该 Ubuntu 版本以及外部 Mesa/deb 输入 |

## 已实现、写死项与 workaround

| 项 | 状态 | 说明 |
|---|---|---|
| 内核驱动与 binding | 已在补丁系列实现 | 主线风格补丁，尚未提交上游 |
| 板级 DTS 与设备树片段 | 已实现，设备相关 | 寄存器基址、GPIO、IRQ、时钟、供电、OPP 与温控值均按 `ruby` 写死 |
| LK 启动适配 | 已实现，本地专用 | `dtbo-wrap.sh`、`pack-boot.py`、`mt6877-xiaomi-ruby-lk-adapt.dtsi` 实现原厂 LK 约束（固定长度 gzip kernel 槽、arm64 shim、非空 ramdisk 槽、DTBO 容器）；不可上游 |
| 原厂 connectivity G0 栈 | 公开仓未纳入 | 原厂 CONNAC2X SOC5_0 Wi-Fi/蓝牙栈包含限制性/无授权文件，因此未纳入公开仓；依赖它的 10 个补丁也从 `patches/` 剔除。Wi-Fi/蓝牙状态仅指本地私有构建验证 |
| GPU OPP / EEMGPU | 已实现，策略固定 | 启动时做一次 EEMGPU 校准；950MHz 有写死的 700mV 下限；未实现连续温度/老化监测 |
| 温控策略 | 已实现，阈值固定 | 75°C passive trip + 10°C 迟滞、113.5°C critical trip、117°C LVTS 硬件保护 |
| CPU 调频 | 已通过 MCUPM 实现 | 小核 500–2000MHz、大核 650–2600MHz；capacity-dmips 值写死 |
| 显示管线 | 已实现，面板相关 | DSI/DSC 时序、60/120Hz 模式、GCE 流启动顺序与 DISP 电源域均为板级专用 |
| rootfs 用户/网络/locale | 写死默认值 | 用户 `ruby`（UID 1000）、`zh_CN.UTF-8`、tty1 自动登录、USB NCM `192.168.7.2/24`、`nvdata` 导入与固件路径 `/lib/firmware/mediatek/mt6895/` |
| rootfs 桌面 workaround | 本地 workaround | EGL GL→ES fallback shim（`LD_PRELOAD`）、锁屏软件渲染 wrapper、patched `plasma-settings` deb、固定 Mesa staging；非上游方案 |
| 平台 suspend | 未实现 | sleep target 已 mask，不支持 deep suspend |
| 启动早期 fbcon/IOMMU 竞态 | 已知问题，未修复 | 启动期偶发显示/IOMMU 竞态；请保留可恢复镜像 |
| 音频 / Modem / 相机 | 未实现 | 本阶段不在范围内 |
| 上游提交 | 未开始 | 补丁仍为本地开发系列 |

## 脚本与占位符

- 脚本内路径均为通用占位符（`/path/to/...`），使用前按环境设置变量或修改路径。
- 设备序列号默认为 `YOUR_DEVICE_SERIAL`，刷机前务必核对真实序列号。
- 密码通过环境变量提供：`RUBY_PASS`、`RUBY_USER_PASSWORD`，可选 `RUBY_ROOT_PASSWORD`；仓库不含默认密码。
- `tools/win/` 脚本默认使用 `C:\platform-tools\fastboot.exe`，如安装位置不同请调整。
- `tools/rootfs/build-rootfs.sh` 默认使用 Ubuntu `resolute` suite 与 USTC 镜像源；其他环境请修改 `SUITE`/`MIRROR`。
- 固件、NVRAM、Mesa staging 压缩包与 patched `plasma-settings` deb 均为外部输入，不在仓库中。

## 固件、NVRAM 与许可证边界

- 本仓库不包含 Wi-Fi/蓝牙二进制固件、MCUPM 固件、NVRAM 校准文件或其他私有 blob；只跟踪源码、补丁、脚本和文本文档。
- 脚本/文档中的固件名称与路径（例如 `/lib/firmware/mediatek/mt6895/`、`WIFI`、`WIFI_CUSTOM`、`conninfra.cfg`）只是引用。`tools/rootfs/build-rootfs.sh` 从你提供的外部 `FIRMWARE_DIR`/`NVRAM_DIR` 复制固件与 NVRAM；`ruby-nvram-import.sh` 读取设备自身的 `nvdata` 分区。
- 本仓库的 `GPL-2.0-only` 只适用于项目自身源码与补丁。厂商固件、NVRAM/校准数据和原厂固件镜像受各自厂商/许可证条款约束，GPL-2.0 不会授予其再分发权。请从自己的设备或授权来源获取，未经许可不要再分发。
- 原厂 connectivity G0 栈未纳入本公开仓库：其中部分文件带有严格限制或无授权声明（例如 MediaTek “strictly prohibited except in accordance with a Software License Agreement” 条款、`tkip_mic.c` 中的 Inprocomm 限制条款，以及无授权声明的 CODA 自动生成头文件）。依赖该栈的 10 个补丁也已剔除；Wi-Fi/蓝牙仅在本地私有构建中验证。

## 第三方软件与补丁

- 仓库不包含 Mesa 源码或二进制、Mesa staging 压缩包、`plasma-settings` `.deb`、Ubuntu rootfs 镜像或其他第三方二进制文件。脚本在构建时从上游源码和 Ubuntu 软件源获取；`MESA_TAR` 与 `PS_FIX_DEB` 是用户提供的外部输入。
- `patches/` 中的源码补丁包含针对第三方项目的 diff（`s8-mesa/` 修改 Mesa `meson.build`，`l11/` 修改 KDE `plasma-settings`）。这些上游项目保留各自许可证（Mesa 为 MIT；KDE 包按其上游许可证，具体见包内 copyright 文件），本仓库的 `GPL-2.0-only` 不会重新许可第三方代码。
- 本仓库中的 EGL GL→ES fallback shim、rootfs overlay、wrapper 与脚本为项目自写源码/配置文件；带独立 SPDX 头的文件遵循其自身声明。
- 如果后续分发构建出的 rootfs 镜像或重打包的 deb，需要自行遵守其中各组件的许可证要求（许可证声明、GPL/LGPL 组件的源码提供、Mesa 的 MIT 声明等）。本说明不构成法律意见。

## 适配其他设备/版本前

1. 确认 SoC、PMIC、充电、电量计、面板、触摸控制器、连通 combo 与存储布局一致。
2. 确认引导约束，并保留原厂 boot 镜像用于恢复。
3. 核对 DTS 中的内存布局、reserved-memory、CMA 与 ramoops 地址。
4. 核对面板时序、GPIO、IRQ、时钟、regulator 供电、OPP 与温控 trip。
5. 提供匹配的固件/NVRAM，并调整 rootfs 用户/网络/固件路径。
6. 重新执行校验（checkpatch、dt-validate、gate-A、实机功能检查），并在写入电源/温控改动前做安全评审。
