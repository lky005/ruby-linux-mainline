#!/bin/bash
# Build the loadable modules required by tools/kernel/ruby.config and stage
# /lib/modules/<release> with modules.builtin, modules.order and depmod output.
#
# Usage:
#   SRC=/path/to/linux B=/path/to/build OUT=/path/to/stage \
#     bash tools/kernel/build-modules.sh
#
# The bootloader kernel slot is fixed-size, so the larger networking and
# filesystem helpers are shipped as loadable modules instead of built-in.
# Install OUT/lib/modules into the target rootfs (for example via
# tools/rootfs/build-rootfs.sh KMOD_STAGE=OUT).
set -euo pipefail

SRC="${SRC:?set SRC to the patched Linux source tree}"
B="${B:?set B to the kernel build directory}"
OUT="${OUT:-$B/kmod-stage}"
ARCH="${ARCH:-arm64}"
CROSS_COMPILE="${CROSS_COMPILE:-aarch64-linux-gnu-}"
JOBS="${JOBS:-$(nproc)}"

cd "$SRC"

REL=$(make -s O="$B" ARCH="$ARCH" CROSS_COMPILE="$CROSS_COMPILE" kernelrelease)
echo "kernelrelease=$REL"

# Prepare external-module build files (notably $B/scripts/module.lds, which
# the single-module final link requires).
echo "== modules_prepare =="
timeout 600 make O="$B" ARCH="$ARCH" CROSS_COMPILE="$CROSS_COMPILE" modules_prepare

# Refresh the module symbol table from the current vmlinux exports.
if [ -f "$B/vmlinux.symvers" ]; then
    cp "$B/vmlinux.symvers" "$B/Module.symvers"
fi

build() {
    local tag=$1 dir=$2 extra=$3
    shift 3
    echo "== build $tag: $dir $* =="
    if [ -n "$extra" ]; then
        timeout 600 make O="$B" ARCH="$ARCH" CROSS_COMPILE="$CROSS_COMPILE" -j"$JOBS" \
            M="$dir" KBUILD_EXTRA_SYMBOLS="$extra" "$@"
    else
        timeout 600 make O="$B" ARCH="$ARCH" CROSS_COMPILE="$CROSS_COMPILE" -j"$JOBS" \
            M="$dir" "$@"
    fi
}

# 1. Defragmentation helpers (needed by nf_conntrack).
build nfdefrag4 net/ipv4/netfilter "" nf_defrag_ipv4.ko
build nfdefrag6 net/ipv6/netfilter "" nf_defrag_ipv6.ko
EXTRA_NFDEFRAG="$SRC/net/ipv4/netfilter/Module.symvers $SRC/net/ipv6/netfilter/Module.symvers"

# 2. Netfilter core + nft/nat/conntrack/xtables modules.
build netfilter net/netfilter "$EXTRA_NFDEFRAG" \
    x_tables.ko xt_tcpudp.ko xt_conntrack.ko nf_conntrack.ko nf_nat.ko \
    nft_ct.ko nft_nat.ko nft_masq.ko

# 3. Legacy iptables/ip6tables filter modules.
build ipvf net/ipv4/netfilter "$SRC/net/netfilter/Module.symvers" ip_tables.ko iptable_filter.ko
build ipv6nf net/ipv6/netfilter "$SRC/net/netfilter/Module.symvers" ip6_tables.ko ip6table_filter.ko

# 4. LLC / 802 / VLAN / bridge.
build llc net/llc "" llc.ko
build ieee802 net/802 "$SRC/net/llc/Module.symvers" stp.ko garp.ko mrp.ko psnap.ko
build vlan net/8021q "$SRC/net/llc/Module.symvers $SRC/net/802/Module.symvers" 8021q.ko
build bridge net/bridge "$SRC/net/netfilter/Module.symvers $SRC/net/llc/Module.symvers $SRC/net/802/Module.symvers" bridge.ko

# 5. FUSE and binfmt_misc.
build fuse fs/fuse "" fuse.ko
build binfmt fs "" binfmt_misc.ko

echo "== collect modules =="
rm -rf "$OUT"
MD="$OUT/lib/modules/$REL"
mkdir -p "$MD"
cp "$B/modules.builtin" "$MD/"
if [ -f "$B/modules.builtin.modinfo" ]; then
    cp "$B/modules.builtin.modinfo" "$MD/"
fi

MODS=""
copy_mod() {
    local src=$1 rel=$2
    [ -f "$src" ] || { echo "missing module $src"; exit 4; }
    mkdir -p "$MD/kernel/$(dirname "$rel")"
    cp "$src" "$MD/kernel/$rel"
    MODS="$MODS kernel/$rel"
    echo "  + kernel/$rel ($(stat -c %s "$src") B)"
}
copy_mod "$SRC/net/ipv4/netfilter/nf_defrag_ipv4.ko" net/ipv4/netfilter/nf_defrag_ipv4.ko
copy_mod "$SRC/net/ipv6/netfilter/nf_defrag_ipv6.ko" net/ipv6/netfilter/nf_defrag_ipv6.ko
copy_mod "$SRC/net/netfilter/x_tables.ko" net/netfilter/x_tables.ko
copy_mod "$SRC/net/netfilter/xt_tcpudp.ko" net/netfilter/xt_tcpudp.ko
copy_mod "$SRC/net/netfilter/xt_conntrack.ko" net/netfilter/xt_conntrack.ko
copy_mod "$SRC/net/netfilter/nf_conntrack.ko" net/netfilter/nf_conntrack.ko
copy_mod "$SRC/net/netfilter/nf_nat.ko" net/netfilter/nf_nat.ko
copy_mod "$SRC/net/netfilter/nft_ct.ko" net/netfilter/nft_ct.ko
copy_mod "$SRC/net/netfilter/nft_nat.ko" net/netfilter/nft_nat.ko
copy_mod "$SRC/net/netfilter/nft_masq.ko" net/netfilter/nft_masq.ko
copy_mod "$SRC/net/ipv4/netfilter/ip_tables.ko" net/ipv4/netfilter/ip_tables.ko
copy_mod "$SRC/net/ipv4/netfilter/iptable_filter.ko" net/ipv4/netfilter/iptable_filter.ko
copy_mod "$SRC/net/ipv6/netfilter/ip6_tables.ko" net/ipv6/netfilter/ip6_tables.ko
copy_mod "$SRC/net/ipv6/netfilter/ip6table_filter.ko" net/ipv6/netfilter/ip6table_filter.ko
copy_mod "$SRC/net/llc/llc.ko" net/llc/llc.ko
copy_mod "$SRC/net/802/stp.ko" net/802/stp.ko
copy_mod "$SRC/net/802/garp.ko" net/802/garp.ko
copy_mod "$SRC/net/802/mrp.ko" net/802/mrp.ko
copy_mod "$SRC/net/802/psnap.ko" net/802/psnap.ko
copy_mod "$SRC/net/8021q/8021q.ko" net/8021q/8021q.ko
copy_mod "$SRC/net/bridge/bridge.ko" net/bridge/bridge.ko
copy_mod "$SRC/fs/fuse/fuse.ko" fs/fuse/fuse.ko
copy_mod "$SRC/fs/binfmt_misc.ko" fs/binfmt_misc.ko

echo "== modules.order =="
cat "$B/modules.builtin" > "$MD/modules.order"
for m in $MODS; do printf '%s\n' "$m" >> "$MD/modules.order"; done
echo "order lines=$(wc -l < "$MD/modules.order")"

echo "== depmod =="
depmod -b "$OUT" -a "$REL"

echo "== vermagic check =="
bad=0
for ko in $(find "$MD" -name '*.ko'); do
    vm=$(modinfo -F vermagic "$ko")
    case "$vm" in
        "$REL"*) ;;
        *) echo "BAD VERMAGIC $ko: $vm"; bad=1 ;;
    esac
done
[ "$bad" -eq 0 ] || { echo "VERMAGIC_FAILED"; exit 5; }
echo "ALL_VERMAGIC_OK"

echo "== key modules.dep entries =="
grep -E 'fuse\.ko|bridge\.ko|8021q\.ko|llc\.ko|stp\.ko|binfmt_misc\.ko|nf_conntrack\.ko|nf_nat\.ko|x_tables\.ko|ip_tables\.ko|iptable_filter\.ko|ip6_tables\.ko|xt_conntrack\.ko|nft_ct\.ko|nft_nat\.ko|nft_masq\.ko' "$MD/modules.dep" || true

echo "MODULES_STAGE_DONE $MD"
