# Build and flash

[中文](../zh-CN/build-and-flash.md)

Read [safety.md](safety.md) first. Commands below use placeholders; replace them with paths and identifiers for your environment.

## Prerequisites

- Linux host or WSL2 with an arm64 cross toolchain (`aarch64-linux-gnu-gcc`), `make`, `dtc`, `python3`, `git` and `kmod` (`depmod`/`modinfo`); optional `zopfli` for `pack-boot-zopfli.py`.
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

# Build the loadable modules and stage /lib/modules/<release>.
SRC="$PWD" B=/path/to/ruby-linux-build OUT=/path/to/modules \
    bash /path/to/ruby-linux/tools/kernel/build-modules.sh
```

The staged module tree (`/path/to/modules/lib/modules/<release>`) must be installed under
`/lib/modules/` in the target rootfs so `modprobe` can load FUSE, bridge/VLAN,
binfmt_misc, conntrack/NAT and the iptables filter modules. The `ruby-modules-<release>.tar.gz`
archive root is `lib/modules/<release>/`, so extract it at `/` (not `/lib/modules/`):

```sh
sudo tar -xzf ruby-modules-<release>.tar.gz -C /
```

`tools/rootfs/build-rootfs.sh` accepts `KMOD_STAGE=/path/to/modules` (or
`/path/to/modules/lib/modules`) for this. Built-in ZRAM, PSI, userfaultfd, nftables
core, VETH and socket diagnostics work without the module tree.

Public CI runs the same flow: `.github/workflows/kernel.yml` cross-compiles `Image`, the
`ruby` DTB and the loadable modules on `ubuntu-26.04` (x86_64), and uploads `Image`, the DTB
and `ruby-modules-<release>.tar.gz`; `.github/workflows/mesa.yml` builds Mesa 26.3.2 with
`patches/s8-mesa/0001` natively on `ubuntu-26.04-arm`. The vendor connectivity G0 stack is not
included in this public repository (see [compatibility.md](compatibility.md)); Wi-Fi/Bluetooth
are verified only in a local private build.

Build configuration: `tools/kernel/ruby.config` enables the MCUPM CPU DVFS options
(`CONFIG_MTK_MBOX`, `CONFIG_MTK_TINYSYS_IPI`, `CONFIG_MTK_MCUPM`, `CONFIG_MTK_MCUPM_CPUFREQ`),
aligned with the reference build; the MCUPM firmware is loaded by the bootloader, so a kernel
built from the public fragment includes CPU frequency scaling. It also enables the modern
desktop features (ZRAM/zstd, PSI, userfaultfd, binfmt_misc, FUSE/bridge/VLAN,
nftables/iptables/conntrack, socket diagnostics) without adding kernel patches. Because the LK
kernel slot is fixed-size, the larger networking/filesystem helpers are built as loadable
modules instead of built-in. The vendor Wi-Fi/Bluetooth stack is not in this repository;
`CONFIG_MTK_COMBO*`, `CONFIG_MTK_BTIF` and `CONFIG_MTK_COMBO_BT` stay commented out in the
fragment (default off) and only take effect if you add that stack externally and uncomment
them. See [compatibility.md](compatibility.md#known-issues-and-boundaries).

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

See the script headers for optional variables such as `BASE_ONLY`, `SKIP_BOOTSTRAP`, `SKIP_IMAGE`, `MESA_TAR`, `PS_FIX_DEB`, `KMOD_STAGE` and `ROOT_PARTUUID`. The `/etc/fstab` root entry defaults to `LABEL=ruby-rootfs` (matching the volume label set by `make-image.sh` and the initramfs `findfs`); pass `ROOT_PARTUUID` to write a `PARTUUID=` entry instead. `KMOD_STAGE` points to the staged `/lib/modules` tree from `tools/kernel/build-modules.sh` and provides module metadata for built-in drivers. Firmware and NVRAM data must come from the device or a matching stock firmware package.

After cleanup, `build-rootfs.sh` runs `verify-rootfs.sh` automatically and writes `$BUILD/rootfs-manifest.txt` (relative paths and hashes only, for local/CI comparison); the check expects `KMOD_STAGE` to provide `modules.builtin`/`modules.dep` (module metadata for built-in drivers such as zram/nf_tables). The checks can also be run standalone:

```sh
bash tools/rootfs/verify-rootfs.sh /path/to/rootfs-root
bash tools/rootfs/build-manifest.sh /path/to/rootfs-root /path/to/rootfs-manifest.txt
bash tools/ci/rootfs-lint.sh   # static gate, no rootfs build
```

`rootfs-lint.sh` covers shell syntax, shellcheck, LF line endings, executable bits and `privacy-scan.sh` (which prints only `file:line` and a rule id, never the matched text). The GitHub Actions `rootfs` workflow runs the same gate when `tools/rootfs/**` or `tools/ci/**` changes.

Cloud build: the `build` job in the `rootfs` workflow runs only on manual `workflow_dispatch`, uses `ubuntu-26.04-arm`, builds the rootfs tree with `SKIP_IMAGE=1` and uploads the `ruby-rootfs-26.04-plasma-mobile` artifact (`rootfs.tar.zst` + `rootfs-manifest.txt`). It also uploads a plain-text `ruby-rootfs-logs` artifact (`build.log`, `verify-rootfs.log`, `rootfs-manifest.txt`) and writes `verify_rc`/`identity_clean`/`modules_builtin`/`SUMMARY` to the job summary. It uses the latest successful `mesa` / `kernel` workflow artifacts as `MESA_TAR` and `KMOD_STAGE` by default (or pass `mesa_run_id` / `kernel_run_id`); the firmware directory is an empty stub and `PS_FIX_DEB` is absent (manifest records `ps_fix_deb=absent`). Example:

```sh
gh workflow run rootfs.yml
# or pin input artifacts: gh workflow run rootfs.yml -f mesa_run_id=<id> -f kernel_run_id=<id>
```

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

`pack-boot.py` preserves the stock DTB/AVB tail and ramdisk slot layout; `dtbo-wrap.sh` creates the LK DTBO container when required. When the kernel payload exceeds the stock-sized slot, use `pack-boot-zopfli.py` with the same arguments; with the modern desktop features enabled the Image normally exceeds the stock slot, so `pack-boot-zopfli.py` is the usual packer.

### Boot screen markers

The shim embedded by `pack-boot.py` paints the LK framebuffer (`0x7cdfc000`, size `0x9f6e00`) solid
blue (`0xff102030`) when it starts and solid green (`0xff00a000`) after relocating the kernel. The
normal sequence is **LK logo → blue → green → boot console (black)**; a short blue/green flash on
every boot is expected. A stuck blue screen means the shim did not finish (relocation/copy/TOPRGU);
a stuck green screen means the kernel was entered but hung early. There is no externally accessible
UART; recover by a 10–15 s power press and fastboot, and capture `journalctl -b -1` when the system
boots far enough. See [compatibility.md](compatibility.md#known-issues-and-boundaries).

The reference images pass bring-up cmdline workarounds through `--cmdline-append` (not upstreamable):
`panic=15 pstore clk_ignore_unused mtk_pmic_wrap.skip_init=1 fw_devlink=permissive` plus optional
diagnostic options (`panic_on_rcu_stall=1 softlockup_panic=1 hung_task_panic=1 initcall_debug`
and a ramoops region). Remove these once the corresponding drivers/handling are upstreamable.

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

### Device access and SSH

- **Device side (`usb0`)**: the initramfs sets `usb0` to static `192.168.7.2/24`; the rootfs service
  `ruby-usb0-net.sh` applies the same address on every boot. NetworkManager is configured with
  `unmanaged-devices=interface-name:usb0`. SSH uses this USB NCM link, not Wi-Fi.
- **Host side**: configure the USB NCM interface (Linux `enx*` / `usb0`, Windows NCM/RNDIS adapter)
  to static `192.168.7.1/24`:

  ```sh
  # Linux host example; replace <usb-iface> with the NCM interface shown by `ip link`
  sudo ip addr add 192.168.7.1/24 dev <usb-iface>
  sudo ip link set <usb-iface> up
  ```

  On Windows, set the same IPv4 address and mask on the NCM/RNDIS network adapter. The initramfs
  also uses `192.168.7.1` as the default gateway over `usb0`.
- **SSH access**: `root@192.168.7.2`. The public rootfs enables `openssh-server` on port 22
  (`PermitRootLogin yes`, `PasswordAuthentication yes`); passwords are supplied at rootfs build time
  (`RUBY_USER_PASSWORD`, optional `RUBY_ROOT_PASSWORD`), and no default password is shipped. Host
  keys are regenerated on first boot by `ruby-firstboot.sh`. The initramfs dropbear listens on
  port 22 and accepts password authentication only.
- **`tools/wsl/rubyssh.sh` defaults**: `RUBY_HOST=192.168.7.2`, key `RUBY_KEY=~/.ssh/ruby_key`,
  password `RUBY_PASS` (required when no key is accepted). It tries the key first and then falls
  back to `sshpass`; the port is auto-selected by probing `2222` first and falling back to `22`
  (`-r` forces 2222, `-i` forces 22). On the reference rootfs OpenSSH listens on port 22, so the
  fallback port is the normal path.
- **Device accounts**: `ruby` (UID 1000, sudo) and `root`; tty1 autologin is enabled for the
  desktop session; NetworkManager manages Wi-Fi (`wlan0`) and excludes `usb0`.

## Recovery

To return to Android, flash the stock boot image back to slot A and the stock misc image:

```sh
fastboot flash boot_a /path/to/stock-boot_a.img
fastboot flash misc /path/to/misc-slot-a.img
fastboot reboot
```

Notes on recovery boundaries:

- Boot partitions (`boot_a`/`boot_b`) are write-protected from Linux on this unit; use `fastboot`
  (or the documented recovery flow), not `dd` from the running system.
- Failed boots, including silent blue/green hangs, consume the LK A/B retry counter. Keep slot A
  stock and reflash the matching `misc-slot-*` image after failed experiments.
- If the device is unresponsive, hold the power key for 10–15 s, then enter fastboot with
  volume-down + power and flash a known-good image. Platform suspend is not implemented; forcing
  suspend can cause a black screen requiring the same recovery.

The helper scripts in `tools/win/` implement the serial check and revert flow. Adjust paths and the serial placeholder before use.
