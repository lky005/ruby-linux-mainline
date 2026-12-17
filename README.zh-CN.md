# ruby-linux

Redmi Note 12 Pro 5G（`ruby`，联发科 MT6877）在 Linux 7.3.7 上的主线内核适配。

本仓库包含内核补丁系列、设备树与配置片段、构建/rootfs 工具，以及已验证的精炼文档。目标是使用独立设备树和主线风格子系统驱动，而不是在运行时修改原厂 DTBO。

[English](README.md)

## 状态

在单台参考设备、Linux 7.3.7 基线上已验证。兼容性边界与写死假设见 [docs/zh-CN/compatibility.md](docs/zh-CN/compatibility.md)。

| 模块 | 状态 | 说明 |
|---|---|---|
| 启动与 initramfs | 已验证 | 独立主线 DTB + LK 适配层；systemd rootfs 启动 |
| UFS 与 PMIC | 已验证 | UFS host/PHY、pwrap、MT6359 MFD 与 regulator、runtime PM |
| 显示 | 已验证 | DSI/DSC 面板 60/120Hz、GCE、背光、显示 IOMMU/SMI、DISP 电源域 |
| GPU | 已验证 | Panfrost Mali-G68、MFG PLL/时钟、devfreq 385/670/890/950MHz、GPU OPP 电压与逐设备 EEMGPU 校准 |
| 输入 | 已验证 | Goodix GT9916R 触摸、音量键、电源键 |
| 连通 | 仅本地私有构建验证 | Wi-Fi 2.4/5GHz（单 STA、CN 规则域）与蓝牙 HCI 仅在本地私有构建中验证；公开仓未纳入原厂 connectivity G0 栈（见 [compatibility.md](docs/zh-CN/compatibility.md)） |
| 电源与电池 | 已验证 | MT6360 充电（只读）、TI BQ28Z610 电量计与温度 |
| 温控 | 已验证 | LVTS 热区与硬件保护、CPU/GPU passive trip 与 cooling map |
| CPU 调频 | 已验证 | MCUPM 托管大小核 DVFS、schedutil、capacity-dmips |
| 用户态 | 已验证 | Ubuntu 26.04 + Plasma Mobile 6.6.5、Mesa Panfrost、KWin GPU 渲染 |
| 平台 suspend | 未启用 | sleep target 已 mask，需单独验证 |
| 音频、Modem、相机 | 未覆盖 | 本阶段不在范围内 |
| 上游提交 | 未开始 | 补丁仅在本地，尚未发送上游 |

## 目录结构

| 路径 | 内容 |
|---|---|
| `patches/` | 按主题分组的内核补丁系列，基线 Linux 7.3.7；按 `patches/series.order` 顺序应用 |
| `tools/kernel/` | 配置片段、设备树片段、安全路径清单、门禁脚本 |
| `tools/rootfs/` | rootfs 构建脚本、overlay、EGL shim、包清单 |
| `tools/wsl/` | 精选构建、打包、应用补丁与验证脚本 |
| `tools/win/` | fastboot 刷机与回退 Android 脚本 |
| `docs/` | 精炼双语文档（`en/` 与 `zh-CN/`） |
| `.github/workflows/` | CI：`ubuntu-26.04`（x64 交叉）构建内核，`ubuntu-26.04-arm` 原生构建 Mesa |
| `LICENSE` | GPL-2.0-only |

## 构建与刷机

见 [docs/zh-CN/build-and-flash.md](docs/zh-CN/build-and-flash.md)。这是面向特定设备的 bring-up 仓库，写入设备前请先读 [docs/zh-CN/safety.md](docs/zh-CN/safety.md)。刷机前备份原厂分区并核对设备序列号。

## 文档

- 中文：[docs/zh-CN/overview.md](docs/zh-CN/overview.md)、[compatibility.md](docs/zh-CN/compatibility.md)、[features.md](docs/zh-CN/features.md)、[build-and-flash.md](docs/zh-CN/build-and-flash.md)、[patches.md](docs/zh-CN/patches.md)、[tools.md](docs/zh-CN/tools.md)、[safety.md](docs/zh-CN/safety.md)
- English: [docs/en/overview.md](docs/en/overview.md), [compatibility.md](docs/en/compatibility.md), [features.md](docs/en/features.md), [build-and-flash.md](docs/en/build-and-flash.md), [patches.md](docs/en/patches.md), [tools.md](docs/en/tools.md), [safety.md](docs/en/safety.md)
- 索引：[docs/README.md](docs/README.md)

## 安全与范围

这是面向单一设备家族的实验性 bring-up 项目，与小米、联发科无关，不提供任何担保。不要盲目应用补丁或脚本：确认硬件版本、保留原厂 boot 镜像以便恢复，并且不要在未经明确安全评审的情况下写 PMIC 电压、充电配置、Type-C PD 状态、efuse 或温控阈值。详见 [docs/zh-CN/safety.md](docs/zh-CN/safety.md)。

## 许可证

GPL-2.0-only，与 Linux 内核一致。内核补丁系列保留原有的作者与 `Signed-off-by` 元数据（如有）。
