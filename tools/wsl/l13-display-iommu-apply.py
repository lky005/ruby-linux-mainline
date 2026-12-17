#!/usr/bin/env python3
"""Apply display-only MT6877 IOMMU/SMI support to the kernel worktree."""
import sys
from pathlib import Path

SRC = Path("/path/to/ruby-linux-src")


def edit(rel, old, new, count=1):
    p = SRC / rel
    text = p.read_text()
    found = text.count(old)
    if found != count:
        raise SystemExit(f"{rel}: expected {count} match(es), found {found} for:\n{old[:200]}")
    p.write_text(text.replace(old, new, count))


port_header = """/* SPDX-License-Identifier: GPL-2.0-only OR BSD-2-Clause */
/*
 * MT6877 M4U/SMI port IDs -- display subset used by the ruby display path.
 *
 * The full SoC port table (camera/vcodec/APU) still has to be added before
 * this header is submitted upstream.
 */
#ifndef _DT_BINDINGS_MEMORY_MT6877_LARB_PORT_H_
#define _DT_BINDINGS_MEMORY_MT6877_LARB_PORT_H_

#include <dt-bindings/memory/mtk-memory-port.h>

/* larb0 */
#define M4U_PORT_L0_DISP_POSTMASK0\tMTK_M4U_ID(0, 0)
#define M4U_PORT_L0_OVL_RDMA0_HDR\tMTK_M4U_ID(0, 1)
#define M4U_PORT_L0_OVL_RDMA0\t\tMTK_M4U_ID(0, 2)
#define M4U_PORT_L0_DISP_UFBC_WDMA0\tMTK_M4U_ID(0, 3)
#define M4U_PORT_L0_DISP_FAKE0\t\tMTK_M4U_ID(0, 4)

/* larb1 */
#define M4U_PORT_L1_OVL_2L_RDMA0_HDR\tMTK_M4U_ID(1, 0)
#define M4U_PORT_L1_OVL_2L_RDMA0\tMTK_M4U_ID(1, 1)
#define M4U_PORT_L1_DISP_RDMA0\t\tMTK_M4U_ID(1, 2)
#define M4U_PORT_L1_DISP_WDMA0\t\tMTK_M4U_ID(1, 3)
#define M4U_PORT_L1_DISP_FAKE1\t\tMTK_M4U_ID(1, 4)
#define M4U_PORT_L1_OVL_2L_RDMA1_HDR\tMTK_M4U_ID(1, 5)
#define M4U_PORT_L1_OVL_2L_RDMA1\tMTK_M4U_ID(1, 6)

#endif /* _DT_BINDINGS_MEMORY_MT6877_LARB_PORT_H_ */
"""
(SRC / "include/dt-bindings/memory/mt6877-larb-port.h").write_text(port_header)

# --- drivers/iommu/mtk_iommu.c ---
edit(
    "drivers/iommu/mtk_iommu.c",
    "\tM4U_MT6795,\n",
    "\tM4U_MT6795,\n\tM4U_MT6877,\n",
)
edit(
    "drivers/iommu/mtk_iommu.c",
    "static const struct mtk_iommu_plat_data mt8195_data_infra = {",
    """static const struct mtk_iommu_plat_data mt6877_data = {
\t.m4u_plat       = M4U_MT6877,
\t.flags          = HAS_BCLK | HAS_SUB_COMM_2BITS | OUT_ORDER_WR_EN |
\t\t\t  WR_THROT_EN | IOVA_34_EN | MTK_IOMMU_TYPE_MM,
\t.inv_sel_reg    = REG_MMU_INV_SEL_GEN2,
\t.banks_num      = 1,
\t.banks_enable   = {true},
\t.iova_region    = mt8192_multi_dom,
\t.iova_region_nr = ARRAY_SIZE(mt8192_multi_dom),
\t.iova_region_larb_msk = mt8192_larb_region_msk,
\t.larbid_remap   = {{0}, {1}, {4, 5}, {7}, {2}, {9, 11, 19, 20},
\t\t\t   {0, 14, 16}, {0, 13, 18, 17}},
};

static const struct mtk_iommu_plat_data mt8195_data_infra = {""",
)
edit(
    "drivers/iommu/mtk_iommu.c",
    '\t{ .compatible = "mediatek,mt8192-m4u", .data = &mt8192_data},\n',
    '\t{ .compatible = "mediatek,mt8192-m4u", .data = &mt8192_data},\n'
    '\t{ .compatible = "mediatek,mt6877-iommu-mm", .data = &mt6877_data},\n',
)

# --- drivers/memory/mtk-smi.c ---
edit(
    "drivers/memory/mtk-smi.c",
    """static int mtk_smi_larb_config_port_gen2_general(struct device *dev)
{
\tstruct mtk_smi_larb *larb = dev_get_drvdata(dev);
\tu32 reg, flags_general = larb->larb_gen->flags_general;
\tconst u8 *larbostd = larb->larb_gen->ostd ? larb->larb_gen->ostd[larb->larbid] : NULL;
\tstruct arm_smccc_res res;
\tint i;

\tif (BIT(larb->larbid) & larb->larb_gen->larb_direct_to_common_mask)
\t\treturn 0;
""",
    """static int mtk_smi_larb_config_port_gen2_general(struct device *dev)
{
\tstruct mtk_smi_larb *larb = dev_get_drvdata(dev);
\tconst struct mtk_smi_larb_gen *larb_gen = larb->larb_gen;
\tconst u8 *larbostd;
\tstruct arm_smccc_res res;
\tu32 reg, flags_general;
\tint i;

\t/* The IOMMU component has not provided the larb ID and port mask yet. */
\tif (!larb->mmu)
\t\treturn 0;

\tflags_general = larb_gen->flags_general;
\tlarbostd = larb_gen->ostd ? larb_gen->ostd[larb->larbid] : NULL;

\tif (BIT(larb->larbid) & larb_gen->larb_direct_to_common_mask)
\t\treturn 0;
""",
)
edit(
    "drivers/memory/mtk-smi.c",
    "static const u8 mtk_smi_larb_mt6893_ostd[][SMI_LARB_PORT_NR_MAX] = {",
    """static const u8 mtk_smi_larb_mt6877_ostd[][SMI_LARB_PORT_NR_MAX] = {
\t[0] = {0x2, 0x2, 0x30, 0x6, 0x30,},
\t[1] = {0x2, 0x18, 0x8, 0xc, 0x28, 0x2, 0x18,},
};

static const u8 mtk_smi_larb_mt6893_ostd[][SMI_LARB_PORT_NR_MAX] = {""",
)
edit(
    "drivers/memory/mtk-smi.c",
    """static const struct mtk_smi_larb_gen mtk_smi_larb_mt8195 = {""",
    """static const struct mtk_smi_larb_gen mtk_smi_larb_mt6877 = {
\t.config_port                = mtk_smi_larb_config_port_gen2_general,
\t.flags_general\t\t    = MTK_SMI_FLAG_THRT_UPDATE | MTK_SMI_FLAG_SW_FLAG,
\t.ostd\t\t\t    = mtk_smi_larb_mt6877_ostd,
};

static const struct mtk_smi_larb_gen mtk_smi_larb_mt8195 = {""",
)
edit(
    "drivers/memory/mtk-smi.c",
    '\t{.compatible = "mediatek,mt8192-smi-larb", .data = &mtk_smi_larb_mt8192},\n',
    '\t{.compatible = "mediatek,mt8192-smi-larb", .data = &mtk_smi_larb_mt8192},\n'
    '\t{.compatible = "mediatek,mt6877-smi-larb", .data = &mtk_smi_larb_mt6877},\n',
)
edit(
    "drivers/memory/mtk-smi.c",
    """static const struct mtk_smi_common_plat mtk_smi_common_mt8195_vdo = {""",
    """static const struct mtk_smi_common_plat mtk_smi_common_mt6877 = {
\t.type     = MTK_SMI_GEN2,
\t.has_gals = true,
\t.bus_sel  = F_MMU1_LARB(1) | F_MMU1_LARB(2) | F_MMU1_LARB(5) |
\t\t    F_MMU1_LARB(6),
};

static const struct mtk_smi_common_plat mtk_smi_common_mt8195_vdo = {""",
)
edit(
    "drivers/memory/mtk-smi.c",
    '\t{.compatible = "mediatek,mt8192-smi-common", .data = &mtk_smi_common_mt8192},\n',
    '\t{.compatible = "mediatek,mt8192-smi-common", .data = &mtk_smi_common_mt8192},\n'
    '\t{.compatible = "mediatek,mt6877-smi-common", .data = &mtk_smi_common_mt6877},\n',
)

# --- arch/arm64/boot/dts/mediatek/mt6877-display.dtsi ---
edit(
    "arch/arm64/boot/dts/mediatek/mt6877-display.dtsi",
    "&soc {\n",
    "#include <dt-bindings/memory/mt6877-larb-port.h>\n\n&soc {\n",
)
edit(
    "arch/arm64/boot/dts/mediatek/mt6877-display.dtsi",
    "\tmutex: mutex@14001000 {",
    """\tsmi_common: smi@14002000 {
\t\tcompatible = "mediatek,mt6877-smi-common";
\t\treg = <0 0x14002000 0 0x1000>;
\t\tclocks = <&mmsys CLK_MM_SMI_COMMON>,
\t\t\t <&mmsys CLK_MM_SMI_INFRA>,
\t\t\t <&mmsys CLK_MM_SMI_GALS>,
\t\t\t <&mmsys CLK_MM_SMI_GALS>;
\t\tclock-names = "apb", "smi", "gals0", "gals1";
\t};

\tlarb0: larb@14003000 {
\t\tcompatible = "mediatek,mt6877-smi-larb";
\t\treg = <0 0x14003000 0 0x1000>;
\t\tmediatek,larb-id = <0>;
\t\tmediatek,smi = <&smi_common>;
\t\tclocks = <&clk26m>, <&clk26m>;
\t\tclock-names = "apb", "smi";
\t};

\tlarb1: larb@14004000 {
\t\tcompatible = "mediatek,mt6877-smi-larb";
\t\treg = <0 0x14004000 0 0x1000>;
\t\tmediatek,larb-id = <1>;
\t\tmediatek,smi = <&smi_common>;
\t\tclocks = <&clk26m>, <&clk26m>;
\t\tclock-names = "apb", "smi";
\t};

\tiommu0: m4u@14016000 {
\t\tcompatible = "mediatek,mt6877-iommu-mm";
\t\treg = <0 0x14016000 0 0x1000>;
\t\tinterrupts = <GIC_SPI 316 IRQ_TYPE_LEVEL_HIGH>;
\t\tclocks = <&mmsys CLK_MM_SMI_IOMMU>;
\t\tclock-names = "bclk";
\t\tmediatek,larbs = <&larb0>, <&larb1>;
\t\t#iommu-cells = <1>;
\t};

\tmutex: mutex@14001000 {""",
)
edit(
    "arch/arm64/boot/dts/mediatek/mt6877-display.dtsi",
    """\tovl0: ovl@14005000 {
\t\tcompatible = "mediatek,mt8192-disp-ovl";
\t\treg = <0 0x14005000 0 0x1000>;
\t\tinterrupts = <GIC_SPI 299 IRQ_TYPE_LEVEL_HIGH>;
\t\tclocks = <&mmsys CLK_MM_DISP_OVL0>;
\t};
""",
    """\tovl0: ovl@14005000 {
\t\tcompatible = "mediatek,mt8192-disp-ovl";
\t\treg = <0 0x14005000 0 0x1000>;
\t\tinterrupts = <GIC_SPI 299 IRQ_TYPE_LEVEL_HIGH>;
\t\tclocks = <&mmsys CLK_MM_DISP_OVL0>;
\t\tiommus = <&iommu0 M4U_PORT_L0_OVL_RDMA0>,
\t\t\t <&iommu0 M4U_PORT_L0_OVL_RDMA0_HDR>;
\t};
""",
)
edit(
    "arch/arm64/boot/dts/mediatek/mt6877-display.dtsi",
    """\tovl0_2l: ovl@14006000 {
\t\tcompatible = "mediatek,mt8192-disp-ovl-2l";
""",
    """\tovl0_2l: ovl@14006000 {
\t\t/* Unused by the main path; keep SMI bypass for the LK framebuffer. */
\t\tcompatible = "mediatek,mt8192-disp-ovl-2l";
""",
)
edit(
    "arch/arm64/boot/dts/mediatek/mt6877-display.dtsi",
    """\trdma0: rdma@14007000 {
\t\tcompatible = "mediatek,mt8192-disp-rdma",
\t\t\t     "mediatek,mt8183-disp-rdma";
\t\treg = <0 0x14007000 0 0x1000>;
\t\tinterrupts = <GIC_SPI 301 IRQ_TYPE_LEVEL_HIGH>;
\t\tmediatek,gce-client-reg = <&gce SUBSYS_1400XXXX 0x7000 0x1000>;
\t\tclocks = <&mmsys CLK_MM_DISP_RDMA0>;
\t};
""",
    """\trdma0: rdma@14007000 {
\t\tcompatible = "mediatek,mt8192-disp-rdma",
\t\t\t     "mediatek,mt8183-disp-rdma";
\t\treg = <0 0x14007000 0 0x1000>;
\t\tinterrupts = <GIC_SPI 301 IRQ_TYPE_LEVEL_HIGH>;
\t\tmediatek,gce-client-reg = <&gce SUBSYS_1400XXXX 0x7000 0x1000>;
\t\tclocks = <&mmsys CLK_MM_DISP_RDMA0>;
\t\tiommus = <&iommu0 M4U_PORT_L1_DISP_RDMA0>;
\t};
""",
)

# --- DT bindings ---
edit(
    "Documentation/devicetree/bindings/iommu/mediatek,iommu.yaml",
    "          - mediatek,mt6795-m4u  # generation two\n",
    "          - mediatek,mt6795-m4u  # generation two\n"
    "          - mediatek,mt6877-iommu-mm         # generation two\n",
)
edit(
    "Documentation/devicetree/bindings/iommu/mediatek,iommu.yaml",
    "      dt-binding/memory/mt6795-larb-port.h for mt6795,\n",
    "      dt-binding/memory/mt6795-larb-port.h for mt6795,\n"
    "      dt-binding/memory/mt6877-larb-port.h for mt6877,\n",
)
edit(
    "Documentation/devicetree/bindings/memory-controllers/mediatek,smi-common.yaml",
    "  generation 2: mt2712, mt6779, mt8167, mt8173, mt8183, mt8186, mt8188, mt8192 and mt8195.\n",
    "  generation 2: mt2712, mt6779, mt6877, mt8167, mt8173, mt8183, mt8186, mt8188, mt8192 and mt8195.\n",
)
edit(
    "Documentation/devicetree/bindings/memory-controllers/mediatek,smi-common.yaml",
    "          - mediatek,mt6795-smi-common\n"
    "          - mediatek,mt6893-smi-common\n",
    "          - mediatek,mt6795-smi-common\n"
    "          - mediatek,mt6877-smi-common\n"
    "          - mediatek,mt6893-smi-common\n",
)
edit(
    "Documentation/devicetree/bindings/memory-controllers/mediatek,smi-common.yaml",
    "            - mediatek,mt8192-smi-common\n"
    "            - mediatek,mt8195-smi-common-vdo\n",
    "            - mediatek,mt8192-smi-common\n"
    "            - mediatek,mt6877-smi-common\n"
    "            - mediatek,mt8195-smi-common-vdo\n",
)
edit(
    "Documentation/devicetree/bindings/memory-controllers/mediatek,smi-larb.yaml",
    "          - mediatek,mt6795-smi-larb\n"
    "          - mediatek,mt6893-smi-larb\n",
    "          - mediatek,mt6795-smi-larb\n"
    "          - mediatek,mt6877-smi-larb\n"
    "          - mediatek,mt6893-smi-larb\n",
)
edit(
    "Documentation/devicetree/bindings/memory-controllers/mediatek,smi-larb.yaml",
    "              - mediatek,mt8192-smi-larb\n"
    "              - mediatek,mt8195-smi-larb\n",
    "              - mediatek,mt8192-smi-larb\n"
    "              - mediatek,mt6877-smi-larb\n"
    "              - mediatek,mt8195-smi-larb\n",
)

print("apply ok")
