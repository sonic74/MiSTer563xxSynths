#!/bin/bash
# video timing of both cores, progressive and interlaced: sim/run_video.sh -> out/video_{mw,virus}_{p,i}.ppm
set -e
cd "$(dirname "$0")/.."; R=$PWD; V=tools/verilator/include
mkdir -p out
for c in mw virus; do
	if [ $c = mw ]; then SRC="$R/rtl/vid_timing.sv $R/rtl/mw/mw_video.sv"; else SRC="$R/rtl/dsp/ram.sv $R/rtl/vid_timing.sv $(ls $R/rtl/{waveform,spectrum,param_display}.sv | tr '\n' ' ') $R/rtl/status_video.sv"; fi
	rm -rf sim/video/obj_$c; mkdir -p sim/video/obj_$c
	docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O2 --x-initial 0 -Wno-fatal -Wno-WIDTH -Wno-CASEINCOMPLETE -I$R/rtl -I$R/rtl/mw $SRC $R/sim/video/top_$c.sv --top-module top -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>/tmp/video_build.log | tar -C sim/video/obj_$c -xf - || { grep -A3 "%Error" /tmp/video_build.log; exit 1; }
	grep -A3 "%Error" /tmp/video_build.log && exit 1
	g++ -O2 -std=c++17 -w -Isim/video/obj_$c -I$V -I$V/vltstd sim/video/tb.cpp sim/video/obj_$c/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/video/tb_$c
	sim/video/tb_$c out/video_$c
done
