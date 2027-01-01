#!/bin/bash
# Whole Microwave core in simulation. usage: sim/run_mw_sys.sh <seconds> [out.wav] ["t:b1,b2 t:..." MIDI schedule in seconds]
# environment: OBJ=dir builds there (several versions at once), BUILDONLY=1, PGO=0 skips the profile guided second compile
# (it costs 40 s and makes the simulation 1.6 times faster; more threads for the model do not help). More variables in tb.cpp.
set -e
cd "$(dirname "$0")/.."; R=$PWD; D=$R/rtl/dsp; V=tools/verilator/include; O=${OBJ:-sim/mw_sys/obj}; TB=${OBJ:+$OBJ/tb}; TB=${TB:-sim/mw_sys/tb}
rm -rf $O/*; mkdir -p $O; LOG=$O/build.log
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --output-split 20000 --x-initial 0 -Wno-fatal -Wno-WIDTH -Wno-CASEOVERLAP -Wno-UNOPTFLAT -Wno-CASEINCOMPLETE -I$D -I$R/rtl/cpu32 $R/sim/mw_sys/public.vlt $D/dsp56k_pkg.sv $D/ram.sv $R/rtl/mw/mw_fx_mem.sv $R/rtl/mw/mw_ddr_mux.sv $R/rtl/mw/mw_dsp_mem.sv $D/dsp56303_periph.sv $D/dsp56k_core.sv $R/rtl/mw/mw_dsp.sv $R/rtl/cpu32/cpu32.sv $R/rtl/mw/mw_uc_periph.sv $R/rtl/mw/mw_pic.sv $R/rtl/mw/mw_hdi.sv $R/rtl/mw/mw_core.sv $R/rtl/knob.sv $R/rtl/mw/mw_knobs.sv $R/rtl/mw/mw_prog.sv $R/rtl/mw/mw_midi_merge.sv $R/rtl/mw/mw_midi.sv $R/rtl/mw/mw_rom.sv $R/rtl/mw/mw_flash.sv $R/rtl/mw/mw_save.sv $R/rtl/mw/mw_demo.sv $R/rtl/mw/mw_panel.sv $R/sim/mw_sys/top.sv -I$R/rtl/mw --top-module top -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$LOG | tar -C $O -xf - || { grep -A3 "%Error" $LOG; exit 1; }
grep -A3 "%Error" $LOG && exit 1
# compile in parallel; a short run gives the profile for the second compile
cc() { ls sim/mw_sys/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp | xargs -P 16 -I{} sh -c 'g++ -O2 -march=native '"$1"' -std=c++17 -w -I'$O' -I'$V' -I'$V'/vltstd -c {} -o '$O'/$(basename {} .cpp).o' && g++ $1 $O/*.o -lpthread -o $TB; }
F="fw/mw2/lower_Am29F010.bin fw/mw2/upper_Am29F010.bin"
if [ "${PGO:-1}" = 1 ]; then cc -fprofile-generate; $TB $F 0.3 $O/pgo.wav > /dev/null; cc "-fprofile-use -fprofile-correction"; else cc; fi
[ -n "$BUILDONLY" ] && exit 0
$TB $F $1 ${2:-out/mw_sys.wav} "$3"
