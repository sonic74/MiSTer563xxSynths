#!/bin/bash
# SEED=n selects another fitter seed, PROJ=MicrowaveXT builds the Microwave core (default VirusA)
# full MiSTer build with Quartus 17 (docker) from a snapshot. usage: ./build.sh [workdir] [name]   result: releases/<name>_<date>.rbf
set -e
cd "$(dirname "$0")"; P=${PROJ:-VirusA}; W=${1:-/tmp/${P,,}_$(date +%H%M%S)}
[ -e "$W" ] && { echo "$W exists"; exit 1; }
mkdir -m 777 $W; cp -r sys rtl $P.{sv,qpf,qsf,sdc} files*.qip $W; [ -n "$SEED" ] && sed -i "s/-name SEED .*/-name SEED $SEED/" $W/$P.qsf
chmod -R a+rwX $W
docker run --rm -v $W:/build -w /build ryanfb/quartus-mister:latest bash -c "/opt/intelFPGA_lite/17.0/quartus/bin/quartus_sh --flow compile $P > build.log 2>&1; chmod -R a+rX ." || true
grep -E "^ *(Error|Critical Warning).*" $W/build.log | cut -c1-220 | sort | uniq -c | head -20
[ -f $W/output_files/$P.rbf ] || { echo "BUILD FAILED"; exit 1; }
# memory contents: places without a value become 0 without an error (Quartus takes only one initial block per memory). interp8 has 192 unused ones
for m in $W/db/$P.r[ao]m*.hdl.mif; do
	n=$(grep -c ":[[:space:]]*X" $m || true); case $m in *interp8*) [ $n = 192 ] && n=0;; esac
	[ $n = 0 ] || { echo "MEMORY WITHOUT CONTENTS: $(basename $m), $n words - no release written"; exit 1; }
done
grep -E "Status|ALMs|RAM Blocks|DSP Blocks" $W/output_files/$P.fit.summary
# the framework can reprogram only output counter 5 of the HDMI clock (sys/pll_cfg/pll_cfg_hdmi.v); with another one only resolutions with the default division work (issue 1)
grep -q "pll_hdmi.*divclk\[0\].*PLLOUTPUTCOUNTER_X0_Y5_N1" $W/output_files/$P.fit.rpt || { echo "HDMI CLOCK ON THE WRONG OUTPUT COUNTER - no release written"; exit 1; }
if grep -q "Slack : -" $W/output_files/$P.sta.summary; then
	grep -B1 -A1 "Slack : -" $W/output_files/$P.sta.summary; echo "TIMING NOT MET - no release written"; exit 1
fi
echo "timing met (all corners)"
mkdir -p releases; cp $W/output_files/$P.rbf releases/${2:-$P}_$(date +%Y%m%d).rbf; ls -la releases/${2:-$P}_$(date +%Y%m%d).rbf
