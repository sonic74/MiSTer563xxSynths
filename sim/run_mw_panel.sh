#!/bin/bash
# Front panel keys of the Microwave core (rtl/mw/mw_panel.sv); with the firmware: KEYS="seconds:code:milliseconds ..." sim/run_mw_sys.sh 5
set -e
cd "$(dirname "$0")/.."; R=$PWD; V=tools/verilator/include; O=sim/mw_panel/obj; rm -rf $O; mkdir -p $O
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 -Wno-fatal -Wno-WIDTH -Wno-CASEINCOMPLETE -GCLK_HZ=10000 $R/rtl/mw/mw_panel.sv --top-module mw_panel -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$O.log | tar -C $O -xf - || { grep -A3 "%Error" $O.log; exit 1; }
rm -f $O.log; g++ -O2 -std=c++17 -w -I$O -I$V -I$V/vltstd sim/mw_panel/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/mw_panel/tb; sim/mw_panel/tb
