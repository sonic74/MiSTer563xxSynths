#!/bin/bash
# sound file loading through the complete core with a DDR3 model
set -e
cd "$(dirname "$0")/.."; V=tools/verilator/include; python3 sim/files/gen.py; rm -rf sim/files/obj; mkdir sim/files/obj
docker run --rm -v $PWD:/w:ro -w /tmp m563xx-sim sh -c "cd /w && verilator --cc -O3 --x-initial 0 -Wno-fatal -Wno-lint -Wno-UNOPTFLAT -Irtl -Irtl/dsp rtl/dsp/dsp56k_pkg.sv rtl/dsp/ram.sv rtl/dsp/dsp_mem.sv rtl/dsp/dsp56303_periph.sv rtl/dsp/dsp56k_core.sv rtl/dsp/dsp56303.sv rtl/uart_rx.sv rtl/midi_merge2.sv rtl/knob.sv rtl/sound_send.sv rtl/sysex_in.sv rtl/virus_host.sv rtl/virus_core.sv rtl/ddr_rom.sv rtl/preset_loader.sv rtl/mid_rom.sv rtl/file_store.sv rtl/sound_bank.sv rtl/multi_view.sv sim/files/top.sv --top-module top -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>/tmp/files_build.log | tar -C sim/files/obj -xf - || { grep -A3 "%Error" /tmp/files_build.log | head; exit 1; }
g++ -O2 -std=c++17 -w -Isim/files/obj -I$V -I$V/vltstd sim/files/tb.cpp sim/files/obj/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/files/tb && sim/files/tb "$@"
