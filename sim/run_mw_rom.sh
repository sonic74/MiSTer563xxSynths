#!/bin/bash
# ROM path of the Microwave core (download as two halves or one file, cache, instruction buffer). usage: sim/run_mw_rom.sh
set -e
cd "$(dirname "$0")/.."; R=$PWD; V=tools/verilator/include; O=sim/mw_rom/obj
rm -rf $O; mkdir -p $O
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 -Wno-fatal -Wno-WIDTH $R/rtl/dsp/ram.sv $R/rtl/mw/mw_rom.sv --top-module mw_rom -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$O.log | tar -C $O -xf - || { grep -A3 "%Error" $O.log; exit 1; }
rm -f $O.log
g++ -O2 -std=c++17 -w -I$O -I$V -I$V/vltstd sim/mw_rom/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/mw_rom/tb
sim/mw_rom/tb
