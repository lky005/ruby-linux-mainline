#!/bin/sh
# ruby: some KWin/startplasma helpers (plasma-keyboard, kcminit) are started
# with a sanitized environment, so the systemd user LD_PRELOAD does not reach
# them. Re-inject the Mesa staging stack and EGL GL->ES fallback shim before
# exec'ing the real binary preserved as "<name>.real".
export LD_PRELOAD=/usr/local/lib/ruby/libegl-gl-es-fallback.so
export LD_LIBRARY_PATH=/opt/mesa263/usr/lib/aarch64-linux-gnu
export GBM_BACKENDS_PATH=/opt/mesa263/usr/lib/aarch64-linux-gnu/gbm
export __EGL_VENDOR_LIBRARY_FILENAMES=/opt/mesa263/mesa.json
export LIBGL_DRIVERS_PATH=/opt/mesa263/usr/lib/aarch64-linux-gnu/dri
SELF=$(readlink -f "$0" 2>/dev/null || true)
[ -n "$SELF" ] || SELF="$0"
exec "$SELF.real" "$@"
