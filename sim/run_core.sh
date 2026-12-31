#!/bin/bash
# full core simulation vs emulator. usage: sim/run_core.sh seconds
set -e
cd "$(dirname "$0")/.."; R=$PWD; S=${1:-1.5}; D=$R/rtl/dsp
rm -rf sim/core/obj; mkdir sim/core/obj
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 $R/sim/core/public.vlt -Wno-fatal -Wno-WIDTH -Wno-CASEOVERLAP -Wno-UNOPTFLAT -I$R/rtl -I$D $D/dsp56k_pkg.sv $D/ram.sv $D/dsp_mem.sv $D/dsp56303_periph.sv $D/dsp56k_core.sv $D/dsp56303.sv $R/rtl/uart_rx.sv $R/rtl/midi_merge2.sv $R/rtl/knob.sv $R/rtl/sound_send.sv $R/rtl/sysex_in.sv $R/rtl/virus_host.sv $R/rtl/virus_core.sv --top-module virus_core -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>/tmp/core_build.log | tar -C sim/core/obj -xf - || { grep rror /tmp/core_build.log; exit 1; }
V=tools/verilator/include
g++ -O2 -std=c++17 -w -Isim/core/obj -I$V -I$V/vltstd sim/core/coretb.cpp sim/core/obj/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/core/coretb
B=ref/gearmulator/temp/interp/systb/systb
make -C sim/sys all CLK=72000000 > /tmp/sys_build.log 2>&1 || { grep rror /tmp/sys_build.log; exit 1; }
$B ref fw/virus/1.mid out/ref_mono.wav $S mono > out/ref_mono.log 2>&1 &
sim/core/coretb releases/boot.rom out/core.wav $S; wait
python3 tools/cmpwav.py out/core.wav out/ref_mono.wav
