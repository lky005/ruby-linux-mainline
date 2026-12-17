#!/usr/bin/env python3
"""L12 volume keys: apply DT + config changes on topic/keys-power.

  1. lk-adapt: MT6359 keys -> add homekey child (volume up, TOPSTATUS bit3)
  2. ruby.dts: turn the LK keypad shell node (kp@10010000) into a
     mainline mt6779-keypad with a 1x1 keymap (volume down, KP_MEM1 bit0)
  3. ruby.config: build PMIC keys and KPD in (rootfs carries no modules)
"""
import io
import re

K = "/path/to/ruby-linux-src"
LKADAPT = K + "/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby-lk-adapt.dtsi"
RUBYDTS = K + "/arch/arm64/boot/dts/mediatek/mt6877-xiaomi-ruby.dts"
FRAG = "/path/to/ruby-linux/tools/kernel/ruby.config"


def find(lines, pred, start=0):
    for i in range(start, len(lines)):
        if pred(lines[i]):
            return i
    return -1


# --- 1: lk-adapt homekey child --------------------------------------------
L = io.open(LKADAPT, encoding="utf-8").readlines()

if not any("KEY_VOLUMEUP" in l for l in L):
    ki = find(L, lambda l: l.strip() == "keys {")
    assert ki >= 0, "keys node not found"
    pi = find(L, lambda l: "linux,keycodes = <KEY_POWER>" in l, ki)
    assert pi >= 0, "pwrkey child not found"
    ci = find(L, lambda l: l.strip() == "};", pi)
    assert ci >= 0, "pwrkey close not found"
    ind = L[ki][: len(L[ki]) - len(L[ki].lstrip())]
    L[ci + 1:ci + 1] = [
        "\n",
        ind + "\thomekey {\n",
        ind + "\t\tlinux,keycodes = <KEY_VOLUMEUP>;\n",
        ind + "\t};\n",
    ]
    print("lk-adapt: homekey child added")

with io.open(LKADAPT, "w", encoding="utf-8", newline="\n") as f:
    f.writelines(L)

# --- 2: ruby.dts keypad override ------------------------------------------
S = io.open(RUBYDTS, encoding="utf-8").read()

inc = "#include <dt-bindings/input/linux-event-codes.h>\n"
if inc not in S:
    anchor = "#include <dt-bindings/thermal/mediatek,lvts-thermal.h>\n"
    assert anchor in S, "include anchor not found"
    S = S.replace(anchor, anchor + inc, 1)
    print("ruby.dts: linux-event-codes include added")

block = """
/*
 * Volume keys: the up key is wired to the MT6359 home key input, the down
 * key to the SoC keypad (KP_MEM1 bit 0 => row 0, column 0).  The keypad
 * pinmux and scan selection are left as the LK bootloader configured them.
 */
&keypad {
	compatible = "mediatek,mt6779-keypad";
	/delete-property/ mediatek,boot_mode;
	interrupts = <GIC_SPI 106 IRQ_TYPE_EDGE_RISING>;
	clocks = <&clk26m>;
	clock-names = "kpd";
	keypad,num-rows = <1>;
	keypad,num-columns = <1>;
	linux,keymap = <0 0 KEY_VOLUMEDOWN>;
	debounce-delay-ms = <16>;
	status = "okay";
};
"""

m = re.search(r"\n/\*\n \* Volume keys:.*?\n&keypad \{.*?\n\};\n", S, re.S)
if m:
    S = S[:m.start()] + block + S[m.end():]
    print("ruby.dts: keypad override rewritten")
else:
    S = S.rstrip("\n") + "\n" + block
    print("ruby.dts: keypad override appended")

with io.open(RUBYDTS, "w", encoding="utf-8", newline="\n") as f:
    f.write(S)

# --- 3: config fragment ----------------------------------------------------
F = io.open(FRAG, encoding="utf-8").read()
if "CONFIG_KEYBOARD_MTK_PMIC=y" not in F:
    F = F.rstrip("\n") + """

# Volume keys: MT6359 PMIC homekey (volume up) and the SoC KPD (volume
# down).  Built-in because the rootfs carries no modules for this kernel.
CONFIG_KEYBOARD_MTK_PMIC=y
CONFIG_KEYBOARD_MT6779=y
"""
    io.open(FRAG, "w", encoding="utf-8", newline="\n").write(F)
    print("ruby.config: key drivers enabled")

print("done")
