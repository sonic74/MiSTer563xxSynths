#!/bin/bash
# build and run RTL + reference with the same schedule. usage: sim/run_sys.sh seconds [chord|voices] [clk_hz]
set -e
cd "$(dirname "$0")/.."; S=${1:-2}; T=${2:-chord}; C=${3:-72000000}
B=ref/gearmulator/temp/interp/systb/systb; rm -f $B
make -C sim/sys clean all CLK=$C > /tmp/sys_build.log 2>&1 || { grep rror /tmp/sys_build.log | head -20; echo BUILD FAILED; exit 1; }
ROM=fw/virus/1.mid
timeout 3000 $B ref $ROM out/ref_$T.wav $S $T > out/ref_$T.log 2>&1 &
timeout 3000 $B rtl $ROM out/rtl_$T.wav $S $T > out/rtl_$T.log 2>&1; wait
grep -E "excep|unimpl|wrote" out/rtl_$T.log; grep wrote out/ref_$T.log
python3 tools/cmpwav.py out/rtl_$T.wav out/ref_$T.wav
