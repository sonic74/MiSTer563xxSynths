#!/bin/bash
# performance against the chip's cycle table, light and heavy playing. usage: sim/run_perf.sh [instructions]
set -e
cd "$(dirname "$0")/.."; B=ref/gearmulator/temp/interp/cosim/cosim; ROM=fw/virus/1.mid; N=${1:-24000000}
rm -f $B; make -C sim/cosim > /tmp/cosim_build.log 2>&1 || { grep rror /tmp/cosim_build.log | head; echo BUILD FAILED; exit 1; }
HOT=1 timeout 1500 $B $ROM $N > out/pn.log 2>&1 & HOT=1 VOICES=1 timeout 1500 $B $ROM $N > out/pv.log 2>&1 || true; wait
for f in pn pv; do echo "=== $f"; grep -A3 MISM out/$f.log || true; grep -E "CHIP|cause|slow|stack wait|store conf|flush|done|ref=" out/$f.log; done
