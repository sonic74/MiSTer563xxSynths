#!/bin/bash
# whole Microwave II core with the firmware. usage: sim/run_mw_sys.sh seconds [out.wav] [MIDI schedule "t:90,3c,64 ..."]
set -e
cd "$(dirname "$0")/.."; R=$PWD; D=$R/rtl/dsp; V=tools/verilator/include
rm -rf sim/mw_sys/obj; mkdir -p sim/mw_sys/obj
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 --public-flat-rw -Wno-fatal -Wno-WIDTH -Wno-CASEOVERLAP -Wno-UNOPTFLAT -Wno-CASEINCOMPLETE -I$D -I$R/rtl/cpu32 $D/dsp56k_pkg.sv $D/ram.sv $R/rtl/mw/mw_dsp_mem.sv $D/dsp56303_periph.sv $D/dsp56k_core.sv $R/rtl/mw/mw_dsp.sv $R/rtl/cpu32/cpu32.sv $R/rtl/mw/mw_uc_periph.sv $R/rtl/mw/mw_pic.sv $R/rtl/mw/mw_hdi.sv $R/rtl/mw/mw_core.sv $R/rtl/knob.sv $R/rtl/mw/mw_knobs.sv $R/rtl/mw/mw_prog.sv $R/rtl/mw/mw_midi_merge.sv $R/rtl/mw/mw_midi.sv $R/rtl/mw/mw_rom.sv $R/sim/mw_sys/top.sv -I$R/rtl/mw --top-module top -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>/tmp/mw_sys_build.log | tar -C sim/mw_sys/obj -xf - || { grep -A3 "%Error" /tmp/mw_sys_build.log; exit 1; }
grep -A3 "%Error" /tmp/mw_sys_build.log && exit 1
g++ -O2 -std=c++17 -w -Isim/mw_sys/obj -I$V -I$V/vltstd sim/mw_sys/tb.cpp sim/mw_sys/obj/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/mw_sys/tb
sim/mw_sys/tb fw/mw2/lower_Am29F010.bin fw/mw2/upper_Am29F010.bin $1 ${2:-out/mw_sys.wav} "$3"
