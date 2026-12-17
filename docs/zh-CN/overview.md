# 概览

[English](../en/overview.md)

## 目标设备与基线

- 设备：Redmi Note 12 Pro 5G（`ruby`），DT model `MT6877V/TTZA`
- SoC：联发科 MT6877V/TTZA（2×Cortex-A78 + 6×Cortex-A55），ARM Mali-G68 MC4
- 内核基线：Linux 7.3.7（`v7.3.7`）
- 参考机部件：MT6359P + MT6315 PMIC、MT6360 充电、TI BQ28Z610 电量计、Goodix GT9916R 触摸、`m16_36_02_0b` 面板、Samsung KM8F9001JM-B813 UFS、MT6635 combo（仅本地私有构建）

项目使用独立主线设备树，通过标准内核子系统驱动硬件，不依赖运行时修改原厂 DTBO。实际部件 ID 与兼容性边界见 [compatibility.md](compatibility.md)。

## 启动链

本设备 LK 引导对 boot 镜像有硬约束：

- ramdisk 槽必须非空；
- kernel 槽是与原厂等长的固定尺寸 gzip 流；
- payload 必须以合法的 arm64 Image 头开始，并在 `x0` 中保留 FDT 指针；
- 设备树以独立 DTB / DTBO 容器提供。

`pack-boot.py` 与 `dtbo-wrap.sh` 实现该适配层；`tools/kernel/dts/` 提供主线 DTS、显示 include 与 LK 适配 include。

`pack-boot.py` 的 shim 会在进入内核 console 前把 LK 显存依次刷成蓝色和绿色作为启动阶段标记，这是正常现象；蓝/绿屏卡住表示启动失败。启动屏幕与显示问题细节见 [compatibility.md](compatibility.md#已知问题与边界)。

## 内核组织

- `patches/`：基于 Linux 7.3.7 的按主题补丁系列。
- `tools/kernel/ruby.config`：叠加在 arm64 defconfig 上的配置片段。
- `tools/kernel/build-modules.sh`：构建 `ruby.config` 所需可加载模块，并暂存 `/lib/modules/<release>`（modules.builtin、modules.order 与 depmod 输出）。
- `tools/kernel/safety-paths.txt`：电源、regulator、温控等需要显式评审的路径清单。
- `tools/rootfs/`：Ubuntu 26.04 + Plasma Mobile rootfs 构建脚本、overlay、wrapper 与 EGL shim。
- `tools/wsl/`：精选的构建、打包、打补丁与验证脚本。

## 子系统

已覆盖 UFS 与 PMIC 集成、DSI/DSC 显示与 GCE/显示 IOMMU、Panfrost GPU 与时钟/电压调节、触摸与按键、Wi-Fi/蓝牙、充电与电量计、LVTS 温控、MCUPM 托管 CPU 调频。内核配置还启用了现代桌面功能（ZRAM/zstd、PSI、userfaultfd、binfmt_misc、FUSE/bridge/VLAN、nftables/iptables/conntrack、socket 诊断）。验证矩阵见 [features.md](features.md)。

## 范围与边界

- 工作面向特定设备，在单台参考机器上验证；实际部件 ID 见 [compatibility.md](compatibility.md)。
- 已知未关闭问题（偶发启动花屏/USB 不枚举、USB 触发首帧花屏、罕见白屏硬挂、开机蓝绿屏标记）见 [compatibility.md](compatibility.md#已知问题与边界)。
- 平台 suspend/deep suspend 未启用。
- 默认 SSH 通道是 USB NCM `usb0` 静态链路（设备 `192.168.7.2/24`，主机 `192.168.7.1/24`）；见 [build-and-flash.md](build-and-flash.md#设备访问与-ssh)。
- 音频、Modem、相机未覆盖。
- 补丁尚未提交上游，仍为开发系列。
