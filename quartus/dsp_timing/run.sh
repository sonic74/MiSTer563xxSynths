#!/bin/bash
# DSP-only timing compile from a snapshot of the RTL in a fresh directory. usage: run.sh <workdir> [period_ns]
set -e
R=$(cd "$(dirname "$0")/../.." && pwd); W=$1
[ -e "$W" ] && { echo "$W exists"; exit 1; }
mkdir -m 777 $W; cp $R/rtl/dsp/*.sv $R/rtl/dsp/*.svh $R/quartus/dsp_timing/*.{sv,qsf,qpf,sdc,tcl} $W
[ -n "$2" ] && echo "create_clock -name clk -period $2 [get_ports clk]" > $W/dsp.sdc
chmod -R a+rwX $W
Q=/opt/intelFPGA_lite/17.0/quartus/bin
docker run --rm -v $W:/build -w /build ryanfb/quartus-mister:latest bash -c "$Q/quartus_sh --flow compile dsp > build.log 2>&1 && $Q/quartus_sta -t groups.tcl > groups.log 2>&1" || { grep -E "^Error|Error \(" $W/build.log $W/groups.log | head -20; exit 1; }
grep -E "ALMs|registers|RAM Blocks|DSP Blocks" $W/dsp.fit.summary
grep "MHz" $W/dsp.sta.rpt | head -2
grep GROUP $W/groups.log
