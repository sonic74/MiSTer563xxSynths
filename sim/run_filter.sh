#!/bin/bash
# Filter curve of the Virus: rtl/filter_view.sv against double precision. usage: sim/run_filter.sh file.cf ... (made by tools/vatrace/vasnap); PIC=prefix writes pictures
set -e
cd "$(dirname "$0")/.."; R=$PWD; V=tools/verilator/include; O=sim/filter/obj
rm -rf $O; mkdir -p $O
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 --public-flat-rw -Wno-fatal -Wno-WIDTH -Wno-CASEINCOMPLETE -I$R/rtl $R/rtl/filter_view.sv --top-module filter_view -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$O.log | tar -C $O -xf - || { grep -A3 "%Error" $O.log; exit 1; }
g++ -O2 -march=native -std=c++17 -w -I$O -I$V -I$V/vltstd sim/filter/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o $O/tb
[ $# = 0 ] || $O/tb "$@"
