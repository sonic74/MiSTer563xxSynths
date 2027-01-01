#!/bin/bash
# The filter curve in the whole Virus core: builds sim/filter/obj_core/tb (usage see sim/filter/core_tb.cpp)
set -e
cd "$(dirname "$0")/.."; R=$PWD; D=$R/rtl/dsp; V=tools/verilator/include; O=sim/filter/obj_core
rm -rf $O; mkdir -p $O
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 --public-flat-rw -Wno-fatal -Wno-WIDTH -Wno-CASEOVERLAP -Wno-CASEINCOMPLETE -Wno-UNOPTFLAT -Wno-PINMISSING -I$R/rtl -I$D $D/dsp56k_pkg.sv $D/ram.sv $D/dsp_mem.sv $D/dsp56303_periph.sv $D/dsp56k_core.sv $D/dsp56303.sv $R/rtl/uart_rx.sv $R/rtl/midi_merge2.sv $R/rtl/knob.sv $R/rtl/sound_send.sv $R/rtl/sysex_in.sv $R/rtl/virus_host.sv $R/rtl/virus_core.sv $R/rtl/filter_view.sv $R/sim/filter/core_top.sv --top-module core_top -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>sim/filter/obj.log | tar -C $O -xf - || { grep -A3 "%Error" sim/filter/obj.log; exit 1; }
ls $O/*.cpp | xargs -P 16 -I{} g++ -O2 -std=c++17 -w -I$O -I$V -I$V/vltstd -c {} -o {}.o
g++ -O2 -std=c++17 -w -I$O -I$V -I$V/vltstd sim/filter/core_tb.cpp $O/*.o $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o $O/tb
