#!/bin/bash
# oscilloscope memory rtl/waveform.sv. usage: sim/run_wave.sh [other waveform.sv]
set -e
cd "$(dirname "$0")/.."; R=$PWD; V=tools/verilator/include; O=sim/wave/obj; F=${1:-rtl/waveform.sv}; rm -rf $O; mkdir -p $O; cp $F $O/waveform.sv
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 -Wno-fatal -Wno-WIDTH $R/$O/waveform.sv --top-module waveform -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$O.log | tar -C $O -xf - || { grep -A3 "%Error" $O.log; exit 1; }
g++ -O2 -march=native -std=c++17 -w -I$O -I$V -I$V/vltstd sim/wave/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/wave/tb
sim/wave/tb
