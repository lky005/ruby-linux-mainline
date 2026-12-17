#!/bin/bash
# Build the L11-8 patched plasma-settings (backport of upstream 64044187b3)
# from the v25.12.0 tarball and produce an arm64 .deb on the live device.
# Run from Windows:
#   MSYS_NO_PATHCONV=1 wsl -d Ubuntu-26.04 -- bash .../l11-build-settings-patched.sh
# Env: PS_TARBALL_URL (default GitHub v25.12.0), INSTALL=1 to install directly,
#      PROXY=http://127.0.0.1:7890 for GitHub downloads.
set -euo pipefail
export SSHPASS="${RUBY_PASS:?set RUBY_PASS}"
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
URL="${PS_TARBALL_URL:-https://github.com/KDE/plasma-settings/archive/refs/tags/v25.12.0.tar.gz}"
PATCH="$REPO/patches/l11/plasma-settings-25.12.0-childrenlist-ub.patch"
SSH="sshpass -e ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=8 root@192.168.7.2"
SCP="sshpass -e scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
echo "fetching $URL"
if [ -n "${PROXY:-}" ]; then
  https_proxy="$PROXY" http_proxy="$PROXY" curl -fsSL "$URL" | tar -xz -C "$WORK"
else
  curl -fsSL "$URL" | tar -xz -C "$WORK"
fi
SRC=$(find "$WORK" -maxdepth 1 -mindepth 1 -type d -name 'plasma-settings-*' | head -1)
[ -n "$SRC" ] || { echo "source dir not found"; exit 1; }
echo "applying $PATCH"
patch -d "$SRC" -p1 < "$PATCH"
TAR="$WORK/plasma-settings-25.12.0-patched.tar.gz"
tar -czf "$TAR" -C "$WORK" "$(basename "$SRC")"

$SCP "$TAR" root@192.168.7.2:/tmp/plasma-settings-25.12.0-patched.tar.gz
$SSH 'bash -s' <<'REMOTE'
set -e
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
  cmake ninja-build extra-cmake-modules gettext qt6-base-dev qt6-declarative-dev \
  libkf6coreaddons-dev libkf6dbusaddons-dev libkf6i18n-dev libkf6kcmutils-dev \
  libkf6crash-dev libkf6service-dev libkf6itemviews-dev libkf6itemmodels-dev \
  kirigami-addons-dev >/tmp/apt-ps-build.log 2>&1
rm -rf /tmp/psbuild /tmp/ps-install
mkdir -p /tmp/psbuild
tar -xzf /tmp/plasma-settings-25.12.0-patched.tar.gz -C /tmp/psbuild
cmake -S /tmp/psbuild/plasma-settings-25.12.0-patched -B /tmp/psbuild/build -G Ninja \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr \
  -DBUILD_TESTING=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=ON >/tmp/ps-cmake.log 2>&1
ninja -C /tmp/psbuild/build -j8 >/tmp/ps-ninja.log 2>&1
DESTDIR=/tmp/ps-install ninja -C /tmp/psbuild/build install >/tmp/ps-install.log 2>&1
rm -rf /tmp/psdeb
mkdir -p /tmp/psdeb/DEBIAN
cp -a /tmp/ps-install/usr /tmp/psdeb/
DEPENDS=$(dpkg-query -W -f='${Depends}' plasma-settings)
cat > /tmp/psdeb/DEBIAN/control <<EOF
Package: plasma-settings
Version: 25.12.0-1+ruby1
Architecture: arm64
Maintainer: ruby bring-up <root@localhost>
Depends: $DEPENDS
Section: kde
Priority: optional
Description: Settings application for Plasma Mobile (ruby patched)
 Backport of upstream 64044187b3 (ModulesModel childrenList UB and
 invalid data() row check). Built from v25.12.0 on Ubuntu 26.04.
EOF
dpkg-deb --build --root-owner-group /tmp/psdeb /tmp/plasma-settings_25.12.0-1+ruby1_arm64.deb >/tmp/psdeb-build.log 2>&1
sha256sum /tmp/plasma-settings_25.12.0-1+ruby1_arm64.deb
echo DEB_READY
REMOTE
$SCP root@192.168.7.2:/tmp/plasma-settings_25.12.0-1+ruby1_arm64.deb \
  /path/to/plasma-settings-rubyfix.deb
echo "deb saved to /path/to/plasma-settings-rubyfix.deb"
