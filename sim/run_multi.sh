#!/bin/bash
# multi mode of the Virus core: words sent to the DSP. usage: sim/run_multi.sh [boot.rom]
set -e
cd "$(dirname "$0")/.."; R=$PWD; V=tools/verilator/include; O=sim/multi/obj; ROM=${1:-releases/boot.rom}
rm -rf $O; mkdir -p $O
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 -Wno-fatal -Wno-WIDTH -Wno-CASEINCOMPLETE -I$R/rtl -GCLK_HZ=1000000 $R/rtl/knob.sv $R/rtl/sound_send.sv $R/rtl/sysex_in.sv $R/rtl/virus_host.sv --top-module virus_host -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$O.log | tar -C $O -xf - || { grep -A3 "%Error" $O.log; exit 1; }
g++ -O2 -march=native -std=c++17 -w -I$O -I$V -I$V/vltstd sim/multi/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/multi/tb
python3 sim/multi/check.py sim/multi/tb $ROM fw/virus/1.mid fw/virus/2.mid
