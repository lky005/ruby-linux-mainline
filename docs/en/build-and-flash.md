# Build and flash

[中文](../zh-CN/build-and-flash.md)

Read [safety.md](safety.md) first. Commands below use placeholders; replace them with paths and identifiers for your environment.

## Prerequisites

- Linux host or WSL2 with an arm64 cross toolchain (`aarch64-linux-gnu-gcc`), `make`, `dtc`, `python3`, `git`.
- Linux 7.3.7 source tree (`v7.3.7` tag).
- A stock boot image and partition backup for the exact device variant.
- `fastboot` and a USB connection for flashing.
- Rootfs build additionally needs debootstrap/mmdebstrap and the package list in `tools/rootfs/packages.list`; firmware/NVRAM files are device-specific and not included.

## 1. Build the kernel and DTB

```sh
git clone --depth 1 --branch v7.3.7 <linux-stable-url> /path/to/ruby-linux-src
cd /path/to/ruby-linux-src

# Apply the public patch series in the explicit order from patches/series.order.
while IFS= read -r rel; do
    [ -z "$rel" ] && continue
    git apply --whitespace=nowarn "/path/to/ruby-linux/patches/$rel"
done < /path/to/ruby-linux/patches/series.order

# Merge the configuration fragment.
./scripts/kconfig/merge_config.sh -m -O /path/to/ruby-linux-build \
    arch/arm64/configs/defconfig /path/to/ruby-linux/tools/kernel/ruby.config
make O=/path/to/ruby-linux-build ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- olddefconfig

# Build Image and the ruby DTB.
make O=/path/to/ruby-linux-build ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    -j"$(nproc)" Image
make O=/path/to/ruby-linux-build ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    DTC_FLAGS="-@" -j"$(nproc)" mediatek/mt6877-xiaomi-ruby.dtb
```

Public CI runs the same flow: `.github/workflows/kernel.yml` cross-compiles `Image` and the `ruby` DTB on `ubuntu-26.04` (x86_64), and `.github/workflows/mesa.yml` builds Mesa 26.3.2 with `patches/s8-mesa/0001` natively on `ubuntu-26.04-arm`. The vendor connectivity G0 stack is not included in this public repository (see [compatibility.md](compatibility.md)); Wi-Fi/Bluetooth are verified only in a local private build.

Validate a single DTB and the bindings before flashing:

```sh
make O=/path/to/ruby-linux-build ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    CHECK_DTBS=y mediatek/mt6877-xiaomi-ruby.dtb
bash /path/to/ruby-linux/tools/kernel/gate-a.sh
```

## 2. Build initramfs and rootfs

The standard rootfs is Ubuntu 26.04 + Plasma Mobile. The build scripts in `tools/rootfs/` read paths from environment variables and require passwords to be provided explicitly:

```sh
export RUBY_USER_PASSWORD='<set-a-password>'
export OUTDIR=/path/to/images
bash /path/to/ruby-linux/tools/rootfs/build-rootfs.sh
bash /path/to/ruby-linux/tools/rootfs/make-image.sh
```

See the script headers for optional variables such as `BASE_ONLY`, `SKIP_BOOTSTRAP`, `SKIP_IMAGE`, `MESA_TAR` and `PS_FIX_DEB`. Firmware and NVRAM data must come from the device or a matching stock firmware package.

## 3. Pack the boot image

The LK bootloader requires a stock-sized gzip kernel slot, a non-empty ramdisk slot, an arm64 Image header shim and a standalone DTB wrapper. Use the provided packer rather than hand-building the image:

```sh
python3 tools/wsl/pack-boot.py \
    --base /path/to/stock-boot.img \
    --image /path/to/ruby-linux-build/arch/arm64/boot/Image \
    --cpio /path/to/initramfs.cpio \
    --dtb /path/to/mt6877-xiaomi-ruby.dtb \
    --out /path/to/images/boot-b.img
```

`pack-boot.py` preserves the stock DTB/AVB tail and ramdisk slot layout; `dtbo-wrap.sh` creates the LK DTBO container when required.

## 4. Flash and verify

Before writing, verify the serial and back up the stock partitions. Keep slot A stock for recovery:

```sh
fastboot devices | grep <DEVICE_SERIAL>
fastboot flash boot_b /path/to/images/boot-b.img
fastboot flash misc /path/to/images/misc-slot-b.img
fastboot reboot
```

On the running device, the USB NCM link uses `192.168.7.2/24`. Use `tools/wsl/rubyssh.sh` or plain SSH to inspect the system:

```sh
dmesg | grep -Ei 'iommu|panfrost|dsi|ufs|thermal'
cat /sys/class/power_supply/bq28z610-0/temp
```

## Recovery

To return to Android, flash the stock boot image back to slot A and the stock misc image:

```sh
fastboot flash boot_a /path/to/stock-boot_a.img
fastboot flash misc /path/to/misc-slot-a.img
fastboot reboot
```

The helper scripts in `tools/win/` implement the serial check and revert flow. Adjust paths and the serial placeholder before use.
