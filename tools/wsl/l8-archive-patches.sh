#!/bin/bash
# L8: copy generated format-patch series into the docs patch archive.
set -euo pipefail
P=/path/to/ruby-linux/patches
S=/path/to/l8-batch1-patches

rm -f "$P"/l8-dts-cleanup/*.patch "$P"/l8-mfgao/*.patch "$P"/l8-panfrost/*.patch
cp "$S"/0001-*.patch "$P/l8-dts-cleanup/0001-arm64-dts-mt6877-fix-ssmr-reserved-memory-alloc-ranges.patch"
cp "$S"/0002-*.patch "$P/l8-dts-cleanup/0002-arm64-dts-mt6877-add-256MiB-CMA-pool-at-low-DRAM.patch"
cp "$S"/0003-*.patch "$P/l8-mfgao/0001-dt-bindings-clock-add-mediatek-mt6877-mfgao.patch"
cp "$S"/0004-*.patch "$P/l8-mfgao/0002-clk-mediatek-mt6877-mfgao-drop-bringup-pr-info.patch"
cp "$S"/0005-*.patch "$P/l8-panfrost/0001-dt-bindings-gpu-mali-bifrost-add-MT6877.patch"
ls -1 "$P"/l8-dts-cleanup "$P"/l8-mfgao "$P"/l8-panfrost
