// SPDX-License-Identifier: GPL-2.0-only
/*
 * egl-gl-es-fallback.c — ruby MT6877 (Mali-G68 / panfrost) EGL config fallback
 *
 * Qt 6.10 builds QSurfaceFormat::defaultFormat() with DefaultRenderableType.
 * On a desktop-GL Qt build, QEglConfigChooser maps that to EGL_OPENGL_BIT.
 * panfrost only provides OpenGL ES configs, so eglChooseConfig() returns 0
 * and Qt logs "Cannot find EGLConfig, returning null config", failing to
 * create the Wayland window surface (EGL error 0x3005).
 *
 * This shim interposes eglChooseConfig(): if a desktop-GL request matches no
 * config, retry the same attribute list with EGL_OPENGL_ES2_BIT, then
 * EGL_OPENGL_ES3_BIT_KHR. Systems with desktop GL configs are unaffected.
 *
 * Build (aarch64): aarch64-linux-gnu-gcc -shared -fPIC -O2 \
 *   -o libegl-gl-es-fallback.so egl-gl-es-fallback.c -ldl
 * Install: /usr/local/lib/ruby/libegl-gl-es-fallback.so
 * Enable: LD_PRELOAD for Qt user session (environment.d / service drop-in).
 */
#define _GNU_SOURCE
#include <stdint.h>
#include <dlfcn.h>

/* Self-contained EGL ABI subset: avoids depending on EGL headers when
 * cross-compiling this shim during rootfs builds. */
typedef void *EGLDisplay;
typedef int32_t EGLint;
typedef void *EGLConfig;
typedef unsigned int EGLBoolean;

#ifndef EGL_NONE
#define EGL_NONE 0x3038
#endif
#ifndef EGL_RENDERABLE_TYPE
#define EGL_RENDERABLE_TYPE 0x3040
#endif
#ifndef EGL_OPENGL_ES2_BIT
#define EGL_OPENGL_ES2_BIT 0x0004
#endif
#ifndef EGL_OPENGL_ES3_BIT_KHR
#define EGL_OPENGL_ES3_BIT_KHR 0x0040
#endif
#ifndef EGL_OPENGL_BIT
#define EGL_OPENGL_BIT 0x0008
#endif

typedef EGLBoolean (*PFN_eglChooseConfig)(EGLDisplay, const EGLint *,
                                          EGLConfig *, EGLint, EGLint *);

static PFN_eglChooseConfig real_eglChooseConfig(void)
{
    static PFN_eglChooseConfig fn;
    if (!fn)
        fn = (PFN_eglChooseConfig)dlsym(RTLD_NEXT, "eglChooseConfig");
    return fn;
}

/* Copy the attribute list; return the index of the RENDERABLE_TYPE value
 * when it requests desktop GL, else -1. */
static int patch_renderable(const EGLint *in, EGLint *out, int outsz, EGLint *orig)
{
    int n = 0;
    int ri = -1;

    for (int i = 0; in[i] != EGL_NONE && n + 2 < outsz; i += 2) {
        out[n++] = in[i];
        out[n++] = in[i + 1];
        if (in[i] == EGL_RENDERABLE_TYPE)
            ri = n - 1;
    }
    out[n++] = EGL_NONE;

    if (ri < 0 || !(out[ri] & EGL_OPENGL_BIT))
        return -1;

    *orig = out[ri];
    return ri;
}

EGLBoolean eglChooseConfig(EGLDisplay dpy, const EGLint *attrib_list,
                           EGLConfig *configs, EGLint config_size,
                           EGLint *num_config)
{
    PFN_eglChooseConfig real = real_eglChooseConfig();
    EGLBoolean ok = real(dpy, attrib_list, configs, config_size, num_config);

    if (!attrib_list || !num_config || !ok || *num_config > 0)
        return ok;

    EGLint tmp[128];
    EGLint orig = 0;
    int ri = patch_renderable(attrib_list, tmp, 128, &orig);
    if (ri < 0)
        return ok;

    tmp[ri] = EGL_OPENGL_ES2_BIT;
    ok = real(dpy, tmp, configs, config_size, num_config);
    if (ok && *num_config > 0)
        return ok;

    tmp[ri] = EGL_OPENGL_ES3_BIT_KHR;
    ok = real(dpy, tmp, configs, config_size, num_config);
    if (ok && *num_config > 0)
        return ok;

    tmp[ri] = orig;
    return real(dpy, tmp, configs, config_size, num_config);
}
