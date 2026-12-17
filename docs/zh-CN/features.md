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
| Wi-Fi | 已验证（仅本地私有构建） | 2.4/5GHz 扫描与关联；单 STA netdev；CN 规则域服务；原厂 G0 栈与固件/NVRAM 不在公开仓 |
| 蓝牙 | 已验证（仅本地私有构建） | HCI 设备上电、发现与对端连接测试；原厂 BTIF/G0 栈不在公开仓 |
| 充电 | 已验证 | MT6360 充电信息（只读） |
| 电量计 | 已验证 | TI BQ28Z610 电压、电流、电量与温度 |
| 温控 | 已验证 | LVTS 热区、117°C 硬件保护、CPU/GPU 75°C passive trip（10°C 迟滞）与 113.5°C critical trip |
| CPU 调频 | 已验证 | MCUPM 托管小核 500–2000MHz、大核 650–2600MHz、schedutil；已设置 capacity-dmips；公开配置已启用 MCUPM/MBOX 选项 |
| 现代桌面内核 | 已验证 | ZRAM（zstd）swap、PSI、userfaultfd、binfmt_misc、FUSE、bridge/VLAN、nftables/iptables/conntrack、socket 诊断；可加载模块安装到 `/lib/modules/<release>` |
| 用户态 | 已验证 | Ubuntu 26.04 + Plasma Mobile 6.6.5；Mesa Panfrost；KWin 与 Plasma 使用 GPU 渲染 |

## 已知限制

以下是已知未关闭问题或硬边界；现象、失败判据与恢复步骤见
[compatibility.md](compatibility.md#已知问题与边界)。

- **开机屏幕颜色**：shim 会在进入内核 console 前主动刷蓝再刷绿；蓝/绿屏卡住表示启动失败
  （无外露 UART）。
- **启动早期 fbcon/IOMMU 竞态**：偶发启动花屏和/或 USB 不枚举（约 64s 超时），未修复。
- **USB 触发启动**：`bootreason=usb` 时可能偶发首帧花屏，通常到锁屏自愈。
- **整屏纯白硬挂**：桌面用户态在滑动 + 调亮度后观察到过一次整屏纯白（系统仍在线、SSH
  可用），罕见且未关闭。
- **平台 suspend/deep suspend**：未启用且已 mask；强行进入可能黑屏。
- **显示边界**：120Hz 不跨 DPMS 保持；视频流启动瞬间过早/过快写亮度 DCS 会花屏。
- **其他偶发事件**：偶发 GPU `gpu sched timeout` 与 UFS `saved_uic_err 0x2` 日志，持续跟踪
  但尚未完全解决。
- **公开构建配置**：公开 `ruby.config` 已启用 MCUPM/MBOX CPU DVFS 选项以及现代桌面功能
  （ZRAM/zstd、PSI、userfaultfd、binfmt_misc、FUSE/bridge/VLAN、nftables/iptables/conntrack、
  socket 诊断）。较大的辅助功能由 `tools/kernel/build-modules.sh` 编译为可加载模块，并随 CI
  产物以 `ruby-modules-<release>.tar.gz` 提供；请安装到 `/lib/modules/$(uname -r)`，否则
  FUSE、bridge/VLAN、iptables 与 nft ct/nat/masq 不可用。原厂 Wi-Fi/蓝牙栈不在公开仓中，对应
  配置开关保持注释（默认关闭），仅在外部补齐该栈后才需取消注释。
- 音频、Modem、相机尚未实现。
- 补丁为本地开发系列，尚未提交上游。
- 验证在单台参考设备上完成，其他硬件版本可能存在差异。
