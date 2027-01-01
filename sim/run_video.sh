#!/bin/bash
# video timing of both cores, progressive and interlaced: sim/run_video.sh -> out/video_{mw,virus}_{p,i,a}.ppm (a: with audio)
set -e
cd "$(dirname "$0")/.."; R=$PWD; V=tools/verilator/include
mkdir -p out
one() {
	c=$1; O=sim/video/obj/$c; LOG=$O.log
	X=$R/rtl/dsp; if [ $c = mw ]; then X=$R/rtl/mw; SRC="$R/rtl/mw/mw_table_view.sv $R/rtl/mw/mw_video.sv"; else SRC="$R/rtl/param_display.sv $R/rtl/filter_view.sv $R/rtl/status_video.sv"; fi
	rm -rf $O; mkdir -p $O
	docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 -Wno-fatal -Wno-WIDTH -Wno-CASEINCOMPLETE -I$R/rtl -I$X $R/rtl/dsp/ram.sv $(ls $R/rtl/{vid_timing,waveform,spectrum,scope_view,label_view}.sv 2>/dev/null | tr '\n' ' ') $SRC $R/sim/video/top_$c.sv --top-module top -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$LOG | tar -C $O -xf - || { grep -A3 "%Error" $LOG; return 1; }
	grep -A3 "%Error" $LOG && return 1
	g++ -O2 -march=native -std=c++17 -w -I$O -I$V -I$V/vltstd sim/video/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o $O/tb
	$O/tb out/video_$c > $O/result.txt 2>&1
}
set +e
one mw & p1=$!; one virus & p2=$!
wait $p1; r1=$?; wait $p2; r2=$?
cat sim/video/obj/{mw,virus}/result.txt
exit $((r1 | r2))
