#!/usr/bin/env python3
"""Generate mt6877-xiaomi-ruby-lk-adapt.dtsi (NON-UPSTREAMABLE LK shell).

Extracts the LK-referenced top-level nodes (lk-paths.txt & dtbo.img __fixups__
targets from boot-m2.dtb), strips raw numeric phandle references so nothing
collides with our mainline mt6877.dtsi, disables Linux probing on placeholder
nodes, and preserves the exact __symbols__ labels needed by dtbo.img overlay.
"""
import subprocess
import sys

BOOT_M2_DTB = "/path/to/ruby-mainline/artifacts/m2/boot-m2.dtb"
LK_PATHS = "/path/to/artifacts/l1/lk-paths.txt"
OUT = sys.argv[1] if len(sys.argv) > 1 else "/path/to/ruby-linux/tools/kernel/dts/mt6877-xiaomi-ruby-lk-adapt.dtsi"

# Already provided cleanly by mainline mt6877.dtsi + mt6877-xiaomi-ruby.dts
SKIP_TOP = {
    "aliases", "chosen", "cpus", "psci", "timer", "reserved-memory",
    "power-controller@10006000",
}

# Nodes whose status must NOT be forced disabled (LK reads or dtbo overlays them)
KEEP_ENABLED_TOP = {
    "memory", "clocks", "clkitg", "dummy26m", "memory-ssmr-features",
    "lk_charger", "ruby_charger", "rubypro_charger", "rubyplus_charger",
    "ruby_pd_cp_manager", "rubypro_pd_cp_manager", "rubyplus_pd_cp_manager",
    "mtk_lpm", "dsi@14013000", "mtkfb", "odm",
    "sleep@10006000", "dramc@10230000", "scp@10500000",
    "pwrap@10026000",
}

# Stock display nodes are kept only for LK path compatibility.  Replace their
# compatibles so Linux does not bind them on top of our /soc display nodes.
DISPLAY_PLACEHOLDERS = {
    "dispsys_config@14000000": "mediatek,ruby-dispsys-placeholder",
    "disp_mutex@14001000": "mediatek,ruby-disp-mutex-placeholder",
    "dsi@14013000": "mediatek,ruby-dsi-placeholder",
    "disp_dsc_wrap@14012000": "mediatek,ruby-dsc-placeholder",
}

# Extra top-level nodes looked up by LK via compatible/path (not in lk-paths.txt)
EXTRA_LK_TOP = {
    "sleep@10006000", "dramc@10230000", "scp@10500000",
    "sleep_reg_md@1000f000",
    "sleep_sram@1001e000", "sleep_sram@1001f000",
    "sleep_sram@10020000", "sleep_sram@10021000",
}

# Exact symbol -> DT path mapping required by stock dtbo.img __fixups__
# (ssusb and u2port0 are already labeled on mainline /soc/* in mt6877.dtsi)
DTBO_SYMBOLS = {
    "odm": "/odm",
    "mt6360_pmu": "/i2c5@11d00000/mt6360_pmu_dts",
    "pio": "/pinctrl",
    "mt6360_pmic": "/i2c5@11d00000/mt6360_pmic_dts",
    "mt6360_typec": "/type_c_port0",
    "mtkfb": "/mtkfb",
    "dispsys_config": "/dispsys_config@14000000",
    "spi5": "/spi5@11019000",
    "mt_pmic_vfp_ldo_reg": "/i2c5@11d00000/mt6360_ldo_dts/ldo1",
    "goodix_fp": "/fingerprint",
    "gps": "/gps@18C00000",
    "accdet": "/accdet",
    "keypad": "/kp@10010000",
    "ps5169": "/i2c6@11f00000/ps5169@28",
    "i2c3": "/i2c3@11cb0000",
    "spi1": "/spi1@11010000",
    "mt_pmic_vmc_ldo_reg": "/i2c5@11d00000/mt6360_ldo_dts/ldo3",
    "mt_pmic_vtp_ldo_reg": "/i2c5@11d00000/mt6360_ldo_dts/ldo2",
    "spi3": "/spi3@11013000",
    "sound": "/sound",
    "mt6359_snd": "/mt6359_snd",
    "afe": "/mt6877-afe-pcm@11210000",
    "snd_audio_dsp": "/snd_audio_dsp",
    "i2c7": "/i2c7@11d01000",
    "i2c0": "/i2c0@11e00000",
    "kd_camera_hw1": "/kd_camera_hw1@1a004000",
    "mt_pmic_vcamio_ldo_reg": "/pwrap@10026000/mt6359-pmic/mt6359regulator/ldo_vcamio",
    "i2c9": "/i2c9@11d03000",
    "i2c2": "/i2c2@11d21000",
    "i2c4": "/i2c4@11d22000",
    "camera_af_hw_node": "/camera_af_hw_node",
    "mmc0": "/mmc@11230000",
    "mmc1": "/mmc@11240000",
    "mt_pmic_vibr_ldo_reg": "/pwrap@10026000/mt6359-pmic/mt6359regulator/ldo_vibr",
    "disp_leds": "/disp_leds",
    "dsi0": "/dsi@14013000",
    "i2c11": "/i2c11@11281000",
    "bat_gm30": "/battery",
    "irtx_pwm": "/irtx_pwm",
    "ruby_charger": "/ruby_charger",
    "rubypro_charger": "/rubypro_charger",
    "rubyplus_charger": "/rubyplus_charger",
    "ruby_pd_cp_manager": "/ruby_pd_cp_manager",
    "rubypro_pd_cp_manager": "/rubypro_pd_cp_manager",
    "rubyplus_pd_cp_manager": "/rubyplus_pd_cp_manager",
    "auxadc": "/auxadc@11001000",
    "md_auxadc": "/md_auxadc",
    "pmic_clock_buffer_ctrl": "/pmic_clock_buffer_ctrl",
    "i2c1": "/i2c1@11d20000",
    "i2c5": "/i2c5@11d00000",
    "i2c6": "/i2c6@11f00000",
    "i2c8": "/i2c8@11d02000",
    "i2c10": "/i2c10@11280000",
    "gpio_usage_mapping": "/gpio_usage_mapping",
    "gpio": "/gpio@10005000",
    "mrdump_ext_rst": "/mrdump_ext_rst",
    "msdc1_ins": "/msdc1_ins",
    "subpmic_pmu_eint": "/subpmic_pmu_eint",
    "irq_nfc": "/irq_nfc",
    "touch_panel": "/touch_panel",
    "dsi_te": "/dsi_te",
    "md1_sim1_hot_plug_eint": "/md1_sim1_hot_plug_eint",
    "md1_sim2_hot_plug_eint": "/md1_sim2_hot_plug_eint",
    "touch": "/touch",
}
PATH_TO_LABEL = {v: k for k, v in DTBO_SYMBOLS.items()}

STRIP_PROP_EXACT = {
    "phandle", "linux,phandle", "clocks", "resets", "phys", "dmas", "iommus",
    "power-domains", "mboxes", "interrupt-parent", "interrupts",
    "interrupts-extended", "interrupt-controller", "#interrupt-cells",
    "mediatek,larb", "mediatek,mailbox-gce", "fake-engine", "gce-subsys",
    "gce-events", "operating-points-v2", "nvmem-cells", "extcon",
    "gpio", "gpios", "cd-gpios", "wp-gpios", "reset-gpios", "enable-gpios",
    "cs-gpios", "backlight", "panel", "remote-endpoint", "sound-dai",
    "memory-region", "dma-coherent", "cpu", "thermal-sensors",
    "cooling-device", "io-channels", "pwms", "hwlocks", "mbox-names",
    "clock-names", "reset-names", "phy-names", "dma-names",
    "mediatek,cci", "mediatek,vcp", "mediatek,scp", "mediatek,sspm",
    "mediatek,usb-wakeup", "mediatek,syscon-usb", "mediatek,infracfg",
    "mediatek,pericfg", "mediatek,topckgen", "mediatek,apmixedsys",
    "mediatek,dispsys", "mediatek,mmsys", "mediatek,gce",
    "mt6360pd,intr_gpio", "mt6360pd,pcb_gpio",
    "qcom,icc-id",
}


def should_strip_prop(line: str) -> bool:
    s = line.strip()
    if "=" not in s and not s.endswith(";"):
        return False
    prop = s.split("=", 1)[0].strip().rstrip(";")
    if prop in STRIP_PROP_EXACT:
        return True
    if prop.startswith("pinctrl-") or prop.endswith("-supply") or prop.endswith("-gpios") or prop.endswith("-gpio"):
        return True
    if "phandle" in prop:
        return True
    return False


def extract_child_blocks(block):
    """Return direct child node blocks from a top-level node block."""
    children = []
    i = 1
    while i < len(block) - 1:
        line = block[i]
        s = line.strip()
        if s.endswith("{") and line.startswith("\t\t") and not line.startswith("\t\t\t"):
            depth = 0
            j = i
            while j < len(block):
                depth += block[j].count("{") - block[j].count("}")
                if depth == 0:
                    break
                j += 1
            children.extend(block[i:j + 1])
            i = j + 1
        else:
            i += 1
    return [line for line in children if not line.strip().startswith("phandle")]


# MT6359 rails that are enabled by the bootloader and must stay on.
MT6359_ALWAYS_ON = {
    "buck_vs1", "buck_vs2", "buck_vcore", "buck_vproc1", "buck_vproc2",
    "buck_vgpu11", "buck_vmodem", "buck_vpu", "ldo_vfe28", "ldo_vxo22",
    "ldo_vrf18", "ldo_vrf12", "ldo_va09", "ldo_va12", "ldo_vaux18",
    "ldo_vaud18", "ldo_vio18", "ldo_vemc_1", "ldo_vusb", "ldo_vrfck_1",
    "ldo_vbbck", "ldo_vbif28", "ldo_vibr", "ldo_vio28", "ldo_vm18",
    "ldo_vufs", "ldo_vsram_proc1", "ldo_vsram_proc2", "ldo_vsram_others",
    "ldo_vsram_md",
}

MT6359_REG_NAMES = [
    "buck_vs1", "buck_vgpu11", "buck_vmodem", "buck_vpu", "buck_vcore",
    "buck_vs2", "buck_vpa", "buck_vproc2", "buck_vproc1",
    "buck_vgpu11_sshub", "ldo_vaud18", "ldo_vsim1", "ldo_vibr",
    "ldo_vrf12", "ldo_vusb", "ldo_vsram_proc2", "ldo_vio18", "ldo_vcamio",
    "ldo_vcn18", "ldo_vfe28", "ldo_vcn13", "ldo_vcn33_1", "ldo_vaux18",
    "ldo_vsram_others", "ldo_vefuse", "ldo_vxo22", "ldo_vrfck_1",
    "ldo_vbif28", "ldo_vio28", "ldo_vemc_1", "ldo_vcn33_2", "ldo_va12",
    "ldo_va09", "ldo_vrf18", "ldo_vsram_md", "ldo_vufs", "ldo_vm18",
    "ldo_vbbck", "ldo_vsram_proc1", "ldo_vsim2", "ldo_vsram_others_sshub",
    "ldo_vcn33_1_bt", "ldo_vcn33_1_wifi", "ldo_vcn33_2_bt",
    "ldo_vcn33_2_wifi",
]


def inject_mt6359_mfd(out):
    """Enable mt6359-pmic MFD and add a mainline 'regulators' child."""
    start = None
    for idx, line in enumerate(out):
        if line.startswith("\t\t") and line.strip() == "mt6359-pmic {":
            start = idx
            break
    if start is None:
        return out

    depth = 0
    end = None
    for idx in range(start, len(out)):
        depth += out[idx].count("{") - out[idx].count("}")
        if depth == 0:
            end = idx
            break
    if end is None:
        return out

    body = out[start:end + 1]
    if any(line.strip() == "regulators {" for line in body):
        return out

    reg_lines = ["\t\t\tregulators {"]
    for name in MT6359_REG_NAMES:
        reg_lines.append(f"\t\t\t\t{name} {{")
        reg_lines.append(f"\t\t\t\t\tregulator-name = \"{name}\";")
        if name in MT6359_ALWAYS_ON:
            reg_lines.append("\t\t\t\t\tregulator-always-on;")
            reg_lines.append("\t\t\t\t\tregulator-boot-on;")
        reg_lines.append("\t\t\t\t};")
    reg_lines.append("\t\t\t};")

    new_body = []
    for line in body:
        if line.strip() == 'status = "disabled";' and line.startswith("\t\t\t"):
            new_body.append('\t\t\tstatus = "okay";')
            continue
        new_body.append(line)
        if line.strip().startswith('compatible = "mediatek,mt6359-pmic"'):
            new_body.append("\t\t\tinterrupt-parent = <&pio>;")
            new_body.append("\t\t\tinterrupts = <122 4>;")
    # insert regulators before the mt6359-pmic closing line
    new_body = new_body[:-1] + reg_lines + [new_body[-1]]
    return out[:start] + new_body + out[end + 1:]


def main():
    dts = subprocess.check_output(
        ["dtc", "-I", "dtb", "-O", "dts", BOOT_M2_DTB],
        stderr=subprocess.DEVNULL,
    ).decode()
    lk_paths = set(l.strip() for l in open(LK_PATHS) if l.strip())
    lk_tops = set(p.split("/")[1] for p in lk_paths if p.startswith("/") and len(p.split("/")) > 1)
    for p in DTBO_SYMBOLS.values():
        lk_tops.add(p.split("/")[1])
    lk_tops.update(EXTRA_LK_TOP)

    lines = dts.splitlines()
    blocks = []
    i = 0
    while i < len(lines):
        l = lines[i]
        if l.startswith("\t") and not l.startswith("\t\t") and l.endswith(" {"):
            name = l.strip()[:-2]
            depth = 0
            j = i
            while j < len(lines):
                depth += lines[j].count("{") - lines[j].count("}")
                if depth == 0:
                    break
                j += 1
            if name in lk_tops and name not in SKIP_TOP:
                blocks.append((name, lines[i:j + 1]))
            i = j + 1
        else:
            i += 1

    out = [
        "// SPDX-License-Identifier: (GPL-2.0-only OR BSD-2-Clause)",
        "/*",
        " * NON-UPSTREAMABLE: Xiaomi ruby LK bootloader adaptation shell.",
        " * Keeps LK-required DT paths & dtbo __symbols__ labels present while",
        " * disabling Linux probing on placeholder nodes.",
        " */",
        "",
        "/ {",
        "\t/delete-node/ memory@40000000;",
        "",
        "\tchosen: chosen {",
        "\t\tkaslr-seed = <0x00 0x00>;",
        "\t};",
        "",
        "\treserved-memory {",
        "\t\t/delete-node/ ramoops@48090000;",
        "\t\tssmr-reserved-cma_memory {",
        "\t\t\tcompatible = \"shared-dma-pool\";",
        "\t\t\treusable;",
        "\t\t\tsize = <0x00 0x10000000>;",
        "\t\t\talignment = <0x00 0x1000000>;",
        "\t\t\talloc-range = <0x00 0xc0000000 0x00 0x10000000>;",
        "\t\t};",
        "\t\treserve-memory-sspm_share {",
        "\t\t\tcompatible = \"mediatek,reserve-memory-sspm_share\";",
        "\t\t\tno-map;",
        "\t\t\tsize = <0x00 0x510000>;",
        "\t\t\talignment = <0x00 0x10000>;",
        "\t\t\talloc-ranges = <0x00 0x40000000 0x00 0x60000000>;",
        "\t\t};",
        "\t\tconsys-reserve-memory {",
        "\t\t\tcompatible = \"mediatek,consys-reserve-memory\";",
        "\t\t\tno-map;",
        "\t\t\tsize = <0x00 0x780000>;",
        "\t\t\talignment = <0x00 0x100000>;",
        "\t\t\talloc-ranges = <0x00 0x50000000 0x00 0x40000000>;",
        "\t\t};",
        "\t\twifi-reserve-memory {",
        "\t\t\tcompatible = \"shared-dma-pool\";",
        "\t\t\tno-map;",
        "\t\t\tsize = <0x00 0xf20000>;",
        "\t\t\talignment = <0x00 0x1000000>;",
        "\t\t\talloc-ranges = <0x00 0x40000000 0x00 0x80000000>;",
        "\t\t};",
        "\t\tgps-reserve-memory {",
        "\t\t\tcompatible = \"mediatek,gps-reserve-memory\";",
        "\t\t\tno-map;",
        "\t\t\tsize = <0x00 0x100000>;",
        "\t\t\talignment = <0x00 0x100000>;",
        "\t\t\talloc-ranges = <0x00 0x40000000 0x00 0x80000000>;",
        "\t\t};",
        "\t};",
        "",
    ]

    found_labels = set()
    pio_children = []
    for name, blk in blocks:
        if name in DISPLAY_PLACEHOLDERS:
            repl = f'\t\tcompatible = "{DISPLAY_PLACEHOLDERS[name]}";\n'
            blk = [repl if raw.strip().startswith("compatible =") else raw
                   for raw in blk]
        if name == "pinctrl":
            pio_children = extract_child_blocks(blk)
            found_labels.add("pio")
            continue
        disable_node = name not in KEEP_ENABLED_TOP
        cleaned = []
        has_status = False
        stack = []
        for raw in blk:
            s = raw.strip()
            if s.endswith("{") and not s.startswith("/"):
                nname = s[:-1].strip()
                stack.append(nname)
                cur_path = "/" + "/".join(stack)
                lbl = PATH_TO_LABEL.get(cur_path)
                if lbl:
                    found_labels.add(lbl)
                    indent = raw[:len(raw) - len(raw.lstrip())]
                    cleaned.append(f"{indent}{lbl}: {nname} {{")
                else:
                    cleaned.append(raw)
                continue
            if s == "};":
                if stack:
                    stack.pop()
                cleaned.append(raw)
                continue
            if s.startswith("status ="):
                has_status = True
                if disable_node and len(stack) == 1:
                    cleaned.append('\t\tstatus = "disabled";')
                    continue
            if should_strip_prop(raw):
                continue
            if disable_node and len(stack) > 1 and s == 'status = "okay";':
                cleaned.append("\t" * (len(stack) + 1) + 'status = "disabled";')
                continue
            cleaned.append(raw)

        if disable_node and not has_status:
            cleaned.insert(1, '\t\tstatus = "disabled";')

        out.extend(cleaned)
        out.append("")

    out.extend([
        "};",
        "",
    ])

    if pio_children:
        out.append("&pio {")
        out.extend(pio_children)
        out.append("};")
        out.append("")

    out.extend([
        "/* Temporary USB bring-up quirks until GPIO121/Type-C mainline wiring */",
        "&u2port0 {",
        "\tmediatek,ruby-usb-quirk = <1>;",
        "};",
        "",
        "&ssusb {",
        "\tmediatek,force-vbus;",
        "};",
        "",
    ])

    out = inject_mt6359_mfd(out)

    missing = set(DTBO_SYMBOLS) - found_labels
    if missing:
        raise SystemExit(f"missing dtbo labels in generated dtsi: {sorted(missing)}")

    open(OUT, "w", newline="\n").write("\n".join(out))
    print(f"Wrote {len(blocks)} LK shell blocks, {len(found_labels)}/{len(DTBO_SYMBOLS)} dtbo labels ({len(out)} lines) to {OUT}")


if __name__ == "__main__":
    main()
