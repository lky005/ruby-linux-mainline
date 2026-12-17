# 兼容性与写死假设

[English](../en/compatibility.md)

本项目只面向一台设备和一条内核基线，不是通用 MT6877 发行版。本页说明已验证范围、哪些是设备相关/写死项、以及哪些是本地 workaround。

## 已验证配置

| 组件 | 已验证值 | 兼容性边界 |
|---|---|---|
| 设备 | Redmi Note 12 Pro 5G（`ruby`），DT model `MT6877V/TTZA` | 其他同 SoC 机型不支持、未验证 |
| SoC | 联发科 MT6877V/TTZA（2×Cortex-A78 + 6×Cortex-A55） | 板级 DTS、时钟、regulator、温控与 GPU 参数均与 SoC/板级绑定 |
| 内核 | Linux 7.3.7（`v7.3.7`） | 补丁基于 `v7.3.7` 生成，其他内核版本需要 rebase 并重新验证 |
| 引导 | 原厂 LK + A/B 槽 | boot 镜像布局与 LK 适配假设使用该原厂引导和原厂 boot 镜像 |
| 显示面板 | `m16_36_02_0b` DSI/DSC VDO 面板，60/120Hz | 面板 compatible、时序、DSC 与 GPIO 均按该面板写死 |
| 触摸 | Goodix GT9916R，SPI3（`spi0.0`，modalias `spi:gt9916`，驱动 `goodix-berlin-spi`） | 其他触摸控制器/GPIO 未覆盖 |
| PMIC / regulator | 联发科 MT6359P（pwrap，`10026000.pwrap:mt6359-pmic`）与联发科 MT6315（SPMI，`mt6315-regulator`，`spmi-0` 地址 `0-06`） | 不同 PMIC/SPMI 接线未验证 |
| 充电 IC | 联发科 MT6360（`i2c 0-0034`，compatible `mediatek,mt6360`），仅只读充电遥测 | 充电写入、Type-C PD、OTG、LED 与 ADC 路径未启用 |
| 电量计 | Texas Instruments BQ28Z610（`i2c11` 地址 `0x55`，sysfs `bq28z610-0`）；MT6359 电量计已禁用 | 不同电量计接线或校准未验证 |
| GPU | ARM Mali-G68 MC4（`13000000.gpu`，Panfrost） | MFG 时钟/OPP 与 EEMGPU 校准均为板级专用 |
| 连通 | 联发科 MT6635 / CONNAC2X SOC5_0 combo（chip ID `0x66358a11`） | 仅在本地私有构建中验证；公开仓未纳入原厂 connectivity G0 栈，仓库也不包含匹配的固件/NVRAM 文件 |
| 存储 | Samsung KM8F9001JM-B813 UFS（`rev 0700`）；在 256GB 版本上验证 | 其他 UFS 部件未验证；分区布局、`nvdata` label/设备路径与 rootfs 写入位置为设备相关 |
| 内存布局 | 设备相关的 reserved-memory、CMA 与 ramoops 区域 | 更换 RAM 容量或保留内存布局需修改 DTS 并重新验证 |
| 主机 / 工具链 | WSL2 Ubuntu 26.04、aarch64-linux-gnu-gcc 15.2.0、dtc 1.7.2 | 其他主机/工具链可能可用但未验证 |
| 用户态 | Ubuntu 26.04 + Plasma Mobile 6.6.5、Mesa Panfrost staging | 包清单与构建脚本假设该 Ubuntu 版本以及外部 Mesa/deb 输入 |

以上 ID 均为单台参考机实测。同型号其他机器可能混用不同子系统厂商；应用 DTS、regulator、
GPIO 或固件改动前，请先从设备树或 `/sys` 复核实际 ID。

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
| 现代桌面内核功能 | 已实现，采用模块拆分 | ZRAM（zstd）、PSI、userfaultfd、nftables 核心、VETH 与 socket 诊断内建；由于 LK 内核槽长度固定，FUSE、bridge/VLAN、binfmt_misc、conntrack/NAT 与 legacy iptables filter 表以可加载模块提供，需安装到 `/lib/modules/<release>` |
| 显示管线 | 已实现，面板相关 | DSI/DSC 时序、60/120Hz 模式、GCE 流启动顺序与 DISP 电源域均为板级专用 |
| rootfs 用户/网络/locale | 写死默认值 | 用户 `ruby`（UID 1000）、`zh_CN.UTF-8`、tty1 自动登录、USB NCM `usb0` 静态 `192.168.7.2/24`（主机侧 `192.168.7.1/24`）、`nvdata` 导入与固件路径 `/lib/firmware/mediatek/mt6895/` |
| rootfs SSH 访问 | 写死默认值 | OpenSSH 监听 22 端口（`PermitRootLogin yes`，密码认证）；密码在构建 rootfs 时由环境变量提供（`RUBY_USER_PASSWORD`，可选 `RUBY_ROOT_PASSWORD`）；`rubyssh.sh` 默认 `RUBY_HOST=192.168.7.2`、`RUBY_KEY=~/.ssh/ruby_key`、`RUBY_PASS`，端口先探测 2222 再回落 22 |
| rootfs 桌面 workaround | 本地 workaround | EGL GL→ES fallback shim（`LD_PRELOAD`）、锁屏软件渲染 wrapper、patched `plasma-settings` deb、固定 Mesa staging；非上游方案。混用其他 Mesa/Qt staging 可能重新出现白窗 |
| 平台 suspend | 未实现 | sleep target 已 mask，不支持 deep suspend，强行进入可能黑屏 |
| 启动早期 fbcon/IOMMU 竞态 | 已知问题，未修复 | 启动期偶发花屏和/或 USB 不枚举（D0）；见[已知问题与边界](#已知问题与边界) |
| 音频 / Modem / 相机 | 未实现 | 本阶段不在范围内 |
| 上游提交 | 未开始 | 补丁仍为本地开发系列 |

## 已知问题与边界

以下均为参考机上实际观察到的行为。功能表中的“已验证”表示该子系统在参考机上跑通过，
不代表下列问题已经修复。

### 开机蓝屏 / 绿屏

- `pack-boot.py` 的 shim 会把 LK 显存（`0x7cdfc000`，大小 `0x9f6e00`）先整体刷成蓝色
  （`0xff102030`），搬运内核到目标地址后再整体刷成绿色（`0xff00a000`）。
- 正常启动顺序：**LK logo → 蓝 → 绿 → 黑底跑码/系统**。每次启动短暂出现蓝/绿屏是正常现象，
  不是故障。
- **蓝屏卡住**：shim 未执行完（搬运/拷贝/TOPRGU 问题）。**绿屏卡住**：已跳入内核但早期挂死
  （显示/console 驱动尚未起来）。`ruby` 无外露 UART，只能看屏幕状态并结合
  `journalctl -b -1` / ramoops 取证。
- 历史“绿闪 / 开机绿屏段”的根因（OVL0 `BGCLR_IN_SEL` 复位默认 1，背景取到绿色）已由
  `patches/base/0037-drm-mediatek-mt6877-force-OVL-background-to-ROI-color.patch` 修复。当前
  补丁系列不应再出现持续绿帧；如果仍看到，说明用的是旧镜像或补丁缺失。

### 偶发启动花屏与 USB 不枚举（D0 fbcon/IOMMU 竞态）

- **现象**：偶尔启动时屏幕花屏且有约 64s 时间 `usb0` 不枚举；也可能只是内核打印若干条
  `mtk-iommu` fault 后正常继续。
- **已定位的机理**：fbcon 在 `mtk_drm_bind()` 内接管 fbdev 并提交显示时，OVL0（`larb0` port 2）
  仍指向 LK framebuffer；`mtk-iommu` 报 translation fault，随后 vblank/flip_done 超时（约 64s）。
- **状态**：已知、偶发、未修复；与 GPU OPP/调压或温控无关。恢复方式为重启或刷回 known-good
  镜像，保留 A 槽原厂镜像。发生后的取证看 `journalctl -b -1`；原厂 LK 的 ramoops 区域每次启动
  会被重写，pstore 可能为空。fault 也可能非致命（打印几行日志后正常启动）。

### USB 触发启动首帧花屏

- **现象**：`poweroff` 后仍插着 USB，由 VBUS 触发回启（`androidboot.bootreason=usb`）时，
  跑码阶段可能出现首帧花屏，通常到锁屏后自愈。
- 这是与冷启、fastboot 重启和软重启不同的独立启动/显示路径；冷启多次干净不代表该路径正常。
  状态：偶发、未修复。复现时请记录 `androidboot.bootreason`。

### 整屏纯白硬挂（桌面用户态）

- **现象**：在 Plasma Mobile 上滑动并拖动亮度条后观察到一次整屏纯白，系统仍在线、SSH 可用，
  重启后恢复；短时复测未复现，状态仍为 OPEN。
- rootfs 中的桌面 workaround（EGL GL→ES shim、软件渲染锁屏 wrapper、patched
  `plasma-settings`、固定 Mesa staging）是为了规避另外的 Qt/白窗问题；混用其他 Mesa/Qt
  staging 可能让白窗问题回归。

### 刷新率、DPMS 与亮度边界

- 支持 60Hz 与 120Hz 模式，运行态切换通过 DSI VM 命令通道发 DCS `0x2F`。
- DPMS 熄屏后重新点亮（含唤醒）会回到 preferred 60Hz；120Hz 不会跨 DPMS 周期保持。
- 亮度 DCS `0x51` 在 prepare/disable 和运行态更新时正常，但在视频流刚启动时立即发亮度
  DCS 可能花屏；驱动在该窗口内避免 DCS I/O。部分桌面亮度滑块问题属于用户态，不是内核
  背光链路故障。

### 平台 suspend / resume

- 平台 suspend 与 deep suspend 未实现，rootfs 中 sleep target 已 mask。强行进入 deep suspend
  可能黑屏且没有唤醒路径，需要长按电源 10–15s 恢复。不要依赖自动休眠（桌面电源管理应保持
  mask）。

### 其他偶发事件与设备边界

- **GPU**：偶发 `gpu sched timeout` / `AS_ACTIVE bit stuck` / 复位循环，尚未完全根因收口。
  GPU OPP 在 950MHz 有固定 700mV 下限，且仅做启动时 EEMGPU 校准（没有连续温度/老化监测）。
- **UFS / 启动槽**：启动时偶发 `saved_uic_err 0x2` / `No active UIC command` 日志（启动继续）。
  Linux 内 UFS boot 分区有写保护（`DATA PROTECT`），boot 镜像必须走 `fastboot` 写入。A/B 重试
  计数会被失败启动消耗（包括静默挂死）；失败实验后重刷对应 `misc-slot-*` 镜像，并保留 A 槽
  原厂镜像。
- **调试边界**：无外露 UART。运行中的参考机上避免读取 `/sys/kernel/debug/clk/clk_summary` 或
  `imp_iic_wrap_c` 寄存器，已有访问触发 SEA panic 的案例。参考构建的 cmdline 使用
  `clk_ignore_unused`、`mtk_pmic_wrap.skip_init=1`、`fw_devlink=permissive` 等 bring-up
  workaround（不可上游）。
- **连通（仅本地私有构建）**：启动前需预置匹配的固件与 NVRAM；`conninfra.cfg` 与
  `regulatory.db` 放在 initramfs；NVRAM 可能需要最多约 120s 才对 rootfs 可见；偶发
  `ahb_apb_timeout` 日志非致命。公开仓未纳入 G0 栈及依赖它的 10 个补丁。
- **公开构建配置**：`tools/kernel/ruby.config` 已启用 MCUPM CPU DVFS 选项
  （`CONFIG_MTK_MBOX`、`CONFIG_MTK_TINYSYS_IPI`、`CONFIG_MTK_MCUPM`、`CONFIG_MTK_MCUPM_CPUFREQ`），
  与参考构建对齐，并启用现代桌面功能（ZRAM/zstd、PSI、userfaultfd、binfmt_misc、
  FUSE/bridge/VLAN、nftables/iptables/conntrack、socket 诊断）。MCUPM 固件由引导器加载，因此
  公开构建包含 CPU 调频，CPU 温控 cooling map 也能正常绑定。由于 LK 内核槽长度固定，较大的
  网络/文件系统辅助功能由 `tools/kernel/build-modules.sh` 编译为可加载模块，并随 CI 产物以
  `ruby-modules-<release>.tar.gz` 提供；请安装到 `/lib/modules/$(uname -r)` 后使用 FUSE、
  bridge/VLAN、binfmt_misc、iptables 或 nft ct/nat/masq。`MTK_COMBO*`、`MTK_BTIF`、
  `MTK_COMBO_BT` 在配置片段中保持注释（默认关闭）：原厂连通栈不在公开源码树中，只有在外部
  补齐该栈并取消注释后这些开关才会生效。公开构建同时保持默认的 AppArmor 安全模块，且未开启
  `CONFIG_PANIC_ON_OOPS` 和 lockup/hung-task 检测，与参考诊断构建
  （`CONFIG_DEFAULT_SECURITY_DAC=y`、`CONFIG_PANIC_ON_OOPS=y`）不同。

## 脚本与占位符

- 脚本内路径均为通用占位符（`/path/to/...`），使用前按环境设置变量或修改路径。
- 设备序列号默认为 `YOUR_DEVICE_SERIAL`，刷机前务必核对真实序列号。
- 密码通过环境变量提供：`RUBY_PASS`、`RUBY_USER_PASSWORD`，可选 `RUBY_ROOT_PASSWORD`；仓库不含默认密码。
- `tools/win/` 脚本默认使用 `C:\platform-tools\fastboot.exe`，如安装位置不同请调整。
- `tools/rootfs/build-rootfs.sh` 默认使用 Ubuntu `resolute` suite 与 USTC 镜像源；其他环境请修改 `SUITE`/`MIRROR`。`/etc/fstab` 根条目默认写 `LABEL=ruby-rootfs`，传入 `ROOT_PARTUUID` 时改写 `PARTUUID=`；`KMOD_STAGE` 可指向 `build-modules.sh` 的 `OUT` 根目录或其 `OUT/lib/modules` 目录。
- `tools/rootfs/verify-rootfs.sh <root>` 校验用户态/rootfs 约定（使用 PARTUUID fstab 时传入 `EXPECT_PARTUUID`）；`tools/rootfs/build-manifest.sh <root> [out]` 运行校验并生成确定性 manifest（仅相对路径与摘要），`build-rootfs.sh` 会自动调用。
- `tools/ci/rootfs-lint.sh` 为静态门控（脚本语法、shellcheck、LF 换行、可执行位、隐私扫描）；`tools/ci/privacy-scan.sh` 只输出 `file:line` 与规则编号，不回显匹配内容。
- `tools/kernel/build-modules.sh` 读取 `SRC`（已打补丁的 Linux 源码树）、`B`（内核构建目录）与可选 `OUT`（暂存目录，默认 `$B/kmod-stage`），生成 `OUT/lib/modules/<release>` 供安装到 rootfs。
- 固件、NVRAM、Mesa staging 压缩包与 patched `plasma-settings` deb 均为外部输入，不在仓库中。

## 固件、NVRAM 与许可证边界

- 本仓库不包含 Wi-Fi/蓝牙二进制固件、MCUPM 固件、NVRAM 校准文件或其他私有 blob；只跟踪源码、补丁、脚本和文本文档。
- 脚本/文档中的固件名称与路径（例如 `/lib/firmware/mediatek/mt6895/`、`WIFI`、`WIFI_CUSTOM`、`BT_Addr`、`conninfra.cfg`）只是引用。`tools/rootfs/build-rootfs.sh` 从你提供的外部 `FIRMWARE_DIR`/`NVRAM_DIR` 复制固件与 NVRAM；`ruby-nvram-import.sh` 读取设备自身的 `nvdata` 分区。其中 `BT_Addr` 仅为树外蓝牙驱动的可选路径，公开内核默认不含原厂无线栈。
- `overlay/etc/modules-load.d/fuse.conf` 在启动时加载 `fuse` 模块；它需要已安装的内核模块树（`KMOD_STAGE`）或内建 `CONFIG_FUSE_FS=y` 才能生效。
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
