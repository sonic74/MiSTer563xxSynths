#!/bin/bash
# Flash and sound file of the Microwave core (mw_flash, mw_rom) against a model. usage: sim/run_mw_flash.sh [random seeds, default "1 2 3 4"]
set -e
cd "$(dirname "$0")/.."; R=$PWD; V=tools/verilator/include; O=sim/mw_flash/obj
rm -rf $O; mkdir -p $O
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 -Wno-fatal -Wno-WIDTH -Wno-CASEINCOMPLETE $R/rtl/dsp/ram.sv $R/rtl/mw/mw_rom.sv $R/rtl/mw/mw_flash.sv $R/sim/mw_flash/top.sv --top-module top -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$O.log | tar -C $O -xf - || { grep -A3 "%Error" $O.log; exit 1; }
rm -f $O.log
g++ -O2 -march=native -std=c++17 -w -I$O -I$V -I$V/vltstd sim/mw_flash/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/mw_flash/tb
for s in ${1:-1 2 3 4}; do sim/mw_flash/tb $s > $O/$s.txt 2>&1 & done; wait
cat $O/$(echo ${1:-1} | cut -d' ' -f1).txt; for s in ${1:-1 2 3 4}; do echo "seed $s: $(tail -1 $O/$s.txt)"; grep -q "^all OK" $O/$s.txt || bad=1; done; [ -z "$bad" ]
