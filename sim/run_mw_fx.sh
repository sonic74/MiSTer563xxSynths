#!/bin/bash
# Effects memory of the Microwave core (rtl/mw/mw_fx_mem.sv) against a plain memory. usage: sim/run_mw_fx.sh [seeds, default "1 .. 12"] [recorded accesses]
set -e
cd "$(dirname "$0")/.."; R=$PWD; V=tools/verilator/include; O=sim/mw_fx/obj; mkdir -p $O; rm -f $O/*
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 -Wno-fatal -Wno-WIDTH $R/rtl/dsp/ram.sv $R/rtl/mw/mw_fx_mem.sv --top-module mw_fx_mem -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$O/build.log | tar -C $O -xf - || { grep -A3 "%Error" $O/build.log; exit 1; }
g++ -O2 -std=c++17 -w -I$O -I$V -I$V/vltstd sim/mw_fx/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o $O/tb
printf '%s\n' ${1:-1 2 3 4 5 6 7 8 9 10 11 12} | xargs -P 12 -I{} $O/tb {} $2
