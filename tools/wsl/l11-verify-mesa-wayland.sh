#!/bin/bash
# L11 现场验证：S8 wayland staging 只读测试（不影响当前会话）
set -u
export SSHPASS="${RUBY_PASS:?set RUBY_PASS}"
SSH="sshpass -e ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=8 root@192.168.7.2"

$SSH 'bash -s' <<'REMOTE'
set -e
echo "===== EXTRACT WAYLAND STAGING ====="
rm -rf /opt/mesa263-wayland
mkdir -p /opt/mesa263-wayland
tar -xzf /tmp/mesa263-wayland-stage.tar.gz -C /opt/mesa263-wayland
mkdir -p /opt/mesa263-wayland/usr/lib/aarch64-linux-gnu/gbm
ln -sf ../libgallium-26.3.2.so /opt/mesa263-wayland/usr/lib/aarch64-linux-gnu/gbm/libgallium_gbm.so
ln -sf ../libgallium-26.3.2.so /opt/mesa263-wayland/usr/lib/aarch64-linux-gnu/gbm/libgallium-26.3.2_gbm.so
cat > /opt/mesa263-wayland/mesa.json <<'EOF'
{
  "file_format_version": "1.0.0",
  "ICD": {
    "library_path": "/opt/mesa263-wayland/usr/lib/aarch64-linux-gnu/libEGL_mesa.so.0"
  }
}
EOF
chown -R 0:0 /opt/mesa263-wayland
ls -la /opt/mesa263-wayland/usr/lib/aarch64-linux-gnu/libEGL_mesa.so.0.0.0
cat /opt/mesa263-wayland/BUILD-INFO
echo
echo "===== EGLINFO WAYLAND PLATFORM (new staging) ====="
sudo -u ruby env XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 \
  __EGL_VENDOR_LIBRARY_FILENAMES=/opt/mesa263-wayland/mesa.json \
  LD_LIBRARY_PATH=/opt/mesa263-wayland/usr/lib/aarch64-linux-gnu \
  GBM_BACKENDS_PATH=/opt/mesa263-wayland/usr/lib/aarch64-linux-gnu/gbm \
  LIBGL_DRIVERS_PATH=/opt/mesa263-wayland/usr/lib/aarch64-linux-gnu/dri \
  eglinfo -p wayland 2>&1 | head -30
echo
echo "===== EGLINFO DEVICE PLATFORM (new staging) ====="
sudo -u ruby env XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 \
  __EGL_VENDOR_LIBRARY_FILENAMES=/opt/mesa263-wayland/mesa.json \
  LD_LIBRARY_PATH=/opt/mesa263-wayland/usr/lib/aarch64-linux-gnu \
  GBM_BACKENDS_PATH=/opt/mesa263-wayland/usr/lib/aarch64-linux-gnu/gbm \
  LIBGL_DRIVERS_PATH=/opt/mesa263-wayland/usr/lib/aarch64-linux-gnu/dri \
  eglinfo -B 2>&1 | head -25
REMOTE
