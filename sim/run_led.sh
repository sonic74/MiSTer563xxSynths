#!/bin/bash
# user LED (rtl/midi_led.sv). usage: sim/run_led.sh
set -e
cd "$(dirname "$0")/.."; R=$PWD; V=tools/verilator/include; O=sim/led/obj; rm -rf $O; mkdir -p $O
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 -GBITS=10 $R/rtl/midi_led.sv --top-module midi_led -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$O.log | tar -C $O -xf - || { grep -A3 "%Error" $O.log; exit 1; }
rm -f $O.log; g++ -O2 -std=c++17 -w -I$O -I$V -I$V/vltstd sim/led/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/led/tb; sim/led/tb
