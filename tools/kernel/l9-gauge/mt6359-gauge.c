// SPDX-License-Identifier: GPL-2.0
/*
 * MediaTek MT6359 PMIC fuel gauge (read-only).
 *
 * The MT6359 FGADC is left initialized and running by the firmware
 * handoff (verified on ruby: CON0=0x2359, CON1=0x0030, CAR counting), so
 * this driver never configures the gauge.  It samples the battery voltage
 * through the mainline PMIC AUXADC IIO provider, reads the NCAR coulomb
 * counter for CURRENT_NOW and maps voltage to capacity with the mainline
 * power-supply OCV helpers and the vendor battery profile (five
 * temperature tables, T0=50C .. T4=-10C; 100% point per table row 0).
 *
 * Capacity anchors follow the vendor battery properties: KEEP_100=1
 * (hold 100% until the OCV estimate drops below 99) and the shutdown
 * gauge voltage 3.4 V (snap to 0%).
 */

#include <linux/iio/consumer.h>
#include <linux/jiffies.h>
#include <linux/math64.h>
#include <linux/minmax.h>
#include <linux/module.h>
#include <linux/mutex.h>
#include <linux/of.h>
#include <linux/platform_device.h>
#include <linux/power_supply.h>
#include <linux/property.h>
#include <linux/regmap.h>

/* vendor: include/linux/mfd/mt6359p/registers.h:542,555,556 */
#define MT6359_FGADC_CAR_CON0		0x0d16
#define MT6359_FGADC_CAR_CON1		0x0d18
#define MT6359_FGADC_NCAR_CON0		0x0d24
#define MT6359_FGADC_NCAR_CON1		0x0d26

/*
 * Battery voltage in uV from the BATADC (IIO channel 0) raw code.
 * The channel scale is VREF 1800 mV times the R_VAL_TEMP_3 divider 3.5
 * (vendor stores it as 35/10) over the 15-bit full scale:
 *   mV = raw * 1800 * 35 / (32768 * 10)
 * as in the vendor REG_to_MV_value() (vendor mt6359-gauge.c:352-363,
 * 407-411).  The IMP3 channel (id 12) is not the plain battery voltage.
 */
#define MT6359_GAUGE_VBAT_UV(reg) \
	((u64)(reg) * 6300ULL * 1000ULL / 32768ULL)

/*
 * NCAR raw -> 0.1 mAh units: the vendor applies CHARGE_LSB 85 per
 * 0.1 mAh (UNIT_CHARGE, vendor mt6359-gauge.c:33,689-706).
 */
#define MT6359_GAUGE_NCAR_UNIT(raw) \
	DIV_ROUND_CLOSEST_ULL((u64)(raw) * 85ULL, 100000ULL)

/* 0.1 mAh = 0.36 C, i.e. 360000 uA*s per unit */
#define MT6359_GAUGE_UA_PER_UNIT_S	360000ULL

/* vendor mt6877_battery_prop.dtsi: SHUTDOWN_GAUGE0_VOLTAGE=34000 (0.1mV) */
#define MT6359_GAUGE_SHUTDOWN_UV	3400000
/* vendor mt6877_battery_prop.dtsi: KEEP_100_PERCENT=1 */
#define MT6359_GAUGE_KEEP_100		1
/* Table temperature used until the vendor NTC decode is calibrated. */
#define MT6359_GAUGE_OCV_TEMP		25

struct mt6359_gauge {
	struct device *dev;
	struct regmap *regmap;
	struct iio_channel *chan_vbat;
	struct power_supply *psy;
	struct power_supply_battery_info *binfo;
	/* Coulomb counter state, protected by lock */
	struct mutex lock;
	s64 last_ncar;			/* 0.1 mAh, vendor sign */
	unsigned long last_jiffies;
	int cur_ua;
	bool full_latched;
};

static int mt6359_gauge_read_vbat_uv(struct mt6359_gauge *g, int *uv)
{
	int raw, ret;

	ret = iio_read_channel_raw(g->chan_vbat, &raw);
	if (ret < 0)
		return ret;
	if (raw <= 0 || raw > 0x7fff)
		return -ERANGE;

	*uv = (int)MT6359_GAUGE_VBAT_UV(raw);
	return 0;
}

static int mt6359_gauge_read_ncar(struct mt6359_gauge *g, s64 *units)
{
	u32 lo, hi, mag;
	s64 val;
	int ret;

	ret = regmap_read(g->regmap, MT6359_FGADC_NCAR_CON0, &lo);
	if (ret)
		return ret;
	ret = regmap_read(g->regmap, MT6359_FGADC_NCAR_CON1, &hi);
	if (ret)
		return ret;

	mag = (lo & 0xffff) | ((hi & 0x7fff) << 16);
	/* vendor sign encoding (mt6359_gauge.c:670-706) */
	if (hi & BIT(15))
		val = -(s64)(0x7fffffff - mag);
	else
		val = mag;

	if (val < 0)
		*units = -(s64)MT6359_GAUGE_NCAR_UNIT(-val);
	else
		*units = (s64)MT6359_GAUGE_NCAR_UNIT(val);
	return 0;
}

static int mt6359_gauge_get_current_ua(struct mt6359_gauge *g, int *ua)
{
	unsigned long now = jiffies, dt;
	s64 units, delta;
	int ret;

	mutex_lock(&g->lock);
	ret = mt6359_gauge_read_ncar(g, &units);
	if (ret)
		goto out;

	if (g->last_jiffies) {
		dt = now - g->last_jiffies;
		if (dt >= msecs_to_jiffies(5000)) {
			delta = units - g->last_ncar;
			dt = max(dt, 1UL);
			g->cur_ua = (int)clamp_t(s64,
					div_s64(delta * 1000 * (s64)MT6359_GAUGE_UA_PER_UNIT_S,
						(s64)jiffies_to_msecs(dt)),
					-10000000LL, 10000000LL);
			g->last_ncar = units;
			g->last_jiffies = now;
		}
	} else {
		g->last_ncar = units;
		g->last_jiffies = now;
	}

	*ua = g->cur_ua;
out:
	mutex_unlock(&g->lock);
	return ret;
}

static int mt6359_gauge_status(struct mt6359_gauge *g)
{
	union power_supply_propval val = { };
	int ret;

	ret = power_supply_get_property_from_supplier(g->psy,
						      POWER_SUPPLY_PROP_STATUS,
						      &val);
	if (ret)
		return POWER_SUPPLY_STATUS_UNKNOWN;

	switch (val.intval) {
	case POWER_SUPPLY_STATUS_CHARGING:
		return POWER_SUPPLY_STATUS_CHARGING;
	case POWER_SUPPLY_STATUS_FULL:
		return POWER_SUPPLY_STATUS_FULL;
	default:
		return POWER_SUPPLY_STATUS_DISCHARGING;
	}
}

static int mt6359_gauge_ocv_capacity(struct mt6359_gauge *g, int uv,
				     const struct power_supply_battery_ocv_table **tbl,
				     int *tbl_len)
{
	const struct power_supply_battery_ocv_table *table;
	int len = 0;

	if (!g->binfo || !g->binfo->ocv_table[0])
		return -ENODATA;

	table = power_supply_find_ocv2cap_table(g->binfo,
						MT6359_GAUGE_OCV_TEMP, &len);
	if (!table)
		return -ENODATA;

	if (tbl)
		*tbl = table;
	if (tbl_len)
		*tbl_len = len;

	return power_supply_ocv2cap_simple(table, len, uv);
}

static int mt6359_gauge_capacity(struct mt6359_gauge *g, int status)
{
	const struct power_supply_battery_ocv_table *table = NULL;
	int uv, cap, ret;

	ret = mt6359_gauge_read_vbat_uv(g, &uv);
	if (ret)
		return ret;

	cap = mt6359_gauge_ocv_capacity(g, uv, &table, NULL);
	if (cap < 0)
		return cap;

	if (MT6359_GAUGE_KEEP_100) {
		/* vendor KEEP_100: latch at the table 100% point while full */
		mutex_lock(&g->lock);
		if (status == POWER_SUPPLY_STATUS_FULL && table &&
		    uv >= table[0].ocv)
			g->full_latched = true;
		if (g->full_latched) {
			mutex_unlock(&g->lock);
			if (cap >= 99)
				return 100;
			mutex_lock(&g->lock);
			g->full_latched = false;
		}
		mutex_unlock(&g->lock);
	}

	/* vendor SHUTDOWN_GAUGE0_VOLTAGE: 0% anchor */
	if (uv <= MT6359_GAUGE_SHUTDOWN_UV)
		return 0;

	return cap;
}

static int mt6359_gauge_get_property(struct power_supply *psy,
				     enum power_supply_property psp,
				     union power_supply_propval *val)
{
	struct mt6359_gauge *g = power_supply_get_drvdata(psy);
	int status, ret, ua;

	switch (psp) {
	case POWER_SUPPLY_PROP_PRESENT:
		val->intval = 1;
		return 0;
	case POWER_SUPPLY_PROP_STATUS:
		val->intval = mt6359_gauge_status(g);
		return 0;
	case POWER_SUPPLY_PROP_VOLTAGE_NOW: {
		int uv;

		ret = mt6359_gauge_read_vbat_uv(g, &uv);
		if (ret)
			return ret;
		val->intval = uv;
		return 0;
	}
	case POWER_SUPPLY_PROP_CURRENT_NOW:
		ret = mt6359_gauge_get_current_ua(g, &ua);
		if (ret)
			return ret;
		val->intval = ua;
		return 0;
	case POWER_SUPPLY_PROP_CAPACITY:
		status = mt6359_gauge_status(g);
		ret = mt6359_gauge_capacity(g, status);
		if (ret < 0)
			return ret;
		val->intval = clamp(ret, 0, 100);
		return 0;
	case POWER_SUPPLY_PROP_TECHNOLOGY:
		val->intval = g->binfo ? g->binfo->technology
				       : POWER_SUPPLY_TECHNOLOGY_LION;
		return 0;
	case POWER_SUPPLY_PROP_HEALTH:
		val->intval = POWER_SUPPLY_HEALTH_GOOD;
		return 0;
	default:
		return -EINVAL;
	}
}

static const enum power_supply_property mt6359_gauge_props[] = {
	POWER_SUPPLY_PROP_PRESENT,
	POWER_SUPPLY_PROP_STATUS,
	POWER_SUPPLY_PROP_VOLTAGE_NOW,
	POWER_SUPPLY_PROP_CURRENT_NOW,
	POWER_SUPPLY_PROP_CAPACITY,
	POWER_SUPPLY_PROP_TECHNOLOGY,
	POWER_SUPPLY_PROP_HEALTH,
};

static const struct power_supply_desc mt6359_gauge_desc = {
	.name		= "mt6359-gauge",
	.type		= POWER_SUPPLY_TYPE_BATTERY,
	.properties	= mt6359_gauge_props,
	.num_properties	= ARRAY_SIZE(mt6359_gauge_props),
	.get_property	= mt6359_gauge_get_property,
};

static int mt6359_gauge_probe(struct platform_device *pdev)
{
	struct power_supply_config psy_cfg = { };
	struct mt6359_gauge *g;
	u32 car0, car1;
	int ret;

	g = devm_kzalloc(&pdev->dev, sizeof(*g), GFP_KERNEL);
	if (!g)
		return -ENOMEM;

	g->dev = &pdev->dev;
	/*
	 * Under the SoC PMIC wrapper the regmap lives on the pwrap device,
	 * i.e. the parent of the mt6397 MFD (grandparent here); the MFD
	 * itself creates no regmap (see mt6359-auxadc.c probe comment).
	 */
	g->regmap = dev_get_regmap(g->dev->parent, NULL);
	if (!g->regmap && g->dev->parent && g->dev->parent->parent)
		g->regmap = dev_get_regmap(g->dev->parent->parent, NULL);
	if (!g->regmap)
		return dev_err_probe(g->dev, -ENODEV, "no parent regmap\n");

	mutex_init(&g->lock);

	g->chan_vbat = devm_iio_channel_get(g->dev, "voltage");
	if (IS_ERR(g->chan_vbat))
		return dev_err_probe(g->dev, PTR_ERR(g->chan_vbat),
				     "no voltage channel\n");

	psy_cfg.drv_data = g;
	psy_cfg.fwnode = dev_fwnode(g->dev);
	g->psy = devm_power_supply_register(g->dev, &mt6359_gauge_desc,
					    &psy_cfg);
	if (IS_ERR(g->psy))
		return dev_err_probe(g->dev, PTR_ERR(g->psy),
				     "failed to register power supply\n");

	ret = power_supply_get_battery_info(g->psy, &g->binfo);
	if (ret) {
		dev_warn(g->dev, "no usable monitored-battery profile (%d), capacity disabled\n",
			 ret);
		g->binfo = NULL;
	}

	if (!regmap_read(g->regmap, MT6359_FGADC_CAR_CON0, &car0) &&
	    !regmap_read(g->regmap, MT6359_FGADC_CAR_CON1, &car1))
		dev_info(g->dev, "FGADC car=%08x (read-only)\n",
			 (car1 << 16) | (car0 & 0xffff));

	return 0;
}

static const struct of_device_id mt6359_gauge_of_match[] = {
	{ .compatible = "mediatek,mt6359-gauge" },
	{ }
};
MODULE_DEVICE_TABLE(of, mt6359_gauge_of_match);

static struct platform_driver mt6359_gauge_driver = {
	.probe = mt6359_gauge_probe,
	.driver = {
		.name = "mt6359-gauge",
		.of_match_table = mt6359_gauge_of_match,
	},
};
module_platform_driver(mt6359_gauge_driver);

MODULE_DESCRIPTION("MediaTek MT6359 PMIC fuel gauge (read-only)");
MODULE_LICENSE("GPL");
