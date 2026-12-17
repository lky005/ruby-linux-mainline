#!/bin/sh
# S5 investigation: read-only scan of vendor + mainline power-off paths.
export PATH="$HOME/.local/bin:$PATH"
V=/path/to/vendor-full
M=/path/to/ruby-linux-src

echo "== 1. vendor spm_v4 system_off/SPM_CMD =="
rg -n -g '*.c' -g '*.h' -e 'system_off' -e 'SYSTEM_OFF' -e 'SPM_CMD' "$V/drivers/misc/mediatek/base/power/spm_v4" 2>/dev/null | head -60

echo "== 2. vendor spm_v4 Kconfig/Makefile soc =="
rg -n -e 'k6877' -e 'mt6877' -e 'CONFIG_MTK_SPM' "$V/drivers/misc/mediatek/base/power/spm_v4/Kconfig" "$V/drivers/misc/mediatek/base/power/spm_v4/Makefile" 2>/dev/null | head -40

echo "== 3. vendor pm_power_off/mtk_power_off hooks =="
rg -n -g '*.c' -e 'pm_power_off' -e 'mtk_power_off' -e 'machine_power_off' "$V/drivers/misc/mediatek" "$V/drivers/soc/mediatek" 2>/dev/null | head -80

echo "== 4. vendor pmic poweroff (mt6359/mt6359p/mt6360/common) =="
rg -n -i -g '*.c' -g '*.h' -e 'power_off' -e 'poweroff' -e 'shutdown' "$V/drivers/misc/mediatek/pmic/mt6359" "$V/drivers/misc/mediatek/pmic/mt6359p" "$V/drivers/misc/mediatek/pmic/mt6360" "$V/drivers/misc/mediatek/pmic/common" 2>/dev/null | head -80

echo "== 5. vendor DT spm/mt6359 nodes =="
rg -n -g '*.dts' -g '*.dtsi' -e 'spm' -e 'mt6359' "$V/arch/arm64/boot/dts" 2>/dev/null | head -30

echo "== 6. mainline psci SYSTEM_OFF/pm_power_off =="
rg -n -e 'SYSTEM_OFF' -e 'pm_power_off' "$M/drivers/firmware/psci" 2>/dev/null | head -40

echo "== 7. mainline soc/mediatek poweroff-ish files =="
rg -ln -g '*.c' -g 'Kconfig*' -e 'system_off' -e 'power_off' "$M/drivers/soc/mediatek" 2>/dev/null | head -30

echo "== 8. ruby DTS psci/spm grep =="
rg -n -e 'psci' -g '*.dts' -g '*.dtsi' "$M/arch/arm64/boot/dts/mediatek" 2>/dev/null | head -40
echo "-- spm in mt6877 files --"
ls "$M/arch/arm64/boot/dts/mediatek" | grep -E '6877|ruby' || true
rg -n -i -e 'spm' -g '*.dts*' "$M/arch/arm64/boot/dts/mediatek" 2>/dev/null | head -40

echo "== 9. old project notes poweroff =="
rg -n -e 'poweroff' -e '关机' -e '断电' /path/to/ruby-mainline/notes 2>/dev/null | head -40

echo "== 10. LK dirs in WSL home =="
find "$HOME" -maxdepth 2 -iname '*lk*' -type d 2>/dev/null | head -20