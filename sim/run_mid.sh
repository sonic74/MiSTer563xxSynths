#!/bin/bash
# Firmware as boot.rom or as the two .mid files (rtl/mid_rom.sv, file_store.sv). usage: sim/run_mid.sh boot.rom first.mid second.mid
set -e
[ $# = 3 ] || { sed -n 2p "$0"; exit 1; }
A=("$(realpath "$1")" "$(realpath "$2")" "$(realpath "$3")"); cd "$(dirname "$0")/.."; R=$PWD; V=tools/verilator/include; O=sim/mid/obj; rm -rf $O; mkdir -p $O
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 -Wno-fatal -Wno-WIDTH $R/rtl/ddr_rom.sv $R/rtl/preset_loader.sv $R/rtl/mid_rom.sv $R/rtl/file_store.sv --top-module file_store -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$O.log | tar -C $O -xf - || { grep -A3 "%Error" $O.log; exit 1; }
grep -A3 "Warning-\(COMBDLY\|LATCH\|UNOPTFLAT\|CASEINC\|MULTIDRIVEN\)" $O.log || true; rm -f $O.log
g++ -O2 -std=c++17 -w -I$O -I$V -I$V/vltstd sim/mid/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/mid/tb
for p in a b c d; do (sim/mid/tb "${A[@]}" $p > $O/$p.txt; echo $? > $O/$p.rc) & done; wait
cat $O/[abcd].txt; ! grep -qv '^0$' $O/*.rc
