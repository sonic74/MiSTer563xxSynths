#!/bin/bash
# MIDI path of the Microwave core: edit buffer requests per knob mode. usage: sim/run_mw_midi.sh
set -e
cd "$(dirname "$0")/.."; R=$PWD; V=tools/verilator/include; O=sim/mw_midi/obj
rm -rf $O; mkdir -p $O
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 -Wno-fatal -Wno-WIDTH -I$R/rtl/mw $R/rtl/knob.sv $R/rtl/mw/mw_knobs.sv $R/rtl/mw/mw_prog.sv $R/rtl/mw/mw_midi_merge.sv $R/rtl/mw/mw_midi.sv $R/rtl/mw/mw_save.sv --top-module mw_midi -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$O.log | tar -C $O -xf - || { grep -A3 "%Error" $O.log; exit 1; }
rm -f $O.log
g++ -O2 -march=native -std=c++17 -w -I$O -I$V -I$V/vltstd sim/mw_midi/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/mw_midi/tb
stdbuf -oL sim/mw_midi/tb
