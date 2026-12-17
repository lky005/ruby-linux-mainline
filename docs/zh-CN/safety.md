# 安全与范围

[English](../en/safety.md)

## 范围

本仓库是面向特定 Redmi Note 12 Pro 5G 硬件版本的实验性主线 bring-up 项目，不是官方发行版，与小米、联发科无关，不提供任何担保。

## 电源与硬件红线

不要添加或运行以下代码：

- 在已评审补丁系列之外写 PMIC 电压或 regulator 配置；
- 配置或写入充电 IC、Type-C PD 状态；
- 写 efuse 数据；
- 未经明确评审修改温控阈值或硬件保护设置；
- 未经评审开启 DVFS/OPP 调压。

本仓库补丁系列包含经过评审的上述改动，并保留各自的 `Signed-off-by` 与安全评审说明。不要把它们盲目应用到不同设备或硬件版本。

## 刷机注意

- 首次刷机前备份 `boot_a`、`boot_b`、`misc`，并保留原厂 boot 镜像。
- 用 `fastboot devices` 核对设备序列号；空输出不代表成功。
- A 槽保持原厂镜像，便于引导回退。
- 使用正确的槽位与 `misc` 镜像；失败启动（包括蓝/绿屏静默挂死）会消耗 A/B 重试计数，实验
  失败后重刷对应 `misc-slot-*` 镜像。
- boot 分区在 Linux 内有写保护（`DATA PROTECT`），`boot_a`/`boot_b` 只能通过 `fastboot` 写入，
  不要在运行中的系统里用 `dd` 写。
- 保持稳定的 USB 连接，电量高于 50%。
- 测试挂死时按文档中的电源键/fastboot 流程恢复，再刷回已知可用镜像：长按电源 10–15s 断电，
  再用音量下 + 电源进 fastboot。蓝/绿屏卡住表示内核未到 console；平台 suspend 未实现，强行
  deep suspend 也会导致黑屏。
- 原厂 LK 的 ramoops 区域每次启动会被重写，`pstore` 可能为空。系统还能启动时抓
  `journalctl -b -1`，并保留 known-good 恢复镜像。

## 环境说明

- `tools/wsl/` 脚本面向 Linux/WSL 主机，路径为通用占位符；使用前设置变量或修改路径。
- 固件、NVRAM 与设备校准数据不在本仓库中。
- 内核补丁系列为开发快照，尚未提交上游。
