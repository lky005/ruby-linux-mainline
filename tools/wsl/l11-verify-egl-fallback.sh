#!/bin/bash
set -u
export SSHPASS="${RUBY_PASS:?set RUBY_PASS}"
SSH="sshpass -e ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=8 root@192.168.7.2"
$SSH 'bash -s' <<'REMOTE'
cat > /tmp/eglglfallback3.c <<'EOF'
#define _GNU_SOURCE
#include <EGL/egl.h>
#include <dlfcn.h>
#include <stdio.h>
#ifndef EGL_OPENGL_ES3_BIT_KHR
#define EGL_OPENGL_ES3_BIT_KHR 0x0040
#endif
typedef EGLBoolean (*PFN)(EGLDisplay, const EGLint *, EGLConfig *, EGLint, EGLint *);
static PFN real(void){ static PFN f; if(!f) f=(PFN)dlsym(RTLD_NEXT,"eglChooseConfig"); return f; }

/* copy attrib list, return index of RENDERABLE_TYPE value if it requests desktop GL */
static int patch(const EGLint *in, EGLint *out, int outsz, EGLint *orig)
{
    int n = 0, ri = -1;
    for (int i = 0; in[i] != EGL_NONE && n + 2 < outsz; i += 2) {
        out[n++] = in[i];
        out[n++] = in[i + 1];
        if (in[i] == EGL_RENDERABLE_TYPE)
            ri = n - 1; // index of the value
    }
    out[n++] = EGL_NONE;
    if (ri < 0 || !(out[ri] & EGL_OPENGL_BIT))
        return -1;
    *orig = out[ri];
    return ri;
}

EGLBoolean eglChooseConfig(EGLDisplay d, const EGLint *a, EGLConfig *c, EGLint s, EGLint *n)
{
    PFN r = real();
    EGLBoolean ok = r(d, a, c, s, n);
    if (!a || !n || !ok || *n > 0)
        return ok;

    EGLint tmp[128], orig = 0;
    int ri = patch(a, tmp, 128, &orig);
    if (ri < 0)
        return ok;

    tmp[ri] = EGL_OPENGL_ES2_BIT;
    ok = r(d, tmp, c, s, n);
    if (ok && *n > 0) {
        fprintf(stderr, "FALLBACK ES2 orig=0x%x ok=1 n=%d\n", orig, *n);
        return ok;
    }

    tmp[ri] = EGL_OPENGL_ES3_BIT_KHR;
    ok = r(d, tmp, c, s, n);
    if (ok && *n > 0) {
        fprintf(stderr, "FALLBACK ES3 orig=0x%x ok=1 n=%d\n", orig, *n);
        return ok;
    }

    tmp[ri] = orig;
    return r(d, tmp, c, s, n);
}
EOF
gcc -shared -fPIC -O2 -o /tmp/libeglglfallback3.so /tmp/eglglfallback3.c -ldl
echo "===== STANDALONE PROBE WITH FIXED SHIM ====="
sudo -u ruby env XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 \
  __EGL_VENDOR_LIBRARY_FILENAMES=/opt/mesa263-wayland/mesa.json \
  LD_LIBRARY_PATH=/opt/mesa263-wayland/usr/lib/aarch64-linux-gnu \
  GBM_BACKENDS_PATH=/opt/mesa263-wayland/usr/lib/aarch64-linux-gnu/gbm \
  LIBGL_DRIVERS_PATH=/opt/mesa263-wayland/usr/lib/aarch64-linux-gnu/dri \
  LD_PRELOAD=/tmp/libeglglfallback3.so /tmp/eglcfg 2>&1 | tail -14
echo
R="sudo -u ruby env XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus WAYLAND_DISPLAY=wayland-0 __EGL_VENDOR_LIBRARY_FILENAMES=/opt/mesa263-wayland/mesa.json LD_LIBRARY_PATH=/opt/mesa263-wayland/usr/lib/aarch64-linux-gnu GBM_BACKENDS_PATH=/opt/mesa263-wayland/usr/lib/aarch64-linux-gnu/gbm LIBGL_DRIVERS_PATH=/opt/mesa263-wayland/usr/lib/aarch64-linux-gnu/dri"
echo "===== PLASMA-SETTINGS WITH FIXED SHIM ====="
timeout 8 $R env LD_PRELOAD=/tmp/libeglglfallback3.so QT_OPENGL=es2 QSG_INFO=1 plasma-settings -m kcm_mobile_time 2>&1 | grep -iE 'FALLBACK|EGLConfig|EGL surface|Created OpenGL|VENDOR|swapBuffers|software' | head -20
REMOTE
