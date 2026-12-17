#!/usr/bin/env python3
"""Skip P2P/AP interface registration at probe on MT6877.

wlanOnP2pRegistration() registers p2p0 and ap0 (RUNNING_P2P_AP_MODE=3) when
RegP2pIfAtProbe is enabled, which is the default for CFG_MTK_ANDROID_WMT
builds. NetworkManager exposes ap0 as a second Wi-Fi device. Disable the
probe-time registration for MT6877 and keep mode 0 (P2P only) if P2P is ever
registered later.
"""
from pathlib import Path

SRC = Path("/path/to/ruby-linux-src")
MK = SRC / "drivers/misc/mediatek/connectivity/wlan_drv_gen4m/Makefile"
LIB = SRC / "drivers/misc/mediatek/connectivity/wlan_drv_gen4m/common/wlan_lib.c"


def edit(path, old, new):
    text = path.read_text()
    if new in text:
        print("already applied:", path)
        return
    if text.count(old) != 1:
        raise SystemExit(f"{path}: expected 1 match, found {text.count(old)}")
    path.write_text(text.replace(old, new, 1))
    print("patched:", path)


edit(
    MK,
    "ccflags-y += -DCFG_DRIVER_INITIAL_RUNNING_MODE=3\n",
    """# Ruby: do not register P2P/AP interfaces at probe; extra p2p0/ap0 netdevs
# show up as additional Wi-Fi devices in NetworkManager / Plasma Mobile.
ifneq ($(filter 6877, $(WLAN_CHIP_ID)),)
    ccflags-y += -DCFG_DRIVER_INITIAL_RUNNING_MODE=0
    ccflags-y += -DCFG_MT6877_SKIP_P2P_AT_PROBE
else
    ccflags-y += -DCFG_DRIVER_INITIAL_RUNNING_MODE=3
endif
""",
)

edit(
    LIB,
    "#if (CFG_ENABLE_WIFI_DIRECT && CFG_MTK_ANDROID_WMT)\n"
    "\tprWifiVar->u4RegP2pIfAtProbe = (uint8_t) wlanCfgGetUint32(prAdapter,\n"
    "\t\t\t\t\t\"RegP2pIfAtProbe\", FEATURE_ENABLED);\n"
    "#else\n",
    "#if (CFG_ENABLE_WIFI_DIRECT && CFG_MTK_ANDROID_WMT)\n"
    "#ifdef CFG_MT6877_SKIP_P2P_AT_PROBE\n"
    "\tprWifiVar->u4RegP2pIfAtProbe = (uint8_t) wlanCfgGetUint32(prAdapter,\n"
    "\t\t\t\t\t\"RegP2pIfAtProbe\", FEATURE_DISABLED);\n"
    "#else\n"
    "\tprWifiVar->u4RegP2pIfAtProbe = (uint8_t) wlanCfgGetUint32(prAdapter,\n"
    "\t\t\t\t\t\"RegP2pIfAtProbe\", FEATURE_ENABLED);\n"
    "#endif\n"
    "#else\n",
)
