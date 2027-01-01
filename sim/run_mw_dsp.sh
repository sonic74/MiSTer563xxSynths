#!/bin/bash
# Microwave II DSP alone against gearmulator. usage: sim/run_mw_dsp.sh [seconds] [prefix]; about 15 minutes; much shorter runs (2 s) report DIFFERENT, there is too little to compare
# needs the recording of tools/xtload/xtdsp (made here if missing): out/xt/d_{boot.bin,host.txt,audio.bin}
set -e
cd "$(dirname "$0")/.."; R=$PWD; S=${1:-4.2}; P=${2:-out/xt/d}; D=$R/rtl/dsp; V=tools/verilator/include
[ -f ${P}_host.txt ] || ref/gearmulator/temp/xt/xtload/xtdsp fw/mw2/lower_Am29F010.bin fw/mw2/upper_Am29F010.bin $P $((${S%.*} + 1)) > /dev/null
rm -rf sim/mw_dsp/obj; mkdir sim/mw_dsp/obj
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 --public-flat-rw -Wno-fatal -Wno-WIDTH -Wno-CASEOVERLAP -Wno-UNOPTFLAT -I$D $D/dsp56k_pkg.sv $D/ram.sv $R/rtl/mw/mw_fx_mem.sv $R/rtl/mw/mw_dsp_mem.sv $D/dsp56303_periph.sv $D/dsp56k_core.sv $R/rtl/mw/mw_dsp.sv --top-module mw_dsp -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>/tmp/mw_dsp_build.log | tar -C sim/mw_dsp/obj -xf - || { grep rror /tmp/mw_dsp_build.log; exit 1; }
g++ -O2 -std=c++17 -w -Isim/mw_dsp/obj -I$V -I$V/vltstd sim/mw_dsp/tb.cpp sim/mw_dsp/obj/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/mw_dsp/tb
[ -n "$BUILDONLY" ] && exit 0
sim/mw_dsp/tb $P $S ${P}_rtl.bin
python3 tools/cmp4.py ${P}_audio.bin ${P}_rtl.bin
