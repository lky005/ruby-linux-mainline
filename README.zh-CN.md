# ruby-linux

Redmi Note 12 Pro 5G（`ruby`，联发科 MT6877V/TTZA）在 Linux 7.3.7 上的主线内核适配。

本仓库包含内核补丁系列、设备树与配置片段、构建/rootfs 工具，以及已验证的精炼文档。目标是使用独立设备树和主线风格子系统驱动，而不是在运行时修改原厂 DTBO。

[English](README.md)

## 测试机实际硬件

下表为参考机实测的部件 ID 与厂商。同型号其他机器可能混用不同部件，应用 DTS、regulator 或 GPIO 改动前请先核对实际 ID。

| 部件 | 参考机实际 ID / 厂商 |
|---|---|
| SoC | 联发科 MT6877V/TTZA（2×Cortex-A78 + 6×Cortex-A55） |
| GPU | ARM Mali-G68 MC4（Panfrost） |
| PMIC / regulator | 联发科 MT6359P（pwrap）+ 联发科 MT6315（SPMI regulator） |
| 充电 IC | 联发科 MT6360（I2C `0x34`，仅只读充电遥测） |
| 电量计 | Texas Instruments BQ28Z610（I2C11 `0x55`） |
| 触摸 | Goodix GT9916R（SPI，modalias `spi:gt9916`，驱动 `goodix-berlin-spi`） |
| 显示面板 | `m16_36_02_0b` DSI/DSC VDO 面板（60/120Hz） |
| 存储 | Samsung KM8F9001JM-B813 UFS（`rev 0700`） |
| Wi-Fi / 蓝牙 | 联发科 MT6635 / CONNAC2X SOC5_0 combo（chip ID `0x66358a11`；仅本地私有构建） |

## 状态

在单台参考设备、Linux 7.3.7 基线上已验证。兼容性边界与写死假设见 [docs/zh-CN/compatibility.md](docs/zh-CN/compatibility.md)。

| 模块 | 状态 | 说明 |
|---|---|---|
| 启动与 initramfs | 已验证 | 独立主线 DTB + LK 适配层；systemd rootfs 启动 |
| UFS 与 PMIC | 已验证 | UFS host/PHY、pwrap、MT6359 MFD 与 regulator、runtime PM |
| 显示 | 已验证 | DSI/DSC 面板 60/120Hz、GCE、背光、显示 IOMMU/SMI、DISP 电源域 |
| GPU | 已验证 | Panfrost Mali-G68、MFG PLL/时钟、devfreq 385/670/890/950MHz、GPU OPP 与逐设备 EEMGPU 校准 |
| 输入 | 已验证 | Goodix GT9916R 触摸、音量键、电源键 |
| 连通 | 仅本地私有构建验证 | Wi-Fi 2.4/5GHz 与蓝牙 HCI 仅在本地私有构建中验证；公开仓未纳入原厂 connectivity G0 栈 |
| 电源与电池 | 已验证 | MT6360 充电（只读）、TI BQ28Z610 电量计与温度 |
| 温控 | 已验证 | LVTS 热区与硬件保护、CPU/GPU passive trip 与 cooling map |
| CPU 调频 | 已验证 | MCUPM 托管大小核 DVFS、schedutil、capacity-dmips；公开配置已启用 MCUPM/MBOX 选项 |
| 内核功能 | 已验证 | ZRAM（zstd）swap、PSI、userfaultfd、binfmt_misc、FUSE/bridge/VLAN、nftables/iptables/conntrack 与 socket 诊断；较大的辅助功能为可加载模块，安装到 `/lib/modules/<release>` |
| 用户态 | 已验证 | Ubuntu 26.04 + Plasma Mobile 6.6.5、Mesa Panfrost、KWin GPU 渲染 |
| 平台 suspend | 未启用 | sleep target 已 mask，需单独验证 |
| 音频、Modem、相机 | 未覆盖 | 本阶段不在范围内 |
| 上游提交 | 未开始 | 补丁仅在本地，尚未发送上游 |

## 已知问题与边界

这里只是摘要；完整症状、失败判据与恢复步骤见 [docs/zh-CN/compatibility.md](docs/zh-CN/compatibility.md#已知问题与边界)。

| 现象 / 边界 | 状态 | 需要知道什么 |
|---|---|---|
| 开机出现蓝屏再绿屏 | 正常现象 | `pack-boot.py` 的 shim 主动把 LK 显存刷成蓝（`0xff102030`）再绿（`0xff00a000`）。正常路径：LK logo → 蓝 → 绿 → 黑底跑码/系统。蓝屏卡住 = shim/拷贝/TOPRGU 异常；绿屏卡住 = 已跳内核但 early 挂死（无外露 UART）。 |
| 偶发启动花屏且 USB 不枚举 | 已知，未修复 | 启动早期 fbcon/IOMMU 竞态（OVL0/larb0 port2 fault → vblank/flip_done 超时 ~64s）；也可能只是非致命 fault 日志。重启或刷回 known-good 镜像；保留 A 槽原厂镜像。 |
| USB 回启首帧花屏 | 已知，偶发 | `poweroff` 后带 USB 触发启动（`bootreason=usb`）是独立显示路径；跑码阶段可能花屏，通常在锁屏自愈。 |
| 整屏纯白 / 桌面硬挂 | 罕见，未关闭 | 观察到一次“滑动 + 调亮度”后整屏纯白，系统仍存活且 SSH 可用，重启恢复；短时复测未复现。 |
| suspend / deep suspend | 未启用 | sleep target 已 mask；强行进入 deep suspend 可能黑屏且无法唤醒，需长按电源 10–15s 恢复。 |
| 刷新率 / 亮度边界 | 已知限制 | 支持 60/120Hz；DPMS off→on 唤醒回 preferred 60Hz（120Hz 不持久化）。运行态亮度正常；视频流启动瞬间过早/过快写 DCS 亮度会花屏。 |
| 其他偶发事件 | 已知，持续跟踪 | 偶发 GPU `gpu sched timeout` / `AS_ACTIVE` 复位、启动时 UFS `saved_uic_err 0x2`，以及私有连通构建的 `ahb_apb_timeout` 日志噪声。 |
| 公开构建配置 | 边界 | 公开 `tools/kernel/ruby.config` 已启用 MCUPM CPU DVFS 选项（`MTK_MBOX`/`MTK_TINYSYS_IPI`/`MTK_MCUPM`/`MTK_MCUPM_CPUFREQ`）以及现代桌面功能（ZRAM/zstd、PSI、userfaultfd、binfmt_misc、FUSE/bridge/VLAN、nftables/iptables/conntrack、socket 诊断）。由于 LK 内核槽长度固定，较大的网络/文件系统辅助功能以可加载模块提供；请将 CI 生成的模块树（`ruby-modules-<release>.tar.gz`）安装到 `/lib/modules/<uname -r>`。原厂 Wi-Fi/蓝牙栈不在公开源码树中，对应配置开关在 `ruby.config` 中保持注释（默认关闭），仅在外部补齐该栈后取消注释才会生效。 |

## 设备连接与默认访问方式

- **USB NCM（默认 SSH 通道）**：设备侧 `usb0` 使用静态 `192.168.7.2/24`（由 initramfs 与 rootfs `ruby-usb0-net.service` 设置；NetworkManager 将 `usb0` 设为 unmanaged）。主机侧 USB NCM 网卡请配置静态 `192.168.7.1/24`：Linux 例如 `ip addr add 192.168.7.1/24 dev <usb-iface>; ip link set <usb-iface> up`，Windows 则在 NCM/RNDIS 网卡上设置同一 IPv4。SSH 走该 USB 链路，不走 Wi-Fi。
- **SSH**：`root@192.168.7.2`。公开 rootfs 启用 OpenSSH（22 端口，`PermitRootLogin yes`，密码认证；密码在构建 rootfs 时由环境变量提供，仓库不含默认密码）。`tools/wsl/rubyssh.sh` 默认 `RUBY_HOST=192.168.7.2`、密钥 `RUBY_KEY=~/.ssh/ruby_key`、密码 `RUBY_PASS`；认证先试密钥再试密码，端口先探测 `2222`，不通则回落到 `22`（`-r` 强制 2222，`-i` 强制 22）。initramfs 的 dropbear 使用 22 端口，仅接受密码认证。
- **设备账户**：`ruby`（UID 1000）与 `root`；tty1 自动登录；网络由 NetworkManager 管理，`usb0` 不交给 NetworkManager。

## 构建与刷机

见 [docs/zh-CN/build-and-flash.md](docs/zh-CN/build-and-flash.md)。这是面向特定设备的 bring-up 仓库，写入设备前请先读 [docs/zh-CN/safety.md](docs/zh-CN/safety.md)。刷机前备份原厂 `boot_a`、`boot_b` 与 `misc` 分区，并核对设备序列号。

## 文档

- 中文：[概览](docs/zh-CN/overview.md)、[兼容性与边界](docs/zh-CN/compatibility.md)、[已验证功能](docs/zh-CN/features.md)、[构建与刷机](docs/zh-CN/build-and-flash.md)、[补丁](docs/zh-CN/patches.md)、[工具](docs/zh-CN/tools.md)、[安全与范围](docs/zh-CN/safety.md)
- English: [overview](docs/en/overview.md), [compatibility](docs/en/compatibility.md), [features](docs/en/features.md), [build-and-flash](docs/en/build-and-flash.md), [patches](docs/en/patches.md), [tools](docs/en/tools.md), [safety](docs/en/safety.md)
- 索引：[docs/README.md](docs/README.md)

## 安全与范围

这是面向单一设备家族的实验性 bring-up 项目，与小米、联发科无关，不提供任何担保。不要盲目应用补丁或脚本：确认硬件版本、保留原厂 boot 镜像以便恢复，并且不要在未经明确安全评审的情况下写 PMIC 电压、充电配置、Type-C PD 状态、efuse 或温控阈值。详见 [docs/zh-CN/safety.md](docs/zh-CN/safety.md)。

## 许可证

GPL-2.0-only，与 Linux 内核一致。内核补丁系列保留原有的作者与 `Signed-off-by` 元数据（如有）。
