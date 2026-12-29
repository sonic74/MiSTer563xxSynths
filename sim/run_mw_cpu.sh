#!/bin/bash
# CPU32 core against Musashi, instruction by instruction. usage: sim/run_mw_cpu.sh [instructions] [seconds of MIDI schedule]
set -e
cd "$(dirname "$0")/.."; R=$PWD; N=${1:-10000000}
rm -rf sim/mw_cpu/obj; mkdir sim/mw_cpu/obj
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 --public-flat-rw -Wno-fatal -Wno-WIDTH -Wno-CASEINCOMPLETE -Wno-UNOPTFLAT -I$R/rtl/cpu32 $R/rtl/cpu32/cpu32.sv --top-module cpu32 -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>/tmp/mw_cpu_build.log | tar -C sim/mw_cpu/obj -xf - || { grep -A3 "%Error" /tmp/mw_cpu_build.log; exit 1; }
grep -A3 "%Error" /tmp/mw_cpu_build.log && exit 1
(cd ref/gearmulator/temp/xt && cmake . > /dev/null && make -j32 mwcpu 2>&1 | grep -E "error|Error" | head -20) || true
ref/gearmulator/temp/xt/mw_cpu/mwcpu fw/mw2/lower_Am29F010.bin fw/mw2/upper_Am29F010.bin $N ${2:-30} 2>&1 | grep -av "^operator\|^ \|LCD\|^$\|MIPS\|DSP 56300"
