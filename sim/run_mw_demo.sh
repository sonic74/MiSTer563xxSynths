#!/bin/bash
# Start and end of the demo song (rtl/mw/mw_demo.sv) against a model of the front panel; with the firmware: DEMO="2.0 7.0" sim/run_mw_sys.sh 9
set -e
cd "$(dirname "$0")/.."; R=$PWD; V=tools/verilator/include; O=sim/mw_demo/obj
rm -rf $O; mkdir -p $O
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 -Wno-fatal -Wno-WIDTH -Wno-CASEINCOMPLETE -GCLK_HZ=10000 $R/rtl/mw/mw_demo.sv --top-module mw_demo -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$O.log | tar -C $O -xf - || { grep -A3 "%Error" $O.log; exit 1; }
rm -f $O.log
g++ -O2 -std=c++17 -w -I$O -I$V -I$V/vltstd sim/mw_demo/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/mw_demo/tb
sim/mw_demo/tb
