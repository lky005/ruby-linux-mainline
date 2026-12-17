#!/usr/bin/env python3
"""Add the MT6877 DISP power domain and wire display/IOMMU/SMI nodes to it.

Includes the two pieces required by the MT8192 mainline reference and the
vendor clk-mt6877-pg.c PG_DISP sequence:
- DISP power domain subsystem clocks (disp0_sel + SMI gates) so the bus
  protection release acks can propagate.
- BUS_PROT_WR_IGN on the DISP bus protection steps (vendor ignores the
  clear ack; hardware does not always acknowledge clearing).
"""
from pathlib import Path

SRC = Path("/path/to/ruby-linux-src")


def edit(rel, old, new, count=1):
    p = SRC / rel
    text = p.read_text()
    if new in text:
        print("already applied:", rel)
        return
    found = text.count(old)
    if found != count:
        raise SystemExit(f"{rel}: expected {count} match(es), found {found} for:\n{old[:200]}")
    p.write_text(text.replace(old, new, count))
    print("patched:", rel)


# --- dt-bindings/power/mt6877-power.h ---
edit(
    "include/dt-bindings/power/mt6877-power.h",
    "#define MT6877_POWER_DOMAIN_MFG5\t5\n",
    "#define MT6877_POWER_DOMAIN_MFG5\t5\n"
    "#define MT6877_POWER_DOMAIN_CONN\t6\n"
    "#define MT6877_POWER_DOMAIN_DISP\t7\n",
)

# --- drivers/pmdomain/mediatek/mt6877-pm-domains.h ---
edit(
    "drivers/pmdomain/mediatek/mt6877-pm-domains.h",
    "\tMT6877_POWER_DOMAIN_CONN,\n\tMT6877_POWER_DOMAIN_NR,\n",
    "\tMT6877_POWER_DOMAIN_CONN,\n\tMT6877_POWER_DOMAIN_DISP,\n\tMT6877_POWER_DOMAIN_NR,\n",
)

edit(
    "drivers/pmdomain/mediatek/mt6877-pm-domains.h",
    "#define MT6877_TOP_AXI_PROT_EN_CONN_STA1\t0x0228\n",
    """#define MT6877_TOP_AXI_PROT_EN_CONN_STA1\t0x0228

/* MM (display) bus protection: PROTECTEN_MM SET/CLR/STA1, vendor
 * clk-mt6877-pg.c:189/192/256-284.
 */
#define MT6877_TOP_AXI_PROT_EN_MM_SET\t\t\t0x02d4
#define MT6877_TOP_AXI_PROT_EN_MM_CLR\t\t\t0x02d8
#define MT6877_TOP_AXI_PROT_EN_MM_STA1\t\t\t0x02ec
#define MT6877_TOP_AXI_PROT_EN_DISP_STEP1\t\t(BIT(0) | BIT(2) | BIT(10) | \\
\t\t\t\t\t\t\t BIT(12) | BIT(14) | BIT(16) | \\
\t\t\t\t\t\t\t BIT(24) | BIT(26))
#define MT6877_TOP_AXI_PROT_EN_DISP_STEP2\t\tBIT(6)
#define MT6877_TOP_AXI_PROT_EN_MM_DISP_STEP3\t\t(BIT(1) | BIT(3) | BIT(15) | \\
\t\t\t\t\t\t\t BIT(17) | BIT(25) | BIT(27))
""",
)

DISP_ENTRY = """\t[MT6877_POWER_DOMAIN_DISP] = {
\t\t.name = "disp",
\t\t.sta_mask = BIT(18),
\t\t.ctl_offs = 0x0e48,
\t\t.pwr_sta_offs = 0x0ef0,
\t\t.pwr_sta2nd_offs = 0x0ef4,
\t\t.sram_pdn_bits = GENMASK(8, 8),
\t\t.sram_pdn_ack_bits = GENMASK(12, 12),
\t\t.bp_cfg = {
\t\t\tBUS_PROT_WR_IGN(INFRA,
\t\t\t\t\tMT6877_TOP_AXI_PROT_EN_DISP_STEP1,
\t\t\t\t\tMT6877_TOP_AXI_PROT_EN_MM_SET,
\t\t\t\t\tMT6877_TOP_AXI_PROT_EN_MM_CLR,
\t\t\t\t\tMT6877_TOP_AXI_PROT_EN_MM_STA1),
\t\t\tBUS_PROT_WR_IGN(INFRA,
\t\t\t\t\tMT6877_TOP_AXI_PROT_EN_DISP_STEP2,
\t\t\t\t\tMT6877_TOP_AXI_PROT_EN_CONN_SET,
\t\t\t\t\tMT6877_TOP_AXI_PROT_EN_CONN_CLR,
\t\t\t\t\tMT6877_TOP_AXI_PROT_EN_CONN_STA1),
\t\t\tBUS_PROT_WR_IGN(INFRA,
\t\t\t\t\tMT6877_TOP_AXI_PROT_EN_MM_DISP_STEP3,
\t\t\t\t\tMT6877_TOP_AXI_PROT_EN_MM_SET,
\t\t\t\t\tMT6877_TOP_AXI_PROT_EN_MM_CLR,
\t\t\t\t\tMT6877_TOP_AXI_PROT_EN_MM_STA1),
\t\t},
\t\t.caps = MTK_SCPD_ALWAYS_ON,
\t},
"""

# Insert the DISP entry (fresh base) or upgrade the old WIP entry to WR_IGN.
p = SRC / "drivers/pmdomain/mediatek/mt6877-pm-domains.h"
text = p.read_text()
marker = "\t[MT6877_POWER_DOMAIN_DISP] = {"
if marker in text:
    start = text.index(marker)
    end = text.index("\n\t},\n", start) + len("\n\t},\n")
    block = text[start:end]
    if "BUS_PROT_WR_IGN(INFRA," in block:
        print("already applied: disp bp_cfg")
    else:
        block = block.replace("BUS_PROT_WR(INFRA,", "BUS_PROT_WR_IGN(INFRA,")
        p.write_text(text[:start] + block + text[end:])
        print("patched: disp bp_cfg -> BUS_PROT_WR_IGN")
else:
    edit(
        "drivers/pmdomain/mediatek/mt6877-pm-domains.h",
        """\t\t.caps = MTK_SCPD_KEEP_DEFAULT_OFF,
\t},
};

static const struct scpsys_soc_data mt6877_scpsys_data = {""",
        """\t\t.caps = MTK_SCPD_KEEP_DEFAULT_OFF,
\t},
""" + DISP_ENTRY + """};

static const struct scpsys_soc_data mt6877_scpsys_data = {""",
    )

# --- mt6877.dtsi: power-domain@7 (with DISP subsystem clocks) ---
PD7_OLD = """\t\t\tpower-domain@7 {
\t\t\t\treg = <7>;
\t\t\t\t#power-domain-cells = <0>;
\t\t\t\tmediatek,infracfg = <&infracfg_ao>;
\t\t\t};
"""
PD7_NEW = """\t\t\tpower-domain@7 {
\t\t\t\treg = <7>;
\t\t\t\tclocks = <&topckgen CLK_TOP_DISP0_SEL>,
\t\t\t\t\t <&mmsys CLK_MM_SMI_COMMON>,
\t\t\t\t\t <&mmsys CLK_MM_SMI_INFRA>,
\t\t\t\t\t <&mmsys CLK_MM_SMI_GALS>,
\t\t\t\t\t <&mmsys CLK_MM_SMI_IOMMU>;
\t\t\t\tclock-names = "disp", "disp-0", "disp-1",
\t\t\t\t\t      "disp-2", "disp-3";
\t\t\t\t#power-domain-cells = <0>;
\t\t\t\tmediatek,infracfg = <&infracfg_ao>;
\t\t\t};
"""
p = SRC / "arch/arm64/boot/dts/mediatek/mt6877.dtsi"
text = p.read_text()
if PD7_NEW in text:
    print("already applied: power-domain@7 clocks")
elif PD7_OLD in text:
    p.write_text(text.replace(PD7_OLD, PD7_NEW, 1))
    print("patched: power-domain@7 clocks")
else:
    edit(
        "arch/arm64/boot/dts/mediatek/mt6877.dtsi",
        """\t\t\tpower-domain@6 {
\t\t\t\treg = <6>;
\t\t\t\t#power-domain-cells = <0>;
\t\t\t\tmediatek,infracfg = <&infracfg_ao>;
\t\t\t};
\t\t};""",
        """\t\t\tpower-domain@6 {
\t\t\t\treg = <6>;
\t\t\t\t#power-domain-cells = <0>;
\t\t\t\tmediatek,infracfg = <&infracfg_ao>;
\t\t\t};

""" + PD7_NEW + """\t\t};""",
    )

# --- mt6877-display.dtsi: attach display/IOMMU/SMI nodes to DISP ---
PD = "\t\tpower-domains = <&power MT6877_POWER_DOMAIN_DISP>;\n"


def add_pd(anchor, count=1):
    edit(
        "arch/arm64/boot/dts/mediatek/mt6877-display.dtsi",
        anchor,
        anchor + PD,
        count=count,
    )


add_pd("\t\tclock-names = \"apb\", \"smi\", \"gals0\", \"gals1\";\n")
add_pd("\t\tclock-names = \"apb\", \"smi\";\n", count=2)
add_pd("\t\tclock-names = \"bclk\";\n")
add_pd("\t\tclocks = <&mmsys CLK_MM_DISP_MUTEX0>;\n")
add_pd("\t\tclocks = <&mmsys CLK_MM_DISP_OVL0>;\n")
add_pd("\t\tclocks = <&mmsys CLK_MM_DISP_OVL0_2L>;\n")
add_pd("\t\tclocks = <&mmsys CLK_MM_DISP_RDMA0>;\n")
add_pd("\t\tclocks = <&mmsys CLK_MM_DISP_COLOR0>;\n")
add_pd("\t\tclocks = <&mmsys CLK_MM_DISP_CCORR0>;\n")
add_pd("\t\tclocks = <&mmsys CLK_MM_DISP_AAL0>;\n")
add_pd("\t\tclocks = <&mmsys CLK_MM_DISP_GAMMA0>;\n")
add_pd("\t\tclocks = <&mmsys CLK_MM_DISP_POSTMASK0>;\n")
add_pd("\t\tclocks = <&mmsys CLK_MM_DISP_DITHER0>;\n")
add_pd("\t\tclocks = <&mmsys CLK_MM_DISP_DSC_WRAP>;\n")
add_pd("\t\tclock-output-names = \"mipi_tx0_pll\";\n")
add_pd("\t\tclock-names = \"engine\", \"digital\", \"hs\";\n")
