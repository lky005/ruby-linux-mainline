// SPDX-License-Identifier: GPL-2.0-only
/*
 * MediaTek MT6877 MFG_AO PLL provider.
 *
 * The MFGAO block at 0x13fa0000 holds MFGPLL1/MFGPLL4 which feed the GPU
 * clock tree (mfg_internal{1,2}_sel -> mfg_internal{1,2}_ck -> mfgcfg_bg3d).
 * The block lives inside the MFG power domain, therefore registers are only
 * touched from clk prepare/unprepare, i.e. while the panfrost driver has the
 * power domains enabled.
 *
 * Programming sequence follows the vendor gpufreq driver
 * (mtk_gpufreq_plat.c): CON1 = SDM_PCW_CHG | POSDIV | PCW, 20us delay,
 * then CON0 |= EN | GLITCH_FREE_EN.
 *
 * The programmed PCW/POSDIV are cached because CON1 readback is not
 * reliable on this block; rate decoding uses the values that were written.
 */
#include <linux/clk-provider.h>
#include <linux/delay.h>
#include <linux/io.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/platform_device.h>

#define MFGPLL1_CON0		0x08
#define MFGPLL1_CON1		0x0c
#define MFGPLL4_CON0		0x38
#define MFGPLL4_CON1		0x3c

#define PLL_EN			BIT(0)
#define PLL_GLITCH_FREE_EN	BIT(4)
#define SDM_PCW_CHG		BIT(31)
#define POSDIV_SHIFT		24
#define POSDIV_MASK		GENMASK(26, 24)
#define PCW_MASK		GENMASK(21, 0)

#define MFGAO_FIN_MHZ		26
#define MFGAO_DDS_SHIFT		14
#define MFGAO_ROUNDING_VALUE	5
#define MFGAO_DEFAULT_RATE	950000000UL
#define MFGAO_NR_CLK		2

struct mfgao_pll {
	struct clk_hw hw;
	void __iomem *base;
	u32 con0_ofs;
	u32 con1_ofs;
	unsigned long rate;
	u32 pcw;
	u32 posdiv;
	bool prepared;
};

static u32 mfgao_pll_pcw(unsigned long rate, u32 posdiv)
{
	u64 freq_khz = rate / 1000;
	u64 v = freq_khz / 100;

	v <<= posdiv;
	v <<= MFGAO_DDS_SHIFT;
	v /= MFGAO_FIN_MHZ;
	v += MFGAO_ROUNDING_VALUE;
	return (u32)(v / 10);
}

static unsigned long mfgao_pll_rate_from_pcw(u32 pcw, u32 posdiv)
{
	return DIV_ROUND_CLOSEST_ULL((u64)pcw * 26000000ULL,
				     1ULL << (MFGAO_DDS_SHIFT + posdiv));
}

static u32 mfgao_pll_posdiv_for_rate(unsigned long rate)
{
	/*
	 * Match the vendor gpufreq table: POSDIV /2 above the 950 MHz
	 * sign-off point, /4 for 375-950 MHz, then /8 and /16 below.
	 */
	if (rate > 950000000UL)
		return 1;	/* POSDIV /2 */
	if (rate >= 375000000UL)
		return 2;	/* POSDIV /4 */
	if (rate >= 187500000UL)
		return 3;	/* POSDIV /8 */
	return 4;		/* POSDIV /16 */
}

static int mfgao_pll_program(struct mfgao_pll *pll)
{
	u32 posdiv = mfgao_pll_posdiv_for_rate(pll->rate);
	u32 pcw = mfgao_pll_pcw(pll->rate, posdiv);
	u32 val;

	val = SDM_PCW_CHG | (posdiv << POSDIV_SHIFT) | pcw;
	writel(val, pll->base + pll->con1_ofs);
	udelay(20);
	val = readl(pll->base + pll->con0_ofs);
	writel(val | PLL_EN | PLL_GLITCH_FREE_EN, pll->base + pll->con0_ofs);
	udelay(20);

	pll->pcw = pcw;
	pll->posdiv = posdiv;
	pll->prepared = true;
	return 0;
}

static int mfgao_pll_prepare(struct clk_hw *hw)
{
	struct mfgao_pll *pll = container_of(hw, struct mfgao_pll, hw);

	return mfgao_pll_program(pll);
}

static void mfgao_pll_unprepare(struct clk_hw *hw)
{
	struct mfgao_pll *pll = container_of(hw, struct mfgao_pll, hw);

	if (!pll->prepared)
		return;
	writel(readl(pll->base + pll->con0_ofs) & ~PLL_EN,
	       pll->base + pll->con0_ofs);
	pll->prepared = false;
}

/* Cached state: reading the PLL registers outside the powered window aborts. */
static int mfgao_pll_is_enabled(struct clk_hw *hw)
{
	struct mfgao_pll *pll = container_of(hw, struct mfgao_pll, hw);

	return pll->prepared;
}

static unsigned long mfgao_pll_recalc_rate(struct clk_hw *hw,
					   unsigned long parent_rate)
{
	struct mfgao_pll *pll = container_of(hw, struct mfgao_pll, hw);

	return mfgao_pll_rate_from_pcw(pll->pcw, pll->posdiv);
}

static int mfgao_pll_determine_rate(struct clk_hw *hw,
				    struct clk_rate_request *req)
{
	if (!req->rate)
		return -EINVAL;
	return 0;
}

static int mfgao_pll_set_rate(struct clk_hw *hw, unsigned long rate,
			      unsigned long parent_rate)
{
	struct mfgao_pll *pll = container_of(hw, struct mfgao_pll, hw);

	if (!rate)
		return -EINVAL;
	if (rate > 1900000000UL || rate < 125000000UL)
		return -EINVAL;

	pll->rate = rate;
	if (pll->prepared)
		return mfgao_pll_program(pll);

	return 0;
}

static const struct clk_ops mfgao_pll_ops = {
	.prepare = mfgao_pll_prepare,
	.unprepare = mfgao_pll_unprepare,
	.is_enabled = mfgao_pll_is_enabled,
	.recalc_rate = mfgao_pll_recalc_rate,
	.determine_rate = mfgao_pll_determine_rate,
	.set_rate = mfgao_pll_set_rate,
};

static const struct {
	const char *name;
	u32 con0_ofs;
	u32 con1_ofs;
} mfgao_plls[MFGAO_NR_CLK] = {
	{ "mfg_ao_mfgpll1", MFGPLL1_CON0, MFGPLL1_CON1 },
	{ "mfg_ao_mfgpll4", MFGPLL4_CON0, MFGPLL4_CON1 },
};

static int clk_mt6877_mfgao_probe(struct platform_device *pdev)
{
	struct clk_hw_onecell_data *clk_data;
	struct device *dev = &pdev->dev;
	void __iomem *base;
	int i, ret;

	base = devm_platform_ioremap_resource(pdev, 0);
	if (IS_ERR(base))
		return PTR_ERR(base);
	clk_data = devm_kzalloc(dev, struct_size(clk_data, hws, MFGAO_NR_CLK),
				GFP_KERNEL);
	if (!clk_data)
		return -ENOMEM;
	clk_data->num = MFGAO_NR_CLK;

	for (i = 0; i < MFGAO_NR_CLK; i++) {
		struct mfgao_pll *pll;
		struct clk_init_data init = {
			.name = mfgao_plls[i].name,
			.ops = &mfgao_pll_ops,
			.parent_names = NULL,
			.num_parents = 0,
			.flags = CLK_GET_RATE_NOCACHE,
		};

		pll = devm_kzalloc(dev, sizeof(*pll), GFP_KERNEL);
		if (!pll)
			return -ENOMEM;
		pll->base = base;
		pll->con0_ofs = mfgao_plls[i].con0_ofs;
		pll->con1_ofs = mfgao_plls[i].con1_ofs;
		pll->rate = MFGAO_DEFAULT_RATE;
		pll->posdiv = mfgao_pll_posdiv_for_rate(pll->rate);
		pll->pcw = mfgao_pll_pcw(pll->rate, pll->posdiv);
		pll->hw.init = &init;

		ret = devm_clk_hw_register(dev, &pll->hw);
		if (ret)
			return ret;
		clk_data->hws[i] = &pll->hw;
	}

	return of_clk_add_hw_provider(dev->of_node, of_clk_hw_onecell_get,
				      clk_data);
}

static const struct of_device_id of_match_clk_mt6877_mfgao[] = {
	{ .compatible = "mediatek,mt6877-mfgao" },
	{ /* sentinel */ }
};
MODULE_DEVICE_TABLE(of, of_match_clk_mt6877_mfgao);

static struct platform_driver clk_mt6877_mfgao_drv = {
	.probe = clk_mt6877_mfgao_probe,
	.driver = {
		.name = "clk-mt6877-mfgao",
		.of_match_table = of_match_clk_mt6877_mfgao,
	},
};
module_platform_driver(clk_mt6877_mfgao_drv);

MODULE_DESCRIPTION("MediaTek MT6877 MFG_AO PLLs");
MODULE_LICENSE("GPL");
