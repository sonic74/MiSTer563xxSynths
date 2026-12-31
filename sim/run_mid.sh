#!/bin/bash
# Firmware as boot.rom or as the two .mid files (rtl/mid_rom.sv, file_store.sv). usage: sim/run_mid.sh first.mid second.mid [image, default releases/boot.rom; is made if it does not exist]
set -e
[ $# -ge 2 ] || { sed -n 2p "$0"; exit 1; }
F=("$(realpath "$1")" "$(realpath "$2")"); I=${3:+$(realpath -m "$3")}; cd "$(dirname "$0")/.."; R=$PWD; I=${I:-$R/releases/boot.rom}; A=("$I" "${F[@]}"); V=tools/verilator/include; O=sim/mid/obj; rm -rf $O; mkdir -p $O
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 -Wno-fatal -Wno-WIDTH $R/rtl/ddr_rom.sv $R/rtl/preset_loader.sv $R/rtl/mid_rom.sv $R/rtl/file_store.sv --top-module file_store -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$O.log | tar -C $O -xf - || { grep -A3 "%Error" $O.log; exit 1; }
grep -A3 "Warning-\(COMBDLY\|LATCH\|UNOPTFLAT\|CASEINC\|MULTIDRIVEN\)" $O.log || true; rm -f $O.log
g++ -O2 -std=c++17 -w -I$O -I$V -I$V/vltstd sim/mid/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/mid/tb
[ -s "$I" ] || { mkdir -p "$(dirname "$I")"; sim/mid/tb - "${F[@]}" w "$I"; }
for p in a b c d; do (sim/mid/tb "${A[@]}" $p > $O/$p.txt; echo $? > $O/$p.rc) & done; wait
cat $O/[abcd].txt; ! grep -qv '^0$' $O/*.rc
