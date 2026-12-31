#!/bin/bash
# two MIDI inputs (USB and user port). usage: sim/run_merge2.sh [seeds]
set -e
cd "$(dirname "$0")/.."; R=$PWD; V=tools/verilator/include; O=sim/merge2/obj; rm -rf $O; mkdir -p $O
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 -Wno-fatal -Wno-WIDTH -GCLK_HZ=1000000 $R/rtl/midi_merge2.sv --top-module midi_merge2 -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$O.log | tar -C $O -xf - || { grep -A3 "%Error" $O.log; exit 1; }
g++ -O2 -march=native -std=c++17 -w -I$O -I$V -I$V/vltstd sim/merge2/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/merge2/tb
sim/merge2/tb ${1:-200}
