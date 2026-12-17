#!/bin/bash
# L8 Phase C prep: export per-topic upstream series from current branches,
# in the documented subsystem order, with a checkpatch manifest.
# Does NOT send anything; b4/send-email stays manual after review.
set -u
K=/path/to/ruby-linux-src
OUT=/path/to/ruby-linux/patches/phase-c
BASE=v7.3.7
cd "$K" || exit 2
git rev-parse "$BASE" >/dev/null || exit 3

rm -rf "$OUT"
mkdir -p "$OUT"

# order: bindings travel with their subsystem; SoC order per docs/03
TOPICS=(
	"10-clk:topic/clk-mt6877"
	"20-pmdomain:topic/pmdomain-mt6877"
	"30-pinctrl:topic/pinctrl-mt6877"
	"40-ufs:topic/ufs-mt6877"
	"50-mfd-pwrap:topic/pwrap-mt6877"
	"51-mfd-mt6359:topic/mt6359-mfd"
	"60-input-thermal:topic/input-mt6877"
	"70-usb:topic/usb-mt6877"
	"80-gpu:topic/gpu-mt6877"
	"90-display:topic/display-dsi-dsc"
	"95-dtsi:topic/dts-mt6877-v2"
)

SUM=$OUT/MANIFEST.txt
{
	echo "L8 Phase C series export  ($(date -u +%Y-%m-%dT%H:%MZ))"
	echo "base: $BASE ($(git rev-parse --short "$BASE"))"
	echo "kernel tree: $K"
	echo "note: NON-UPSTREAMABLE / bring-up commits must be dropped or"
	echo "      rewritten before sending; this manifest flags them."
	echo ""
} > "$SUM"

for t in "${TOPICS[@]}"; do
	name=${t%%:*}
	br=${t#*:}
	if ! git rev-parse --verify -q "refs/heads/$br" >/dev/null; then
		echo "SKIP missing branch $br" | tee -a "$SUM"
		continue
	fi
	dir=$OUT/$name
	mkdir -p "$dir"
	git format-patch --no-signature -o "$dir" "$BASE..$br" >/dev/null || {
		echo "FAIL format-patch $br" | tee -a "$SUM"; continue; }
	cnt=$(git rev-list --count "$BASE..$br")
	{
		echo "== $name  ($br, tip $(git rev-parse --short "$br"), $cnt commits)"
		for c in $(git rev-list --reverse "$BASE..$br"); do
			subj=$(git log -1 --format=%s "$c")
			flag=
			case "$subj" in
			*NON-UPSTREAMABLE*|*bring-up*) flag=" [DROP-FOR-UPSTREAM]" ;;
			esac
			echo "  $(git rev-parse --short "$c") $subj$flag"
		done
		echo ""
	} | tee -a "$SUM"
done

echo "== output =="
find "$OUT" -name "*.patch" | wc -l
echo PHASE_C_PREP_DONE