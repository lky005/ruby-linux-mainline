# 概览

[English](../en/overview.md)

## 目标设备与基线

- 设备：Redmi Note 12 Pro 5G（`ruby`）
- SoC：联发科 MT6877（2×Cortex-A78 + 6×Cortex-A55，Mali-G68 MC4）
- 内核基线：Linux 7.3.7（`v7.3.7`）
- PMIC：MT6359P；充电：MT6360；电量计：TI BQ28Z610；连通：MT6635 combo

项目使用独立主线设备树，通过标准内核子系统驱动硬件，不依赖运行时修改原厂 DTBO。

## 启动链

本设备 LK 引导对 boot 镜像有硬约束：

- ramdisk 槽必须非空；
- kernel 槽是与原厂等长的固定尺寸 gzip 流；
- payload 必须以合法的 arm64 Image 头开始，并在 `x0` 中保留 FDT 指针；
- 设备树以独立 DTB / DTBO 容器提供。

`pack-boot.py` 与 `dtbo-wrap.sh` 实现该适配层；`tools/kernel/dts/` 提供主线 DTS、显示 include 与 LK 适配 include。

## 内核组织

- `patches/`：基于 Linux 7.3.7 的按主题补丁系列。
- `tools/kernel/ruby.config`：叠加在 arm64 defconfig 上的配置片段。
- `tools/kernel/safety-paths.txt`：电源、regulator、温控等需要显式评审的路径清单。
- `tools/rootfs/`：Ubuntu 26.04 + Plasma Mobile rootfs 构建脚本、overlay、wrapper 与 EGL shim。
- `tools/wsl/`：精选的构建、打包、打补丁与验证脚本。

## 子系统

已覆盖 UFS 与 PMIC 集成、DSI/DSC 显示与 GCE/显示 IOMMU、Panfrost GPU 与时钟/电压调节、触摸与按键、Wi-Fi/蓝牙、充电与电量计、LVTS 温控、MCUPM 托管 CPU 调频。验证矩阵见 [features.md](features.md)。

## 范围与边界

- 工作面向特定设备，在单台参考机器上验证。
- 平台 suspend/deep suspend 未启用。
- 音频、Modem、相机未覆盖。
- 补丁尚未提交上游，仍为开发系列。
