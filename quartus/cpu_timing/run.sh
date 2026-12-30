#!/bin/bash
# CPU32 alone: size and timing. usage: run.sh <workdir> [map]  (map: synthesis only, for the size)
set -e
R=$(cd "$(dirname "$0")/../.." && pwd); W=$1
[ -e "$W" ] && { echo "$W exists"; exit 1; }
mkdir -m 777 $W; cp ${SRC:-$R/rtl/cpu32}/* $R/quartus/cpu_timing/*.{sv,qsf,qpf,sdc,tcl} $W
chmod -R a+rwX $W
Q=/opt/intelFPGA_lite/17.0/quartus/bin
if [ "$2" == map ]; then
	docker run --rm -v $W:/build -w /build ryanfb/quartus-mister:latest bash -c "$Q/quartus_map cpu > build.log 2>&1" || { grep -E "^Error|Error \(" $W/build.log | head; exit 1; }
	grep -E "ALUTs|Logic utilization|registers|DSP" $W/cpu.map.summary
else
	docker run --rm -v $W:/build -w /build ryanfb/quartus-mister:latest bash -c "$Q/quartus_sh --flow compile cpu > build.log 2>&1" || { grep -E "^Error|Error \(" $W/build.log | head; exit 1; }
	docker run --rm -v $W:/build -w /build ryanfb/quartus-mister:latest bash -c "$Q/quartus_sta -t paths.tcl > paths.log 2>&1"
	grep -E "ALMs|registers|DSP Blocks" $W/cpu.fit.summary; grep "MHz" $W/cpu.sta.rpt | head -2; grep GROUP $W/paths.log | head -30
fi
