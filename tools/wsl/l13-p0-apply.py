#!/usr/bin/env python3
"""L13 P0: ruby CPU compatibility fix and GPU clock-only OPP table.

  1. cpu6/cpu7: cortex-a76 -> cortex-a78 (MIDR 0xd41 on the device)
  2. gpu: add gpu_opp_table (385/670/890/950 MHz, opp-hz only, no voltage)
     and wire operating-points-v2; panfrost devfreq (simple_ondemand) then
     scales mfgpll1 through the CLK_SET_RATE_PARENT chain.
"""
import io

P = "/path/to/ruby-linux-src/arch/arm64/boot/dts/mediatek/mt6877.dtsi"
S = io.open(P, encoding="utf-8").read()

# --- 1: CPU compatible ------------------------------------------------------
if 'compatible = "arm,cortex-a78";' not in S:
    n = S.count('compatible = "arm,cortex-a76";')
    assert n == 2, f"expected 2 a76 nodes, found {n}"
    S = S.replace('compatible = "arm,cortex-a76";',
                  'compatible = "arm,cortex-a78";')
    print("cpu6/cpu7 -> arm,cortex-a78")

# --- 2: GPU OPP -------------------------------------------------------------
opp = """
		gpu_opp_table: opp-table-gpu {
			compatible = "operating-points-v2";

			opp-385000000 {
				opp-hz = /bits/ 64 <385000000>;
			};
			opp-670000000 {
				opp-hz = /bits/ 64 <670000000>;
			};
			opp-890000000 {
				opp-hz = /bits/ 64 <890000000>;
			};
			opp-950000000 {
				opp-hz = /bits/ 64 <950000000>;
			};
		};
"""
if "opp-table-gpu" not in S:
    anchor = "\t\tgpu: gpu@13000000 {"
    assert anchor in S, "gpu node not found"
    S = S.replace(anchor, opp + "\n" + anchor, 1)
    print("gpu_opp_table added")

if "operating-points-v2 = <&gpu_opp_table>;" not in S:
    lines = S.splitlines(keepends=True)
    gi = next(i for i, l in enumerate(lines) if "gpu: gpu@13000000 {" in l)
    ci = next(i for i in range(gi, gi + 20)
              if 'clock-names = "core";' in lines[i])
    lines.insert(ci + 1, "\t\t\toperating-points-v2 = <&gpu_opp_table>;\n")
    S = "".join(lines)
    print("gpu operating-points-v2 wired")

io.open(P, "w", encoding="utf-8", newline="\n").write(S)
print("done")
