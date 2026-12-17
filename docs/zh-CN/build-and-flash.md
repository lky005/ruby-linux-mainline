# 构建与刷机

[English](../en/build-and-flash.md)

请先阅读 [safety.md](safety.md)。以下命令使用占位符，请替换为本机路径与设备标识。

## 依赖

- Linux 主机或 WSL2，带 arm64 交叉工具链（`aarch64-linux-gnu-gcc`）、`make`、`dtc`、`python3`、`git`。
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
```

公开仓 CI 使用同一流程：`.github/workflows/kernel.yml` 在 `ubuntu-26.04`（x86_64 交叉编译）构建 `Image` 与 `ruby` DTB；`.github/workflows/mesa.yml` 在 `ubuntu-26.04-arm` 上原生构建 Mesa 26.3.2 并应用 `patches/s8-mesa/0001`。原厂 connectivity G0 栈未纳入本公开仓（见 [compatibility.md](compatibility.md)），Wi-Fi/蓝牙仅在本地私有构建中验证。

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

可选变量（`BASE_ONLY`、`SKIP_BOOTSTRAP`、`SKIP_IMAGE`、`MESA_TAR`、`PS_FIX_DEB` 等）见脚本头部注释。固件与 NVRAM 数据需来自设备或匹配的原厂固件包。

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

`pack-boot.py` 会保留原厂 DTB/AVB 尾部与 ramdisk 槽布局；需要时用 `dtbo-wrap.sh` 生成 LK DTBO 容器。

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

## 恢复

返回 Android：将原厂 boot 镜像写回 A 槽并刷回原厂 misc 镜像：

```sh
fastboot flash boot_a /path/to/stock-boot_a.img
fastboot flash misc /path/to/misc-slot-a.img
fastboot reboot
```

`tools/win/` 中的脚本实现了序列号检查与回退流程，使用前请调整路径和序列号占位符。
