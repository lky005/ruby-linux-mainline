#!/usr/bin/env python3
"""Apply L13 P1 changes to the WSL kernel worktree (/path/to/ruby-linux-src)."""

from pathlib import Path

ROOT = Path("/path/to/ruby-linux-src")


def edit(rel, old, new, count=1):
    p = ROOT / rel
    text = p.read_text()
    n = text.count(old)
    if n != count:
        raise SystemExit(f"{rel}: expected {count} occurrence(s), got {n}: {old[:80]!r}")
    p.write_text(text.replace(old, new))
    print(f"edited {rel}: {count} replacement(s)")


# ---------------------------------------------------------------------------
# 1. mt6877.dtsi: CPU idle states (shallow only) + vendor capacity-dmips-mhz.
# ---------------------------------------------------------------------------
dtsi = "arch/arm64/boot/dts/mediatek/mt6877.dtsi"

p = ROOT / dtsi
text = p.read_text()
old = "capacity-dmips-mhz = <380>;"
assert text.count(old) == 6, text.count(old)
text = text.replace(old, "capacity-dmips-mhz = <273>;")

needle = '\t\t\tenable-method = "psci";\n'
parts = text.split(needle)
assert len(parts) == 9, len(parts)
out = parts[0]
for i in range(8):
    state = "cpuoff_l" if i < 6 else "cpuoff_b"
    out += needle + f"\t\t\tcpu-idle-states = <&{state}>;\n" + parts[i + 1]
text = out
p.write_text(text)
print(f"edited {dtsi}: capacity-dmips-mhz x6, cpu-idle-states x8")

old = (
    "\t\t\t};\n"
    "\t\t};\n"
    "\t};\n"
    "\n"
    "\ttimer {"
)
new = (
    "\t\t\t};\n"
    "\t\t};\n"
    "\n"
    "\t\tidle-states {\n"
    '\t\t\tentry-method = "psci";\n'
    "\n"
    "\t\t\tcpuoff_l: cpu-off-l {\n"
    '\t\t\t\tcompatible = "arm,idle-state";\n'
    "\t\t\t\tarm,psci-suspend-param = <0x00010001>;\n"
    "\t\t\t\tlocal-timer-stop;\n"
    "\t\t\t\tentry-latency-us = <50>;\n"
    "\t\t\t\texit-latency-us = <100>;\n"
    "\t\t\t\tmin-residency-us = <1600>;\n"
    "\t\t\t};\n"
    "\n"
    "\t\t\tcpuoff_b: cpu-off-b {\n"
    '\t\t\t\tcompatible = "arm,idle-state";\n'
    "\t\t\t\tarm,psci-suspend-param = <0x00010001>;\n"
    "\t\t\t\tlocal-timer-stop;\n"
    "\t\t\t\tentry-latency-us = <50>;\n"
    "\t\t\t\texit-latency-us = <100>;\n"
    "\t\t\t\tmin-residency-us = <1400>;\n"
    "\t\t\t};\n"
    "\t\t};\n"
    "\t};\n"
    "\n"
    "\ttimer {"
)
edit(dtsi, old, new)

# ---------------------------------------------------------------------------
# 2. ruby board DTS: real MT6359 supplies for UFS + supply current ceilings.
# ---------------------------------------------------------------------------
ruby = "arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dts"

old = (
    "\tvufs_vcc_reg: regulator-vufs-vcc {\n"
    '\t\tcompatible = "regulator-fixed";\n'
    '\t\tregulator-name = "vufs-vcc";\n'
    "\t\tregulator-always-on;\n"
    "\t\tregulator-boot-on;\n"
    "\t};\n"
    "\n"
    "\tvufs_vccq2_reg: regulator-vufs-vccq2 {\n"
    '\t\tcompatible = "regulator-fixed";\n'
    '\t\tregulator-name = "vufs-vccq2";\n'
    "\t\tregulator-always-on;\n"
    "\t\tregulator-boot-on;\n"
    "\t};\n"
    "\n"
)
edit(ruby, old, "")

old = (
    "&ufshci {\n"
    '\tcompatible = "mediatek,mt6877-ufshci";\n'
    "\tvcc-supply = <&vufs_vcc_reg>;\n"
    "\tvccq2-supply = <&vufs_vccq2_reg>;\n"
    '\tstatus = "okay";\n'
    "};\n"
)
new = (
    "&ufshci {\n"
    '\tcompatible = "mediatek,mt6877-ufshci";\n'
    "\tvcc-supply = <&vemc_ldo>;\n"
    "\tvccq2-supply = <&vufs_ldo>;\n"
    "\tvcc-max-microamp = <600000>;\n"
    "\tvccq2-max-microamp = <450000>;\n"
    '\tstatus = "okay";\n'
    "};\n"
)
edit(ruby, old, new)

old = (
    "&{/pwrap@10026000/mt6359-pmic/regulators} {\n"
    "\tvcn18_ldo: ldo_vcn18 { };\n"
)
new = (
    "&{/pwrap@10026000/mt6359-pmic/regulators} {\n"
    "\tvemc_ldo: ldo_vemc_1 { };\n"
    "\tvufs_ldo: ldo_vufs { };\n"
    "\tvcn18_ldo: ldo_vcn18 { };\n"
)
edit(ruby, old, new)

# ---------------------------------------------------------------------------
# 3. ufs-mediatek: optional reset controls, quieter optional/defer messages.
# ---------------------------------------------------------------------------
ufs = "drivers/ufs/host/ufs-mediatek.c"

edit(
    ufs,
    "\t*rc = devm_reset_control_get(hba->dev, str);\n",
    "\t*rc = devm_reset_control_get_optional(hba->dev, str);\n",
)

edit(
    ufs,
    "\t\tdev_info(dev,\n"
    '\t\t\t "%s: required phy hasn\'t probed yet. err = %d\\n",\n'
    "\t\t\t__func__, err);\n",
    "\t\tdev_dbg(dev,\n"
    '\t\t\t"%s: required phy hasn\'t probed yet. err = %d\\n",\n'
    "\t\t\t__func__, err);\n",
)

edit(
    ufs,
    '\t\tdev_notice(dev, "find ti,syscon-reset fail\\n");\n',
    '\t\tdev_dbg(dev, "find ti,syscon-reset fail\\n");\n',
)

edit(
    ufs,
    "\terr = ufshcd_pltfrm_init(pdev, &ufs_hba_mtk_vops);\n"
    "\tif (err) {\n"
    '\t\tdev_err(dev, "probe failed %d\\n", err);\n'
    "\t\tgoto out;\n"
    "\t}\n",
    "\terr = ufshcd_pltfrm_init(pdev, &ufs_hba_mtk_vops);\n"
    "\tif (err) {\n"
    '\t\tdev_err_probe(dev, err, "probe failed\\n");\n'
    "\t\tgoto out;\n"
    "\t}\n",
)

# ---------------------------------------------------------------------------
# 4. ufshcd-pltfrm: missing optional supplies / max-current are debug facts.
# ---------------------------------------------------------------------------
pltfrm = "drivers/ufs/host/ufshcd-pltfrm.c"
edit(
    pltfrm,
    '\t\tdev_info(dev, "%s: Unable to find %s regulator, assuming enabled\\n",\n',
    '\t\tdev_dbg(dev, "%s: Unable to find %s regulator, assuming enabled\\n",\n',
)
edit(
    pltfrm,
    '\t\tdev_info(dev, "%s: unable to find %s\\n", __func__, prop_name);\n',
    '\t\tdev_dbg(dev, "%s: unable to find %s\\n", __func__, prop_name);\n',
)

# ---------------------------------------------------------------------------
# 5. conninfra mt6877: register dump helpers are debug-only, not pr_info.
# ---------------------------------------------------------------------------
conn = "drivers/misc/mediatek/connectivity/conninfra/platform/mt6877/mt6877_consys_reg.c"
p = ROOT / conn
text = p.read_text()
start = text.index("static void consys_bus_hang_dump_a_rc(void)\n{")
end = text.index("static int consys_is_bus_hang(void)\n{")
region = text[start:end]
n = region.count("pr_info(")
assert n == 18, n
text = text[:start] + region.replace("pr_info(", "pr_debug(") + text[end:]
p.write_text(text)
print(f"edited {conn}: pr_info->pr_debug x{n}")

# ---------------------------------------------------------------------------
# 6. mediatek,ufs.yaml: document the reset controls already used by DTS.
# ---------------------------------------------------------------------------
yaml = "Documentation/devicetree/bindings/ufs/mediatek,ufs.yaml"
edit(
    yaml,
    "  reg:\n"
    "    maxItems: 1\n"
    "\n"
    "  vcc-supply: true\n",
    "  reg:\n"
    "    maxItems: 1\n"
    "\n"
    "  resets:\n"
    "    maxItems: 3\n"
    "\n"
    "  reset-names:\n"
    "    items:\n"
    "      - const: hci_rst\n"
    "      - const: unipro_rst\n"
    "      - const: crypto_rst\n"
    "\n"
    "  vcc-supply: true\n",
)

edit(
    conn,
    '\t\tpr_debug("[CONN_BUS_C]axi_layerdebug_ctrl_setting-1:[0x%08x][0x%08x][0x%08x]", axi1, axi2, axi3);\n',
    '\t\tpr_debug("[CONN_BUS_C]axi_layerdebug_ctrl_setting-1:[0x%08x][0x%08x][0x%08x]",\n'
    "\t\t\t axi1, axi2, axi3);\n",
)
edit(
    conn,
    '\tpr_debug("[CONN_BUS_C]axi_layerdebug_ctrl_setting-2:[0x%08x][0x%08x][0x%08x]", axi4, axi5, axi6);\n',
    '\tpr_debug("[CONN_BUS_C]axi_layerdebug_ctrl_setting-2:[0x%08x][0x%08x][0x%08x]",\n'
    "\t\t axi4, axi5, axi6);\n",
)
edit(
    conn,
    '\t\t\tpr_info("Get Index(%d-%s) phy(0x%zx) baseAddr=(0x%zx) size=(0x%zx)",\n',
    '\t\t\tpr_info("Get Index(%d-%s) phy(0x%zx) baseAddr=(0x%zx) size=(0x%llx)",\n',
)

print("L13 P1 patches applied")
