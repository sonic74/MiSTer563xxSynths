#!/bin/bash
# CHK2 / CMP2 of the CPU32 core with random operands against the definition (the firmware does not use them). usage: sim/run_mw_chk2.sh [cases]
set -e
cd "$(dirname "$0")/.."; R=$PWD; V=tools/verilator/include; O=sim/mw_cpu/chk2/obj
rm -rf $O; mkdir -p $O
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 -Wno-fatal -Wno-WIDTH -Wno-CASEINCOMPLETE -Wno-UNOPTFLAT -I$R/rtl/cpu32 $R/rtl/cpu32/cpu32.sv --top-module cpu32 -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$O/build.log | tar -C $O -xf - || { grep -A3 "%Error" $O/build.log; exit 1; }
g++ -O2 -std=c++17 -w -I$O -I$V -I$V/vltstd sim/mw_cpu/chk2/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o $O/tb
$O/tb ${1:-20000}
