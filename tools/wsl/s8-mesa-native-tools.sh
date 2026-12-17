#!/bin/bash
# S8 stage 2/4: build native x86_64 compiler tools (mesa_clc, vtn_bindgen2,
# panfrost_compile) and install wrapper launchers into /path/to/mesa-tools.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/s8-mesa-lib.sh"
. "$S8_LOCK"

export PATH="$S8_TOOLS:$S8_DEPS/bin:$HOME/.local/bin:$PATH"
ND=$S8_ND
BN=$S8_MESA_SRC/build-native

s8_ensure_source
s8_need_cmd meson
s8_need_cmd ninja

s8_log "native deps prep"
mkdir -p "$ND/fakelib"
ln -sf /usr/lib/x86_64-linux-gnu/libclang-cpp.so.21.1 "$ND/fakelib/libclang-cpp.so"
ln -sf /usr/lib/x86_64-linux-gnu/libdrm.so.2 "$ND/fakelib/libdrm.so"
for pc in "$ND/usr/lib/x86_64-linux-gnu/pkgconfig/SPIRV-Tools.pc" \
	  "$ND/usr/lib/x86_64-linux-gnu/pkgconfig/LLVMSPIRVLib.pc"; do
	[ -f "$pc" ] || s8_die "missing native dep pc: $pc"
	sed -i "s|^prefix=/usr\$|prefix=$ND/usr|" "$pc"
done
# LLVMSPIRVLib.pc points libdir to ${prefix}/lib while libs live in multiarch
sed -i "s|^libdir=\${prefix}/lib\$|libdir=\${prefix}/lib/x86_64-linux-gnu|" \
	"$ND/usr/lib/x86_64-linux-gnu/pkgconfig/LLVMSPIRVLib.pc"
cat > "$ND/usr/lib/x86_64-linux-gnu/pkgconfig/libdrm.pc" <<EOF
prefix=$S8_SR/usr
libdir=$ND/fakelib
includedir=\${prefix}/include

Name: libdrm
Description: Userspace interface to kernel DRM services (native link via runtime .so)
Version: 2.4.131
Libs: -L\${libdir} -ldrm
Cflags: -I\${includedir} -I\${includedir}/libdrm
EOF

export PKG_CONFIG_PATH="$ND/usr/lib/x86_64-linux-gnu/pkgconfig:${PKG_CONFIG_PATH:-}"
export LIBRARY_PATH="$ND/fakelib:${LIBRARY_PATH:-}"
export LD_LIBRARY_PATH="$ND/usr/lib/x86_64-linux-gnu:${LD_LIBRARY_PATH:-}"
export CXXFLAGS="-isystem $ND/usr/lib/llvm-21/include ${CXXFLAGS:-}"

s8_log "clean configure build-native"
cd "$S8_MESA_SRC" || s8_die "missing $S8_MESA_SRC"
rm -rf "$BN"
timeout 300 meson setup "$BN" \
	-Dgallium-drivers=panfrost \
	-Dvulkan-drivers= \
	-Dllvm=enabled \
	-Dplatforms= -Dglx=disabled -Dopengl=false \
	-Dgles1=disabled -Dgles2=disabled -Degl=disabled -Dgbm=disabled \
	-Dbuild-tests=false 2>&1 | tail -15
rc=${PIPESTATUS[0]}
echo NATIVE_SETUP_RC=$rc
[ "$rc" -eq 0 ] || s8_die "native meson setup failed"

s8_log "build native tools (-j8)"
timeout 1800 ninja -C "$BN" -j8 \
	src/compiler/clc/mesa_clc \
	src/compiler/spirv/vtn_bindgen2 \
	src/panfrost/clc/panfrost_compile 2>&1 | tail -10
rc=${PIPESTATUS[0]}
echo NATIVE_BUILD_RC=$rc
[ "$rc" -eq 0 ] || s8_die "native tools build failed"

s8_log "install wrapper launchers"
mkdir -p "$S8_TOOLS"
mk() { # name realpath
	cat > "$S8_TOOLS/$1" <<EOF
#!/bin/sh
LD_LIBRARY_PATH=$ND/usr/lib/x86_64-linux-gnu:/usr/lib/llvm-21/lib\${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}
export LD_LIBRARY_PATH
exec $2 "\$@"
EOF
	chmod +x "$S8_TOOLS/$1"
}
mk mesa_clc "$BN/src/compiler/clc/mesa_clc"
mk vtn_bindgen2 "$BN/src/compiler/spirv/vtn_bindgen2"
mk panfrost_compile "$BN/src/panfrost/clc/panfrost_compile"
"$S8_TOOLS/mesa_clc" --help >/dev/null 2>&1 || s8_die "mesa_clc wrapper not runnable"
"$S8_TOOLS/vtn_bindgen2" --help >/dev/null 2>&1 || true
ls -la "$S8_TOOLS" | tail -5
echo S8_NATIVE_TOOLS_DONE