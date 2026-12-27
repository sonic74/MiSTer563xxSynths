#!/bin/bash
# rebuild (stops on failure), then run. usage: sim/run_cosim.sh [instructions] [traceFrom]
set -e
cd "$(dirname "$0")/.."
B=ref/gearmulator/temp/interp/cosim/cosim
rm -f $B
make -C sim/cosim > /tmp/cosim_build.log 2>&1 || { grep -E "rror" /tmp/cosim_build.log | head -20; echo BUILD FAILED; exit 1; }
timeout 3000 $B fw/virus/1.mid ${1:-2000000} $2 2>&1 | grep -v "^[a-zA-Z]*@\|Program" || true
