#!/bin/bash
# Build an Ubuntu 26.04 LTS arm64 rootfs with KDE Plasma Mobile for ruby.
# Run inside WSL as root:
#   MSYS_NO_PATHCONV=1 wsl -d Ubuntu-26.04 -u root -- bash /mnt/c/.../tools/rootfs/build-rootfs.sh
# Optional env:
#   BASE_ONLY=1     bootstrap only and stop
#   SKIP_BOOTSTRAP=1 reuse existing $ROOT
#   SKIP_IMAGE=1    configure rootfs only (no ext4 image)
#   IMG_SIZE=12G    ext4 image logical size
#   OUTDIR=/path/to/images
#   NVRAM_DIR=...   directory containing WIFI and WIFI_CUSTOM NVRAM files
#   KMOD_STAGE=...  staged kernel module tree (OUT or OUT/lib/modules from build-modules.sh)
#   ROOT_PARTUUID=... write PARTUUID= into /etc/fstab (default: LABEL=ruby-rootfs)
set -euo pipefail

SUITE="${SUITE:-resolute}"
ARCH="${ARCH:-arm64}"
MIRROR="${MIRROR:-https://mirrors.ustc.edu.cn/ubuntu}"
BUILD="${BUILD:-/path/to/ruby-rootfs-build}"
ROOT="$BUILD/root"
IMG="$BUILD/ruby-rootfs-26.04-plasma-mobile.img"
OUTDIR="${OUTDIR:-/path/to/images}"
IMG_SIZE="${IMG_SIZE:-12G}"
HERE="$(cd "$(dirname "$0")" && pwd)"
PACKAGES_FILE="$HERE/packages.list"
OVERLAY_DIR="$HERE/overlay"
FIRMWARE_DIR="${FIRMWARE_DIR:-/path/to/ruby-fw}"
# 使用 S8 固化并实机验证过的 wayland staging（含 EGL_KHR_platform_wayland）。
# 旧 /path/to/mesa263-stage.tar.gz 无 Wayland 平台，Qt 客户端会回退软件渲染。
MESA_TAR="${MESA_TAR:-/path/to/mesa263-wayland-stage.tar.gz}"
NVRAM_DIR="${NVRAM_DIR:-}"
KMOD_STAGE="${KMOD_STAGE:-}"
ROOT_PARTUUID="${ROOT_PARTUUID:-}"

export DEBIAN_FRONTEND=noninteractive
unset http_proxy https_proxy all_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY || true

log() { printf '\n===== %s =====\n' "$*"; }
die() { echo "ERROR: $*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "must run as root in WSL"
[ -f "$PACKAGES_FILE" ] || die "missing $PACKAGES_FILE"
[ -d "$OVERLAY_DIR" ] || die "missing $OVERLAY_DIR"

mkdir -p "$BUILD"
exec > >(tee -a "$BUILD/build.log") 2>&1

log "preflight"
env -u http_proxy -u https_proxy -u all_proxy curl -fsSI --max-time 20 "$MIRROR/dists/$SUITE/Release" >/dev/null \
  || die "mirror not reachable: $MIRROR"
echo "mirror=$MIRROR suite=$SUITE arch=$ARCH"
echo "build=$BUILD img_size=$IMG_SIZE"

log "bootstrap Ubuntu Base ($SUITE/$ARCH)"
if [ "${SKIP_BOOTSTRAP:-0}" != 1 ]; then
  rm -rf "$ROOT"
  KEYRING=()
  [ -f /usr/share/keyrings/ubuntu-archive-keyring.gpg ] && KEYRING=(--keyring=/usr/share/keyrings/ubuntu-archive-keyring.gpg)
  mmdebstrap \
    --architectures="$ARCH" \
    --variant=minbase \
    --components=main,restricted,universe,multiverse \
    --include=ca-certificates,apt-utils,locales,tzdata,console-setup,keyboard-configuration,systemd,systemd-sysv,dbus \
    --aptopt='Acquire::ForceIPv4=true' \
    --aptopt='Acquire::Retries=5' \
    --aptopt='Acquire::http::Pipeline-Depth=0' \
    "${KEYRING[@]}" \
    "$SUITE" "$ROOT" "$MIRROR"
fi
[ -x "$ROOT/usr/bin/apt-get" ] || die "bootstrap failed: no apt-get in $ROOT"
echo "bootstrap_ok $(du -sh "$ROOT" | cut -f1)"
if [ "${BASE_ONLY:-0}" = 1 ]; then
  chroot "$ROOT" cat /etc/os-release | head -3
  echo "BASE_ONLY done"
  exit 0
fi

log "configure apt sources in target"
rm -f "$ROOT/etc/apt/sources.list"
mkdir -p "$ROOT/etc/apt/sources.list.d"
cat > "$ROOT/etc/apt/sources.list.d/ubuntu.sources" <<EOF
Types: deb
URIs: $MIRROR
Suites: $SUITE $SUITE-updates $SUITE-security
Components: main restricted universe multiverse
Architectures: $ARCH
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
EOF

log "mount chroot pseudo-filesystems"
mkdir -p "$ROOT/proc" "$ROOT/sys" "$ROOT/dev/pts" "$ROOT/tmp"
cleanup_mounts() {
  for d in dev/pts dev proc sys; do umount "$ROOT/$d" 2>/dev/null || true; done
}
trap cleanup_mounts EXIT
mount -t proc proc "$ROOT/proc"
mount -t sysfs sysfs "$ROOT/sys"
mount --bind /dev "$ROOT/dev"
mount --bind /dev/pts "$ROOT/dev/pts" 2>/dev/null || true

log "apt update in target"
chroot "$ROOT" apt-get -o Acquire::ForceIPv4=true -o Acquire::Retries=5 -o Acquire::http::Pipeline-Depth=0 update
chroot "$ROOT" apt-get clean
rm -rf "$ROOT"/var/cache/apt/archives/partial/* 2>/dev/null || true

log "install desktop package set"
# falkon's postinst assumes /usr/share/qt5 exists (Ubuntu 26.04 packaging bug).
mkdir -p "$ROOT/usr/share/qt5"
if [ "${SKIP_INSTALL:-0}" = 1 ]; then
  echo "SKIP_INSTALL=1"
elif [ "${DRY_RUN:-0}" = 1 ]; then
  grep -vE '^\s*(#|$)' "$PACKAGES_FILE" | xargs chroot "$ROOT" \
    apt-get install -s --no-install-recommends -o Acquire::ForceIPv4=true 2>&1 | tail -25
  echo "DRY_RUN done"
  exit 0
else
  grep -vE '^\s*(#|$)' "$PACKAGES_FILE" | xargs chroot "$ROOT" \
    apt-get install -y --no-install-recommends \
      -o Acquire::ForceIPv4=true -o Acquire::Retries=5 -o Acquire::http::Pipeline-Depth=0
fi

# Patched plasma-settings 25.12.0 (backport of upstream 64044187b3:
# ModulesModel childrenList UB + invalid data() row check). L11-8.
PS_FIX_DEB="${PS_FIX_DEB:-/path/to/plasma-settings-rubyfix.deb}"
if [ -f "$PS_FIX_DEB" ]; then
  log "install patched plasma-settings"
  cp "$PS_FIX_DEB" "$ROOT/tmp/plasma-settings-rubyfix.deb"
  chroot "$ROOT" dpkg -i /tmp/plasma-settings-rubyfix.deb \
    || die "patched plasma-settings install failed"
  chroot "$ROOT" apt-mark hold plasma-settings >/dev/null 2>&1 || true
  rm -f "$ROOT/tmp/plasma-settings-rubyfix.deb"
else
  log "WARN: missing $PS_FIX_DEB; plasma-settings remains unpatched (L11-8)"
fi

log "apply ruby overlay"
cp -a "$OVERLAY_DIR"/. "$ROOT"/
# /mnt/c drvfs reports every entry as 0777 owned by the WSL user; cp -a then
# overwrites /etc, /usr and / with those modes. Normalize everything that came
# from the overlay back to root:root before the chmod +x list below.
( cd "$OVERLAY_DIR" && find . -mindepth 1 -printf '%y %P\n' ) | while read -r t rel; do
  chown 0:0 "$ROOT/$rel"
  if [ "$t" = d ]; then chmod 755 "$ROOT/$rel"; else chmod 644 "$ROOT/$rel"; fi
done
chown 0:0 "$ROOT"
chmod 755 "$ROOT"
chmod 755 "$ROOT/usr/local/sbin/ruby-usb-gadget.sh" \
          "$ROOT/usr/local/sbin/ruby-firstboot.sh" \
          "$ROOT/usr/local/sbin/ruby-nvram-import.sh" \
          "$ROOT/usr/local/sbin/ruby-regdom-cn.sh" \
          "$ROOT/usr/local/sbin/ruby-usb0-net.sh" \
          "$ROOT/usr/local/bin/ruby-plasma-mobile-session" \
          "$ROOT/usr/local/bin/ruby-plasma-desktop-session"

log "install Mesa 26.3.2 staging"
[ -f "$MESA_TAR" ] || die "missing Mesa staging tar: $MESA_TAR"
rm -rf "$ROOT/opt/mesa263/usr.bak-oldgpu" "$ROOT/opt/plasma-settings-old"
mkdir -p "$ROOT/opt/mesa263"
tar -xzf "$MESA_TAR" -C "$ROOT/opt/mesa263"
chown -R 0:0 "$ROOT/opt/mesa263"
ln -sf ../libgallium-26.3.2.so "$ROOT/opt/mesa263/usr/lib/aarch64-linux-gnu/gbm/libgallium_gbm.so"
ln -sf ../libgallium-26.3.2.so "$ROOT/opt/mesa263/usr/lib/aarch64-linux-gnu/gbm/libgallium-26.3.2_gbm.so"
cat > "$ROOT/opt/mesa263/mesa.json" <<'EOF'
{
  "file_format_version": "1.0.0",
  "ICD": {
    "library_path": "/opt/mesa263/usr/lib/aarch64-linux-gnu/libEGL_mesa.so.0"
  }
}
EOF

# Qt 6.10 在桌面 GL 构建下把 DefaultRenderableType 映射为 EGL_OPENGL_BIT；
# panfrost 只有 GLES config，导致 eglChooseConfig 失败（白窗）。
# 该 shim 在 GL 选不到 config 时回退 ES2/ES3。见 L11 记录 §13。
log "install Qt EGL GL->ES fallback shim"
SHIM_SRC="$HERE/shim/egl-gl-es-fallback.c"
SHIM_CC="${SHIM_CC:-aarch64-linux-gnu-gcc}"
[ -f "$SHIM_SRC" ] || die "missing EGL fallback shim source: $SHIM_SRC"
command -v "$SHIM_CC" >/dev/null || die "missing cross compiler: $SHIM_CC"
mkdir -p "$ROOT/usr/local/lib/ruby" "$ROOT/usr/local/src"
"$SHIM_CC" -shared -fPIC -O2 -o "$ROOT/usr/local/lib/ruby/libegl-gl-es-fallback.so" "$SHIM_SRC" -ldl
install -m 644 "$SHIM_SRC" "$ROOT/usr/local/src/egl-gl-es-fallback.c"

# KWin/startplasma start some helpers with a sanitized environment
# (plasma-keyboard, kcminit); wrap them so the Mesa staging stack and EGL
# fallback shim still apply.
for helper in plasma-keyboard kcminit; do
  H="$ROOT/usr/bin/$helper"
  if [ -x "$H" ] && [ ! -e "$H.real" ]; then
    mv "$H" "$H.real"
    install -m 755 "$HERE/qt-helper-wrapper.sh" "$H"
  fi
done

# kscreenlocker_greet renders a black greeter on panfrost in the GPU path;
# force Qt Quick software rendering for the static lockscreen UI.
for LOCK in "$ROOT/usr/lib/aarch64-linux-gnu/libexec/kscreenlocker_greet" \
            "$ROOT/usr/libexec/kscreenlocker_greet"; do
  if [ -x "$LOCK" ] && [ ! -e "$LOCK.real" ]; then
    mv "$LOCK" "$LOCK.real"
    install -m 755 "$HERE/kscreenlocker-greet-wrapper.sh" "$LOCK"
  fi
done

log "install WiFi firmware"
[ -d "$FIRMWARE_DIR" ] || die "missing firmware dir: $FIRMWARE_DIR"
mkdir -p "$ROOT/lib/firmware/mediatek/mt6895" "$ROOT/data/nvram/APCFG/APRDEB"
cp -a "$FIRMWARE_DIR"/. "$ROOT/lib/firmware/"
if [ -n "$NVRAM_DIR" ] && [ -d "$NVRAM_DIR" ]; then
  for f in WIFI WIFI_CUSTOM; do
    if [ -f "$NVRAM_DIR/$f" ]; then
      cp -f "$NVRAM_DIR/$f" "$ROOT/lib/firmware/mediatek/mt6895/$f"
      cp -f "$NVRAM_DIR/$f" "$ROOT/data/nvram/APCFG/APRDEB/$f"
      echo "nvram: $f"
    fi
  done
else
  echo "WARNING: NVRAM_DIR not set; /lib/firmware/mediatek/mt6895/WIFI is missing."
  echo "         Set NVRAM_DIR (containing WIFI and WIFI_CUSTOM) or copy after first boot."
fi

log "basic system configuration"
# Optional kernel module metadata tree (contains <release>/modules.builtin etc.)
# staged from the matching kernel build; required for modprobe of =y drivers.
if [ -n "$KMOD_STAGE" ] && [ -d "$KMOD_STAGE" ]; then
  log "install kernel module metadata from $KMOD_STAGE"
  mkdir -p "$ROOT/lib/modules"
  if [ -d "$KMOD_STAGE/lib/modules" ]; then
    cp -a "$KMOD_STAGE/lib/modules"/. "$ROOT/lib/modules"/
  else
    cp -a "$KMOD_STAGE"/. "$ROOT/lib/modules"/
  fi
  chown -R 0:0 "$ROOT/lib/modules"
fi
echo ruby > "$ROOT/etc/hostname"
cat > "$ROOT/etc/fstab" <<'EOF'
# ruby rootfs
EOF
if [ -n "$ROOT_PARTUUID" ]; then
  echo "PARTUUID=$ROOT_PARTUUID / ext4 defaults,noatime 0 1" >> "$ROOT/etc/fstab"
else
  echo "LABEL=ruby-rootfs / ext4 defaults,noatime 0 1" >> "$ROOT/etc/fstab"
fi
chmod 644 "$ROOT/etc/fstab"
if [ -f "$ROOT/etc/bluetooth/main.conf" ]; then
  sed -i 's/^#\?AutoEnable=.*/AutoEnable=false/' "$ROOT/etc/bluetooth/main.conf"
  grep -q '^AutoEnable=' "$ROOT/etc/bluetooth/main.conf" || \
    sed -i '/^\[Policy\]/a AutoEnable=false' "$ROOT/etc/bluetooth/main.conf"
fi
cat > "$ROOT/etc/hosts" <<'EOF'
127.0.0.1 localhost ruby
::1 localhost ip6-localhost ip6-loopback
EOF
ln -sf /usr/share/zoneinfo/Asia/Shanghai "$ROOT/etc/localtime"
echo "Asia/Shanghai" > "$ROOT/etc/timezone"
cat > "$ROOT/etc/default/locale" <<'EOF'
LANG=zh_CN.UTF-8
LANGUAGE=zh_CN:en_US
LC_ALL=
EOF
chroot "$ROOT" locale-gen zh_CN.UTF-8 en_US.UTF-8 >/dev/null
chroot "$ROOT" update-locale LANG=zh_CN.UTF-8 2>/dev/null || true

# user and passwords (bring-up credentials; change for production)
for g in sudo netdev audio video render input plugdev; do chroot "$ROOT" groupadd -f "$g" 2>/dev/null || true; done
if ! chroot "$ROOT" id ruby >/dev/null 2>&1; then
  chroot "$ROOT" useradd -m -u 1000 -s /bin/bash -G sudo,netdev,audio,video,render,input,plugdev ruby
fi
echo "ruby:${RUBY_USER_PASSWORD:?set RUBY_USER_PASSWORD}" | chroot "$ROOT" chpasswd
echo "root:${RUBY_ROOT_PASSWORD:-${RUBY_USER_PASSWORD:?set RUBY_USER_PASSWORD}}" | chroot "$ROOT" chpasswd

# tty1 autologin starts Plasma Mobile directly; SDDM's Wayland greeter holds
# DRM master on this single-display device and makes session KWin fail.
cat > "$ROOT/home/ruby/.bash_profile" <<'EOF'
if [ -z "$WAYLAND_DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ] && [ -x /usr/local/bin/ruby-plasma-mobile-session ]; then
  exec /usr/local/bin/ruby-plasma-mobile-session
fi
EOF
chown 1000:1000 "$ROOT/home/ruby/.bash_profile"
chmod 644 "$ROOT/home/ruby/.bash_profile"

# Qt apps started as systemd user services need the EGL fallback shim too.
mkdir -p "$ROOT/home/ruby/.config/environment.d"
printf 'LD_PRELOAD=/usr/local/lib/ruby/libegl-gl-es-fallback.so\n' \
  > "$ROOT/home/ruby/.config/environment.d/50-ruby-qt-egl.conf"
chmod 644 "$ROOT/home/ruby/.config/environment.d/50-ruby-qt-egl.conf"
HOMESRC="$HERE/plasma-mobile-homescreen-appletsrc"
if [ -f "$HOMESRC" ]; then
  install -m 600 -o 1000 -g 1000 "$HOMESRC" \
    "$ROOT/home/ruby/.config/plasma-org.kde.plasma.mobileshell-appletsrc"
fi
chown -R 1000:1000 "$ROOT/home/ruby/.config"

# bring-up ssh access
sed -i -E 's/^#?PermitRootLogin .*/PermitRootLogin yes/; s/^#?PasswordAuthentication .*/PasswordAuthentication yes/' "$ROOT/etc/ssh/sshd_config" 2>/dev/null || true

log "session wiring"
MOBILE_DESKTOP="$ROOT/usr/share/wayland-sessions/plasma-mobile.desktop"
if [ -f "$MOBILE_DESKTOP" ]; then
  sed -i -E 's|^Exec=.*|Exec=/usr/local/bin/ruby-plasma-mobile-session|; s|^TryExec=.*|TryExec=/usr/local/bin/ruby-plasma-mobile-session|' "$MOBILE_DESKTOP"
fi
DESKTOP_DESKTOP="$ROOT/usr/share/wayland-sessions/plasma.desktop"
if [ -f "$DESKTOP_DESKTOP" ]; then
  sed -i -E 's|^Exec=.*|Exec=/usr/local/bin/ruby-plasma-desktop-session|; s|^TryExec=.*|TryExec=/usr/local/bin/ruby-plasma-desktop-session|' "$DESKTOP_DESKTOP"
fi

log "enable services"
chroot "$ROOT" systemctl enable systemd-udevd-control.socket systemd-udevd-kernel.socket >/dev/null 2>&1 || true
chroot "$ROOT" systemctl enable l7-udev-trigger.service ruby-usb-gadget.service ruby-firstboot.service ruby-nvram-import.service ruby-usb0-net.service ruby-regdom-cn.service >/dev/null 2>&1 || true
chroot "$ROOT" systemctl enable NetworkManager.service ssh.service systemd-timesyncd.service systemd-resolved.service >/dev/null 2>&1 || true
rm -f "$ROOT/etc/systemd/system/network-online.target.wants/systemd-networkd-wait-online.service"
ln -sf /dev/null "$ROOT/etc/systemd/system/systemd-networkd-wait-online.service"
rm -f "$ROOT/etc/systemd/system/display-manager.service"
ln -sf /dev/null "$ROOT/etc/systemd/system/sddm.service"
mkdir -p "$ROOT/etc/systemd/system/getty.target.wants"
ln -sf /usr/lib/systemd/system/getty@.service "$ROOT/etc/systemd/system/getty.target.wants/getty@tty1.service"
chmod 644 "$ROOT"/etc/systemd/system/ruby-*.service "$ROOT"/etc/systemd/logind.conf.d/*.conf "$ROOT"/etc/systemd/system/getty@tty1.service.d/autologin.conf "$ROOT"/etc/systemd/user/*/*.conf 2>/dev/null || true
chroot "$ROOT" ldconfig >/dev/null 2>&1 || true
chroot "$ROOT" systemctl set-default multi-user.target >/dev/null 2>&1 || true
chroot "$ROOT" systemctl daemon-reload >/dev/null 2>&1 || true

log "cleanup image identity and caches"
chroot "$ROOT" apt-get clean
rm -rf "$ROOT"/var/lib/apt/lists/* "$ROOT"/var/cache/apt/* "$ROOT"/tmp/* "$ROOT"/var/tmp/* 2>/dev/null || true
rm -f "$ROOT"/etc/machine-id "$ROOT"/var/lib/dbus/machine-id "$ROOT"/etc/ssh/ssh_host_* 2>/dev/null || true
rm -f "$ROOT/var/lib/ruby-firstboot.done" "$ROOT/var/lib/ruby-nvram-import.done" 2>/dev/null || true
rm -f "$ROOT/lib/firmware/mediatek/mt6895/WIFI" "$ROOT/lib/firmware/mediatek/mt6895/WIFI_CUSTOM" \
      "$ROOT/lib/firmware/mediatek/mt6895/BT_Addr" 2>/dev/null || true
rm -f "$ROOT/data/nvram/APCFG/APRDEB/WIFI" "$ROOT/data/nvram/APCFG/APRDEB/WIFI_CUSTOM" \
      "$ROOT/data/nvram/APCFG/APRDEB/BT_Addr" 2>/dev/null || true
rm -rf "$ROOT"/var/log/ruby-* 2>/dev/null || true

# mmdebstrap may leave the root dir owned by the build user; rsync -a would
# propagate that to the image root inode, breaking systemd-tmpfiles' unsafe
# path check (and Xwayland's /tmp/.X11-unix creation).
chown 0:0 "$ROOT"
chmod 755 "$ROOT"

cleanup_mounts
trap - EXIT
du -sh "$ROOT"
echo "rootfs_ready"

log "verify and write manifest"
EXPECT_PARTUUID="$ROOT_PARTUUID" VERIFY_LOG_OUT="$BUILD/verify-rootfs.log" \
  bash "$HERE/build-manifest.sh" "$ROOT" "$BUILD/rootfs-manifest.txt"

if [ "${SKIP_IMAGE:-0}" = 1 ]; then
  echo "SKIP_IMAGE done"
  exit 0
fi

log "create ext4 image"
rm -f "$IMG"
truncate -s "$IMG_SIZE" "$IMG"
mkfs.ext4 -F -L ruby-rootfs -E lazy_itable_init=0 "$IMG"
mkdir -p "$BUILD/mnt"
mount -o loop "$IMG" "$BUILD/mnt"
rsync -aHAX --numeric-ids \
  --exclude='/proc/*' --exclude='/sys/*' --exclude='/dev/*' \
  "$ROOT"/ "$BUILD/mnt"/
sync
umount "$BUILD/mnt"
e2fsck -f -y "$IMG"
resize2fs -M "$IMG"
tune2fs -c 0 -i 0 -L ruby-rootfs "$IMG"
echo "image_size=$(du -h "$IMG" | cut -f1)"

log "compress and publish"
mkdir -p "$OUTDIR"
BASE="ruby-rootfs-26.04-plasma-mobile-$(date +%Y%m%d)"
zstd -T0 -12 -f "$IMG" -o "$OUTDIR/$BASE.img.zst"
sha256sum "$IMG" > "$OUTDIR/$BASE.img.sha256"
sha256sum "$OUTDIR/$BASE.img.zst" >> "$OUTDIR/$BASE.img.sha256"
ls -lh "$IMG" "$OUTDIR/$BASE.img.zst" "$OUTDIR/$BASE.img.sha256"
echo "BUILD_DONE"
