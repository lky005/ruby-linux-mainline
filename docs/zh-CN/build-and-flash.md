# 构建与刷机

[English](../en/build-and-flash.md)

请先阅读 [safety.md](safety.md)。以下命令使用占位符，请替换为本机路径与设备标识。

## 依赖

- Linux 主机或 WSL2，带 arm64 交叉工具链（`aarch64-linux-gnu-gcc`）、`make`、`dtc`、`python3`、`git` 与 `kmod`（`depmod`/`modinfo`）；使用 `pack-boot-zopfli.py` 时需要 `zopfli`。
- Linux 7.3.7 源码树（`v7.3.7` tag）。
- 对应硬件版本的原厂 boot 镜像与分区备份。
- `fastboot` 与可用的 USB 连接。
- 构建 rootfs 还需要 debootstrap/mmdebstrap 和 `tools/rootfs/packages.list`；固件与 NVRAM 文件是设备相关的，不包含在仓库中。

## 1. 构建内核与 DTB

```sh
git clone --depth 1 --branch v7.3.7 <linux-stable-url> /path/to/ruby-linux-src
cd /path/to/ruby-linux-src

# 按 patches/series.order 的明确顺序应用公开补丁系列。
while IFS= read -r rel; do
    [ -z "$rel" ] && continue
    git apply --whitespace=nowarn "/path/to/ruby-linux/patches/$rel"
done < /path/to/ruby-linux/patches/series.order

# 合并配置片段。
./scripts/kconfig/merge_config.sh -m -O /path/to/ruby-linux-build \
    arch/arm64/configs/defconfig /path/to/ruby-linux/tools/kernel/ruby.config
make O=/path/to/ruby-linux-build ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- olddefconfig

# 构建 Image 与 ruby DTB。
make O=/path/to/ruby-linux-build ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    -j"$(nproc)" Image
make O=/path/to/ruby-linux-build ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    DTC_FLAGS="-@" -j"$(nproc)" mediatek/mt6877-xiaomi-ruby.dtb

# 构建可加载模块并暂存 /lib/modules/<release>。
SRC="$PWD" B=/path/to/ruby-linux-build OUT=/path/to/modules \
    bash /path/to/ruby-linux/tools/kernel/build-modules.sh
```

暂存出的模块树（`/path/to/modules/lib/modules/<release>`）需安装到目标 rootfs 的
`/lib/modules/` 下，`modprobe` 才能加载 FUSE、bridge/VLAN、binfmt_misc、
conntrack/NAT 与 iptables filter 模块。`ruby-modules-<release>.tar.gz` 压缩包顶层是
`lib/modules/<release>/`，应解压到 `/`（不是 `/lib/modules/`）：

```sh
sudo tar -xzf ruby-modules-<release>.tar.gz -C /
```

`tools/rootfs/build-rootfs.sh` 可用 `KMOD_STAGE=/path/to/modules`（或
`/path/to/modules/lib/modules`）接收该目录。内建的 ZRAM、PSI、userfaultfd、nftables 核心、
VETH 与 socket 诊断不依赖模块树。

公开仓 CI 使用同一流程：`.github/workflows/kernel.yml` 在 `ubuntu-26.04`（x86_64 交叉编译）
构建 `Image`、`ruby` DTB 与可加载模块，并上传 `Image`、DTB 和
`ruby-modules-<release>.tar.gz`；`.github/workflows/mesa.yml` 在 `ubuntu-26.04-arm` 上原生
构建 Mesa 26.3.2 并应用 `patches/s8-mesa/0001`。原厂 connectivity G0 栈未纳入本公开仓
（见 [compatibility.md](compatibility.md)），Wi-Fi/蓝牙仅在本地私有构建中验证。

构建配置：`tools/kernel/ruby.config` 已启用 MCUPM CPU DVFS 选项（`CONFIG_MTK_MBOX`、
`CONFIG_MTK_TINYSYS_IPI`、`CONFIG_MTK_MCUPM`、`CONFIG_MTK_MCUPM_CPUFREQ`），与参考构建
对齐；MCUPM 固件由引导器加载，因此按公开片段构建的内核包含 CPU 调频。它同时启用现代桌面
功能（ZRAM/zstd、PSI、userfaultfd、binfmt_misc、FUSE/bridge/VLAN、
nftables/iptables/conntrack、socket 诊断），不需要新增内核补丁。由于 LK 内核槽长度固定，
较大的网络/文件系统辅助功能以可加载模块提供而非内建。原厂 Wi-Fi/蓝牙栈不在本仓库中，
`CONFIG_MTK_COMBO*`、`CONFIG_MTK_BTIF`、`CONFIG_MTK_COMBO_BT` 在配置片段中保持注释
（默认关闭），仅在外部补齐该栈并取消注释后才会生效。详见
[compatibility.md](compatibility.md#已知问题与边界)。

刷机前校验单个 DTB 与 binding：

```sh
make O=/path/to/ruby-linux-build ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    CHECK_DTBS=y mediatek/mt6877-xiaomi-ruby.dtb
bash /path/to/ruby-linux/tools/kernel/gate-a.sh
```

## 2. 构建 initramfs 与 rootfs

标准 rootfs 为 Ubuntu 26.04 + Plasma Mobile。`tools/rootfs/` 中的脚本从环境变量读取路径，密码必须显式提供：

```sh
export RUBY_USER_PASSWORD='<set-a-password>'
export OUTDIR=/path/to/images
bash /path/to/ruby-linux/tools/rootfs/build-rootfs.sh
bash /path/to/ruby-linux/tools/rootfs/make-image.sh
```

可选变量（`BASE_ONLY`、`SKIP_BOOTSTRAP`、`SKIP_IMAGE`、`MESA_TAR`、`PS_FIX_DEB`、`KMOD_STAGE`、`ROOT_PARTUUID` 等）见脚本头部注释。`/etc/fstab` 的根分区条目默认写 `LABEL=ruby-rootfs`（与 `make-image.sh` 的卷标和 initramfs 的 `findfs` 一致）；需要按分区 UUID 挂载时通过 `ROOT_PARTUUID` 显式传入。`KMOD_STAGE` 指向 `tools/kernel/build-modules.sh` 暂存的 `/lib/modules` 树，用于提供内建驱动的模块元数据。固件与 NVRAM 数据需来自设备或匹配的原厂固件包。

`build-rootfs.sh` 在清理后自动运行 `verify-rootfs.sh` 并写出 `$BUILD/rootfs-manifest.txt`（只含相对路径与摘要，便于本地/云端比对）；校验要求 `KMOD_STAGE` 提供 `modules.builtin`/`modules.dep`（zram/nf_tables 等内建驱动的模块元数据）。也可单独运行：

```sh
bash tools/rootfs/verify-rootfs.sh /path/to/rootfs-root
bash tools/rootfs/build-manifest.sh /path/to/rootfs-root /path/to/rootfs-manifest.txt
bash tools/ci/rootfs-lint.sh   # 静态门控，不构建 rootfs
```

`rootfs-lint.sh` 包含脚本语法、shellcheck、LF 换行、可执行位与 `privacy-scan.sh`（仅输出 `file:line` 与规则编号，不回显匹配内容）；GitHub Actions 的 `rootfs` workflow 在 `tools/rootfs/**`、`tools/ci/**` 变更时运行同一门控。

云端构建：`rootfs` workflow 的 `build` job 仅在手动触发（`workflow_dispatch`）时运行，使用 `ubuntu-26.04-arm`，以 `SKIP_IMAGE=1` 构建 rootfs 目录并上传 artifact `ruby-rootfs-26.04-plasma-mobile`（`rootfs.tar.zst` + `rootfs-manifest.txt`）；同时上传纯文本日志 artifact `ruby-rootfs-logs`（`build.log`、`verify-rootfs.log`、`rootfs-manifest.txt`），并在 job summary 写入 `verify_rc`/`identity_clean`/`modules_builtin`/`SUMMARY`。它默认取最近一次成功的 `mesa` / `kernel` workflow artifact 作为 `MESA_TAR` 与 `KMOD_STAGE`（可用 `mesa_run_id` / `kernel_run_id` 指定 run）；固件目录使用空 stub，`PS_FIX_DEB` 缺省（manifest 标 `ps_fix_deb=absent`）。手动触发示例：

```sh
gh workflow run rootfs.yml
# 或指定输入产物：gh workflow run rootfs.yml -f mesa_run_id=<id> -f kernel_run_id=<id>
```

## 3. 打包 boot 镜像

本设备 LK 要求与原厂等长的 gzip kernel 槽、非空 ramdisk 槽、arm64 Image 头 shim 以及独立 DTB 容器。请使用提供的打包器，不要手写镜像：

```sh
python3 tools/wsl/pack-boot.py \
    --base /path/to/stock-boot.img \
    --image /path/to/ruby-linux-build/arch/arm64/boot/Image \
    --cpio /path/to/initramfs.cpio \
    --dtb /path/to/mt6877-xiaomi-ruby.dtb \
    --out /path/to/images/boot-b.img
```

`pack-boot.py` 会保留原厂 DTB/AVB 尾部与 ramdisk 槽布局；需要时用 `dtbo-wrap.sh` 生成 LK DTBO 容器。内核超出原厂槽容量时使用 `pack-boot-zopfli.py`，参数同上；启用现代桌面功能后 Image 通常超出原厂槽，因此一般使用 `pack-boot-zopfli.py` 打包。

### 开机屏幕标记（蓝屏 / 绿屏）

`pack-boot.py` 嵌入的 shim 会在启动时把 LK 显存（`0x7cdfc000`，大小 `0x9f6e00`）刷成蓝色
（`0xff102030`），搬运内核后再刷成绿色（`0xff00a000`）。正常顺序是 **LK logo → 蓝 → 绿 →
黑底跑码/系统**，每次启动短暂蓝绿屏是正常现象。蓝屏卡住表示 shim 未执行完（搬运/拷贝/
TOPRGU）；绿屏卡住表示已进入内核但早期挂死。设备无外露 UART；可长按电源 10–15s 后进
fastboot 恢复，能在系统内启动时用 `journalctl -b -1` 取证。详见
[compatibility.md](compatibility.md#已知问题与边界)。

参考镜像通过 `--cmdline-append` 传入 bring-up workaround（不可上游）：
`panic=15 pstore clk_ignore_unused mtk_pmic_wrap.skip_init=1 fw_devlink=permissive`，以及可选
诊断参数（`panic_on_rcu_stall=1 softlockup_panic=1 hung_task_panic=1 initcall_debug` 和 ramoops
区域）。对应驱动/处理可上游后应移除这些绕过。

## 4. 刷机与验证

写入前核对序列号并备份原厂分区，保留 A 槽原厂镜像以便恢复：

```sh
fastboot devices | grep <DEVICE_SERIAL>
fastboot flash boot_b /path/to/images/boot-b.img
fastboot flash misc /path/to/images/misc-slot-b.img
fastboot reboot
```

设备启动后 USB NCM 链路为 `192.168.7.2/24`，可用 `tools/wsl/rubyssh.sh` 或 SSH 检查：

```sh
dmesg | grep -Ei 'iommu|panfrost|dsi|ufs|thermal'
cat /sys/class/power_supply/bq28z610-0/temp
```

### 设备访问与 SSH

- **设备侧（`usb0`）**：initramfs 将 `usb0` 设为静态 `192.168.7.2/24`；rootfs 的
  `ruby-usb0-net.sh` 每次启动重复设置同一地址。NetworkManager 配置了
  `unmanaged-devices=interface-name:usb0`。SSH 默认走这条 USB NCM 链路，不走 Wi-Fi。
- **主机侧**：把 USB NCM 网卡（Linux 上的 `enx*` / `usb0`，Windows 上的 NCM/RNDIS 网卡）设为
  静态 `192.168.7.1/24`：

  ```sh
  # Linux 主机示例；<usb-iface> 用 ip link 看到的 NCM 网卡名替换
  sudo ip addr add 192.168.7.1/24 dev <usb-iface>
  sudo ip link set <usb-iface> up
  ```

  Windows 上在 NCM/RNDIS 网卡属性中设置同一 IPv4 与掩码。initramfs 也把 `192.168.7.1` 作为
  `usb0` 的默认网关。
- **SSH 访问**：`root@192.168.7.2`。公开 rootfs 启用 `openssh-server`（22 端口，
  `PermitRootLogin yes`，`PasswordAuthentication yes`）；密码由构建 rootfs 时的环境变量提供
  （`RUBY_USER_PASSWORD`，可选 `RUBY_ROOT_PASSWORD`），仓库不含默认密码。主机密钥由
  `ruby-firstboot.sh` 在首次启动时生成。initramfs 的 dropbear 监听 22 端口，仅接受密码认证。
- **`tools/wsl/rubyssh.sh` 默认值**：`RUBY_HOST=192.168.7.2`、密钥 `RUBY_KEY=~/.ssh/ruby_key`、
  密码 `RUBY_PASS`（密钥被拒时需要）。认证先试密钥，再回落到 `sshpass`；端口先探测 `2222`，
  不通则回落到 `22`（`-r` 强制 2222，`-i` 强制 22）。参考 rootfs 的 OpenSSH 监听 22 端口，
  因此正常情况下走回落端口。
- **设备账户**：`ruby`（UID 1000，sudo）与 `root`；tty1 自动登录桌面会话；NetworkManager
  管理 Wi-Fi（`wlan0`），`usb0` 不交给 NetworkManager。

## 恢复

返回 Android：将原厂 boot 镜像写回 A 槽并刷回原厂 misc 镜像：

```sh
fastboot flash boot_a /path/to/stock-boot_a.img
fastboot flash misc /path/to/misc-slot-a.img
fastboot reboot
```

恢复边界说明：

- 本机 Linux 内 `boot_a`/`boot_b` 分区有写保护，必须通过 `fastboot`（或文档中的恢复流程）写入，
  不能在运行中的系统里直接 `dd`。
- 失败启动（包括蓝/绿屏静默挂死）会消耗 LK 的 A/B 重试计数；保留 A 槽原厂镜像，实验失败后
  重刷对应 `misc-slot-*` 镜像。
- 设备无响应时，长按电源 10–15s 断电，再用音量下 + 电源进 fastboot 刷回 known-good 镜像。
  平台 suspend 未实现，强行 suspend 也可能黑屏，需要同样的恢复步骤。

`tools/win/` 中的脚本实现了序列号检查与回退流程，使用前请调整路径和序列号占位符。
