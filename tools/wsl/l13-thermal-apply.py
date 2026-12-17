#!/usr/bin/env python3
"""Apply L13 thermal alignment + big-core default to WSL kernel worktree."""

from pathlib import Path

ROOT = Path("/path/to/ruby-linux-src")
DTS = ROOT / "arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dts"
DTSI = ROOT / "arch/arm64/boot/dts/mediatek/mt6877.dtsi"


def replace(path, old, new, count=1):
    text = path.read_text()
    n = text.count(old)
    if n != count:
        raise SystemExit(f"{path.name}: expected {count} occurrence(s), got {n}: {old[:100]!r}")
    path.write_text(text.replace(old, new))
    print(f"edited {path.name}: {count} replacement(s)")


def thermal_zone(name, sensor, cdev, max_state):
    return (
        f"\t\t{name}-thermal {{\n"
        "\t\t\tpolling-delay = <1000>;\n"
        "\t\t\tpolling-delay-passive = <200>;\n"
        f"\t\t\tthermal-sensors = <&lvts_ap MT6877_AP_{sensor}>;\n"
        '\t\t\tcritical-action = "reboot";\n'
        "\n"
        "\t\t\ttrips {\n"
        "\t\t\t\t/*\n"
        "\t\t\t\t * Vendor ATM config 0: target Tj 75C, exit point 10C\n"
        "\t\t\t\t * (65C).  A 75C trip with 10C hysteresis starts\n"
        "\t\t\t\t * throttling at 75C and releases below 65C.\n"
        "\t\t\t\t */\n"
        f"\t\t\t\t{name}_alert: {name}-alert {{\n"
        "\t\t\t\t\ttemperature = <75000>;\n"
        "\t\t\t\t\thysteresis = <10000>;\n"
        '\t\t\t\t\ttype = "passive";\n'
        "\t\t\t\t};\n"
        f"\t\t\t\t{name}_crit: {name}-crit {{\n"
        "\t\t\t\t\ttemperature = <113500>;\n"
        "\t\t\t\t\thysteresis = <0>;\n"
        '\t\t\t\t\ttype = "critical";\n'
        "\t\t\t\t};\n"
        "\t\t\t};\n"
        "\n"
        "\t\t\tcooling-maps {\n"
        "\t\t\t\tmap0 {\n"
        f"\t\t\t\t\ttrip = <&{name}_alert>;\n"
        f"\t\t\t\t\tcooling-device = <&{cdev} 0 {max_state}>;\n"
        "\t\t\t\t};\n"
        "\t\t\t};\n"
        "\t\t};\n"
    )


# 1. GPU zones: add trips/cooling-maps and critical-action.
replace(
    DTS,
    "\t\tgpu0-thermal {\n"
    "\t\t\tpolling-delay = <1000>;\n"
    "\t\t\tpolling-delay-passive = <200>;\n"
    "\t\t\tthermal-sensors = <&lvts_ap MT6877_AP_GPU0>;\n"
    "\t\t};\n"
    "\t\tgpu1-thermal {\n"
    "\t\t\tpolling-delay = <1000>;\n"
    "\t\t\tpolling-delay-passive = <200>;\n"
    "\t\t\tthermal-sensors = <&lvts_ap MT6877_AP_GPU1>;\n"
    "\t\t};\n",
    thermal_zone("gpu0", "GPU0", "gpu", 3)
    + thermal_zone("gpu1", "GPU1", "gpu", 3),
)

# 2. CPU zones: vendor target 75C / exit 65C, critical 113.5C sysrst.
old_vp0 = (
    "\t\tvp0-thermal {\n"
    "\t\t\tpolling-delay = <1000>;\n"
    "\t\t\tpolling-delay-passive = <200>;\n"
    "\t\t\tthermal-sensors = <&lvts_ap MT6877_AP_VP0>;\n"
    "\n"
    "\t\t\ttrips {\n"
    "\t\t\t\tvp0_alert0: vp0-alert0 {\n"
    "\t\t\t\t\ttemperature = <65000>;\n"
    "\t\t\t\t\thysteresis = <5000>;\n"
    '\t\t\t\t\ttype = "passive";\n'
    "\t\t\t\t};\n"
    "\t\t\t\tvp0_alert1: vp0-alert1 {\n"
    "\t\t\t\t\ttemperature = <75000>;\n"
    "\t\t\t\t\thysteresis = <5000>;\n"
    '\t\t\t\t\ttype = "passive";\n'
    "\t\t\t\t};\n"
    "\t\t\t\tvp0_alert2: vp0-alert2 {\n"
    "\t\t\t\t\ttemperature = <85000>;\n"
    "\t\t\t\t\thysteresis = <5000>;\n"
    '\t\t\t\t\ttype = "passive";\n'
    "\t\t\t\t};\n"
    "\t\t\t\tvp0_alert3: vp0-alert3 {\n"
    "\t\t\t\t\ttemperature = <100000>;\n"
    "\t\t\t\t\thysteresis = <5000>;\n"
    '\t\t\t\t\ttype = "passive";\n'
    "\t\t\t\t};\n"
    "\t\t\t\tvp0_crit: vp0-crit {\n"
    "\t\t\t\t\ttemperature = <117000>;\n"
    "\t\t\t\t\thysteresis = <0>;\n"
    '\t\t\t\t\ttype = "critical";\n'
    "\t\t\t\t};\n"
    "\t\t\t};\n"
    "\n"
    "\t\t\tcooling-maps {\n"
    "\t\t\t\tmap0 {\n"
    "\t\t\t\t\ttrip = <&vp0_alert0>;\n"
    "\t\t\t\t\tcooling-device = <&cpu0 0 4>;\n"
    "\t\t\t\t};\n"
    "\t\t\t\tmap1 {\n"
    "\t\t\t\t\ttrip = <&vp0_alert1>;\n"
    "\t\t\t\t\tcooling-device = <&cpu0 0 7>;\n"
    "\t\t\t\t};\n"
    "\t\t\t\tmap2 {\n"
    "\t\t\t\t\ttrip = <&vp0_alert2>;\n"
    "\t\t\t\t\tcooling-device = <&cpu0 0 10>;\n"
    "\t\t\t\t};\n"
    "\t\t\t\tmap3 {\n"
    "\t\t\t\t\ttrip = <&vp0_alert3>;\n"
    "\t\t\t\t\tcooling-device = <&cpu0 0 15>;\n"
    "\t\t\t\t};\n"
    "\t\t\t};\n"
    "\t\t};\n"
)
old_vp1 = old_vp0.replace("vp0", "vp1").replace("VP0", "VP1").replace("cpu0", "cpu6")
replace(DTS, old_vp0, thermal_zone("vp0", "VP0", "cpu0", 15))
replace(DTS, old_vp1, thermal_zone("vp1", "VP1", "cpu6", 15))

# 3. Big-cluster cpufreq policy enabled by default.
replace(
    DTS,
    " * The big cluster (B-table) and CCI (CCI-table) ladders are written too so the\n"
    " * firmware sees the same values as stock, but the driver parks them at their\n"
    " * lowest slot and does not build a cpufreq policy for them, so they stay at\n"
    " * the LK frequency.\n",
    " * The big cluster (B-table) and CCI (CCI-table) ladders are written too so the\n"
    " * firmware sees the same values as stock.  The big cluster gets its own\n"
    " * cpufreq policy by default; the CCI ladder is still parked at its lowest\n"
    " * slot (no CCI devfreq driver).\n",
)
replace(
    DTS,
    "\t/*\n"
    "\t * Start the firmware DVFS engine and register the little-cluster\n"
    "\t * cpufreq policy; the big cluster stays parked at the LK frequency.\n"
    "\t */\n"
    '\tmediatek,dvfs-activate = "full";\n'
    "\tmediatek,dvfs-activate-delay-ms = <100>;\n"
    "\t/* Set to 1 to register a big-cluster cpufreq policy (B4 evaluation). */\n"
    "\tmediatek,dvfs-big-core = <0>;\n",
    "\t/*\n"
    "\t * Start the firmware DVFS engine and register both cluster cpufreq\n"
    "\t * policies (vendor two-cluster DVFS; the firmware owns PLL/voltage).\n"
    "\t */\n"
    '\tmediatek,dvfs-activate = "full";\n'
    "\tmediatek,dvfs-activate-delay-ms = <100>;\n"
    "\tmediatek,dvfs-big-core = <1>;\n",
)

# 4. GPU node cooling cells for the devfreq cooling-device phandle.
replace(
    DTSI,
    "\t\t\tclocks = <&mfgcfg CLK_MFG_BG3D>;\n"
    '\t\t\tclock-names = "core";\n'
    "\t\t\toperating-points-v2 = <&gpu_opp_table>;\n"
    "\n"
    "\t\t\tpower-domains = <&power MT6877_POWER_DOMAIN_MFG0>,\n",
    "\t\t\tclocks = <&mfgcfg CLK_MFG_BG3D>;\n"
    '\t\t\tclock-names = "core";\n'
    "\t\t\toperating-points-v2 = <&gpu_opp_table>;\n"
    "\t\t\t#cooling-cells = <2>;\n"
    "\n"
    "\t\t\tpower-domains = <&power MT6877_POWER_DOMAIN_MFG0>,\n",
)

print("done")
