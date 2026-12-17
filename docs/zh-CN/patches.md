# 补丁系列

[English](../en/patches.md)

所有系列基于 Linux 7.3.7（`v7.3.7`）。请按 `patches/series.order` 中的明确顺序应用（共 132 个补丁）；部分后续系列依赖前序系列。构建前务必执行 `git apply --check` 与 `tools/kernel/gate-a.sh`。

## 早期 bring-up 系列

| 目录 | 文件数 | 主题 |
|---|---|---|
| `base/` | 46 | 非 connectivity 基础 bring-up 提交（设备树、时钟、pinctrl、显示、UFS、CPU DVFS、温控、按键、电量计等） |
| `l6-input-mt6877/` | 10 | pinctrl 宏与 Goodix 触摸输入 |
| `l7-gpu-runtime/` | 3 | Panfrost runtime PM / GPU bring-up |
| `l7-display-align/` | 1 | 显示对齐修复 |
| `l7-touch-abs/` | 1 | 触摸 ABS 修复 |
| `l7-pwrkey/` | 1 | 电源键唤醒 |
| `l7-thermal-protect/` | 1 | LVTS 硬件保护 |
| `l8-mfgao/` | 6 | MFG PLL provider 与时钟配置 |
| `l8-gce/` | 3 | GCE bring-up 与流启动时序 |
| `l8-display/` | 2 | 显示修复 |
| `l8-panfrost/` | 1 | Panfrost G68 支持 |
| `l8-dts-cleanup/` | 2 | 设备树清理 |
| `l8-poweroff/` | 3 | MT6359 断电 |
| `l9-gauge/` | 4 | 电量计集成 |
| `l11/` | 1 | Plasma Settings 修复 |
| `s8-mesa/` | 1 | Mesa 构建链补丁 |

## L13 性能与平台系列

| 目录 | 文件数 | 主题 |
|---|---|---|
| `l13-b3-mcupm/` | 10 | MCUPM mailbox、DVFS 与 CPU 温控 |
| `l13-p0/` | 4 | UFS runtime PM 与 GPU boost 修复 |
| `l13-p1/` | 5 | UFS 供电、CPU idle state、capacity 与日志降噪 |
| `l13-display-fix/` | 2 | 显示刷新率与 vblank 修复 |
| `l13-gpu-boost/` | 1 | GPU devfreq boost |
| `l13-display-iommu/` | 7 | 显示 IOMMU/SMI 与 larb 端口表 |
| `l13-disp-pmdomain/` | 4 | DISP 电源域与 DSI IRQ 顺序 |
| `l13-c1c3-g1/` | 7 | i2c11 电量计、双电池修复、蓝牙核心修复 |
| `l13-cleanups/` | 4 | FQMTR 校准、蓝牙 HCI 清理、gauge 清理 |
| `l13-thermal/` | 1 | CPU/GPU 温控 trip 与 cooling map |
| `l13-gpu-opp/` | 4 | GPU OPP 电压与逐设备 EEMGPU 校准 |

bring-up 过程中的纯调试系列未纳入本公开仓库。原厂 connectivity G0 栈因部分文件带有限制性或无授权声明也未纳入；依赖它的 10 个补丁（`l13-p1/0006`、`l13-wifi-single-sta/*`、`l13-c1c3-g1/{0001,0002,0006,0007}`、`l13-cleanups/{0002,0005,0007}`）已剔除，Wi-Fi/蓝牙仅在本地私有构建中验证。
