#!/usr/bin/env python3
"""Disable dual-STA on the MT6877 wlan port so only wlan0 is registered.

The downstream wlan_drv_gen4m defaults CFG_SUPPORT_DUAL_STA=1 (KAL_AIS_NUM=2),
which registers wlan0 + wlan1. NetworkManager/Plasma Mobile then expose two
Wi-Fi devices (duplicate scan lists). Ruby only needs a single STA interface.
"""
from pathlib import Path

SRC = Path("/path/to/ruby-linux-src")
MK = SRC / "drivers/misc/mediatek/connectivity/wlan_drv_gen4m/Makefile"

old = """ifneq ($(filter 6765, $(WLAN_CHIP_ID)),)
    ccflags-y += -DCFG_SUPPORT_DUAL_STA=0
else ifeq ($(CONFIG_MTK_TC10_FEATURE), y)
    ccflags-y += -DCFG_SUPPORT_DUAL_STA=0
else
    ccflags-y += -DCFG_SUPPORT_DUAL_STA=1
endif
"""
new = """# MT6877 ruby: single STA only; a second netdev (wlan1) shows up as a duplicate
# Wi-Fi device in NetworkManager / Plasma Mobile.
ifneq ($(filter 6765 6877, $(WLAN_CHIP_ID)),)
    ccflags-y += -DCFG_SUPPORT_DUAL_STA=0
else ifeq ($(CONFIG_MTK_TC10_FEATURE), y)
    ccflags-y += -DCFG_SUPPORT_DUAL_STA=0
else
    ccflags-y += -DCFG_SUPPORT_DUAL_STA=1
endif
"""

text = MK.read_text()
if new in text:
    print("already applied")
elif text.count(old) == 1:
    MK.write_text(text.replace(old, new, 1))
    print("patched", MK)
else:
    raise SystemExit(f"unexpected Makefile content: {text.count(old)} matches")
