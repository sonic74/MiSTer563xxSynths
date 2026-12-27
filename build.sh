#!/bin/bash
# SEED=n selects another fitter seed
# full MiSTer build with Quartus 17 (docker) from a snapshot. usage: ./build.sh [workdir] [name]   result: releases/<name>_<date>.rbf
set -e
cd "$(dirname "$0")"; W=${1:-/tmp/virusa_$(date +%H%M%S)}
[ -e "$W" ] && { echo "$W exists"; exit 1; }
mkdir -m 777 $W; cp -r sys rtl VirusA.{sv,qpf,qsf,sdc} files.qip $W; [ -n "$SEED" ] && sed -i "s/-name SEED .*/-name SEED $SEED/" $W/VirusA.qsf
chmod -R a+rwX $W
docker run --rm -v $W:/build -w /build ryanfb/quartus-mister:latest bash -c "/opt/intelFPGA_lite/17.0/quartus/bin/quartus_sh --flow compile VirusA > build.log 2>&1; chmod -R a+rX ." || true
grep -E "^ *(Error|Critical Warning).*" $W/build.log | cut -c1-220 | sort | uniq -c | head -20
[ -f $W/output_files/VirusA.rbf ] || { echo "BUILD FAILED"; exit 1; }
grep -E "Status|ALMs|RAM Blocks|DSP Blocks" $W/output_files/VirusA.fit.summary
if grep -q "Slack : -" $W/output_files/VirusA.sta.summary; then
	grep -B1 -A1 "Slack : -" $W/output_files/VirusA.sta.summary; echo "TIMING NOT MET - no release written"; exit 1
fi
echo "timing met (all corners)"
mkdir -p releases; cp $W/output_files/VirusA.rbf releases/${2:-VirusA}_$(date +%Y%m%d).rbf; ls -la releases/${2:-VirusA}_$(date +%Y%m%d).rbf
