#!/bin/bash
# Picture of the wavetables: recordings of tools/xtload/xtwave through the screen of the Microwave core, compared with an own drawing. usage: sim/run_mw_table.sh -> out/table_*.ppm
set -e
cd "$(dirname "$0")/.."; R=$PWD; V=tools/verilator/include; O=sim/mw_table/obj; mkdir -p $O out; rm -f $O/*
for m in single multi; do [ -f out/xt/wave_$m.rec ] || ref/gearmulator/temp/xt/xtload/xtwave fw/mw2/lower_Am29F010.bin fw/mw2/upper_Am29F010.bin out/xt/wave_$m.rec $m > /dev/null 2>&1 & done; wait
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 --public-flat-rw -Wno-fatal -Wno-WIDTH -Wno-CASEINCOMPLETE -I$R/rtl -I$R/rtl/mw $R/rtl/dsp/ram.sv $R/rtl/vid_timing.sv $R/rtl/waveform.sv $R/rtl/spectrum.sv $R/rtl/scope_view.sv $R/rtl/label_view.sv $R/rtl/mw/mw_table_view.sv $R/rtl/mw/mw_video.sv $R/sim/video/top_mw.sv --top-module top -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$O/build.log | tar -C $O -xf - || { grep -A3 "%Error" $O/build.log; exit 1; }
g++ -O2 -march=native -std=c++17 -w -I$O -I$V -I$V/vltstd sim/mw_table/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o $O/tb
$O/tb out/xt/wave_single.rec out/table_single ${1:-20} 0 > $O/single.txt & p=$!; $O/tb out/xt/wave_multi.rec out/table_multi ${1:-20} 1 > $O/multi.txt; r=$?; wait $p; cat $O/single.txt $O/multi.txt; exit $r
