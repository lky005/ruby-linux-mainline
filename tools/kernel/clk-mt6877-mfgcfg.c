// SPDX-License-Identifier: GPL-2.0-only
/*
 * MediaTek MT6877 mfgcfg clock controller
 *
 * The GPU bus gate (BG3D) lives in the mfgcfg block at 0x13fbf000.
 * The same block needs the ASYNC bridge / Q-channel setup before the GPU
 * can submit jobs.  Run that sequence from the gate prepare callback,
 * while the MFG power domains are already enabled.
 *
 * Vendor reference: clk-mt6877-mfgcfg.c (register layout: STA 0x00,
 * SET 0x04, CLR 0x08, bit 0) and the iOS XNU RubyGPU power path for the
 * mfg020/mfg0b0/mfg0b4/mfg170/mfg178 sequence.
 */
#include <linux/clk-provider.h>
#include <linux/delay.h>
#include <linux/io.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/platform_device.h>

#define MFGCFG_STA		0x00
#define MFGCFG_SET		0x04
#define MFGCFG_CLR		0x08
#define MFGCFG_BG3D_BIT		0
#define MFGCFG_NR_CLK		1

struct mfgcfg_clock {
	struct clk_hw hw;
	void __iomem *base;
};

static const char * const mfgcfg_parents[] = { "mfg_internal2_ck" };

/*
 * GPU bus bring-up, mirroring the iOS XNU RubyGPU power path:
 * enable the four core async bridges, clear the Q-channel overrides,
 * switch QCHANNEL to handshake mode and wait for bus idle.
 */
static void mfgcfg_bus_setup(struct mfgcfg_clock *mfg)
{
	u32 val;
	int i;

	val = readl(mfg->base + 0x020);
	writel(val | (0xfu << 22), mfg->base + 0x020);
	val = readl(mfg->base + 0x0b0);
	writel(val & ~((1u << 21) | (1u << 10)), mfg->base + 0x0b0);
	writel(1, mfg->base + 0x0b4);
	writel(3, mfg->base + 0x170);
	for (i = 0; i < 1000; i++) {
		if (readl(mfg->base + 0x178) & BIT(2))
			break;
		udelay(10);
	}
}

static int mfgcfg_clk_prepare(struct clk_hw *hw)
{
	struct mfgcfg_clock *mfg = container_of(hw, struct mfgcfg_clock, hw);

	mfgcfg_bus_setup(mfg);
	return 0;
}

static int mfgcfg_clk_enable(struct clk_hw *hw)
{
	struct mfgcfg_clock *mfg = container_of(hw, struct mfgcfg_clock, hw);

	writel(BIT(MFGCFG_BG3D_BIT), mfg->base + MFGCFG_CLR);
	return 0;
}

static void mfgcfg_clk_disable(struct clk_hw *hw)
{
	struct mfgcfg_clock *mfg = container_of(hw, struct mfgcfg_clock, hw);

	writel(BIT(MFGCFG_BG3D_BIT), mfg->base + MFGCFG_SET);
}

static int mfgcfg_clk_is_enabled(struct clk_hw *hw)
{
	struct mfgcfg_clock *mfg = container_of(hw, struct mfgcfg_clock, hw);

	return !(readl(mfg->base + MFGCFG_STA) & BIT(MFGCFG_BG3D_BIT));
}

static const struct clk_ops mfgcfg_clk_ops = {
	.prepare = mfgcfg_clk_prepare,
	.enable = mfgcfg_clk_enable,
	.disable = mfgcfg_clk_disable,
	.is_enabled = mfgcfg_clk_is_enabled,
};

static int clk_mt6877_mfgcfg_probe(struct platform_device *pdev)
{
	struct clk_hw_onecell_data *clk_data;
	struct mfgcfg_clock *mfg;
	struct clk_init_data init = {
		.name = "mfgcfg_bg3d",
		.ops = &mfgcfg_clk_ops,
		.parent_names = mfgcfg_parents,
		.num_parents = ARRAY_SIZE(mfgcfg_parents),
		.flags = CLK_SET_RATE_PARENT,
	};
	int ret;

	mfg = devm_kzalloc(&pdev->dev, sizeof(*mfg), GFP_KERNEL);
	if (!mfg)
		return -ENOMEM;

	mfg->base = devm_platform_ioremap_resource(pdev, 0);
	if (IS_ERR(mfg->base))
		return PTR_ERR(mfg->base);
	mfg->hw.init = &init;

	clk_data = devm_kzalloc(&pdev->dev,
				struct_size(clk_data, hws, MFGCFG_NR_CLK),
				GFP_KERNEL);
	if (!clk_data)
		return -ENOMEM;
	clk_data->num = MFGCFG_NR_CLK;

	ret = devm_clk_hw_register(&pdev->dev, &mfg->hw);
	if (ret)
		return ret;
	clk_data->hws[0] = &mfg->hw;

	return of_clk_add_hw_provider(pdev->dev.of_node,
				      of_clk_hw_onecell_get, clk_data);
}

static const struct of_device_id of_match_clk_mt6877_mfgcfg[] = {
	{ .compatible = "mediatek,mt6877-mfgcfg" },
	{ /* sentinel */ }
};
MODULE_DEVICE_TABLE(of, of_match_clk_mt6877_mfgcfg);

static struct platform_driver clk_mt6877_mfgcfg_drv = {
	.probe = clk_mt6877_mfgcfg_probe,
	.driver = {
		.name = "clk-mt6877-mfgcfg",
		.of_match_table = of_match_clk_mt6877_mfgcfg,
	},
};
module_platform_driver(clk_mt6877_mfgcfg_drv);

MODULE_DESCRIPTION("MediaTek MT6877 mfgcfg clock controller");
MODULE_LICENSE("GPL");
