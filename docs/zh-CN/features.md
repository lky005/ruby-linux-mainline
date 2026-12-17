# 已验证功能

[English](../en/features.md)

状态基于 Linux 7.3.7 基线的实机验证。“已验证”表示该子系统在参考设备上实际运行通过，不代表长期稳定性或覆盖所有硬件版本。

| 模块 | 状态 | 验证说明 |
|---|---|---|
| 启动 / DTB | 已验证 | 独立主线 DTB + LK 适配层；可启动到 systemd rootfs |
| UFS | 已验证 | UFS host/PHY 枚举存储；MT6359 `ldo_vemc_1`/`ldo_vufs` 供电；runtime PM 可循环 |
| PMIC / pinctrl | 已验证 | pwrap 读取、MT6359 MFD 与 regulator 配置、pinctrl/GPIO/EINT |
| 显示 | 已验证 | DSI/DSC 面板、60/120Hz 模式、背光、GCE 启动、显示 IOMMU/SMI 与 DISP 电源域 |
| GPU | 已验证 | Panfrost Mali-G68；MFG PLL/时钟；devfreq 385/670/890/950MHz；GPU OPP 电压与逐设备 EEMGPU 校准 |
| 触摸 | 已验证 | Goodix GT9916R 通过 SPI3 上报触摸事件 |
| 按键 | 已验证 | 音量上/下与电源键事件 |
| Wi-Fi | 已验证 | 2.4/5GHz 扫描与关联；单 STA netdev；CN 规则域服务 |
| 蓝牙 | 已验证 | HCI 设备上电、发现与对端连接测试 |
| 充电 | 已验证 | MT6360 充电信息（只读） |
| 电量计 | 已验证 | TI BQ28Z610 电压、电流、电量与温度 |
| 温控 | 已验证 | LVTS 热区、117°C 硬件保护、CPU/GPU 75°C passive trip（10°C 迟滞）与 113.5°C critical trip |
| CPU 调频 | 已验证 | MCUPM 托管小核 500–2000MHz、大核 650–2600MHz、schedutil；已设置 capacity-dmips |
| 用户态 | 已验证 | Ubuntu 26.04 + Plasma Mobile 6.6.5；Mesa Panfrost；KWin 与 Plasma 使用 GPU 渲染 |

## 已知限制

- 启动早期偶发 fbcon/IOMMU 竞态，尚未完全修复。
- 平台 suspend/deep suspend 未启用，sleep target 已 mask。
- 音频、Modem、相机尚未实现。
- 补丁为本地开发系列，尚未提交上游。
- 验证在单台参考设备上完成，其他硬件版本可能存在差异。
