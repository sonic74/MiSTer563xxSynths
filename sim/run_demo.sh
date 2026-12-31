#!/bin/bash
# Demo song of the Virus core: rtl/virus_host.sv against the words of sim/sys/demoref. usage: sim/run_demo.sh [boot.rom]
set -e
cd "$(dirname "$0")/.."; R=$PWD; V=tools/verilator/include; O=sim/demo/obj; ROM=${1:-releases/boot.rom}
if [ ! -f out/demo_words.txt ]; then
	python3 -c "import struct; d=open('$ROM','rb').read(); w=struct.unpack('<%dI'%(len(d)//4),d); open('out/demo_song.bin','wb').write(b''.join(x.to_bytes(3,'big') for x in w[w[6]:w[6]+(w[5]+2)//3])[:w[5]])"
	(cd ref/gearmulator/temp/interp && cmake . > /dev/null && make -j8 demoref > /dev/null)
	DUMPW=out/demo_words.txt $(find ref/gearmulator/temp/interp -name demoref -type f) fw/virus/1.mid out/demo_song.bin out/demo_ref.wav 173 > out/demo_ref.log 2>&1
fi
rm -rf $O; mkdir -p $O
docker run --rm -v $R:$R:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --x-initial 0 -Wno-fatal -Wno-WIDTH -Wno-CASEINCOMPLETE -I$R/rtl -GCLK_HZ=1000000 $R/rtl/knob.sv $R/rtl/sound_send.sv $R/rtl/sysex_in.sv $R/rtl/virus_host.sv --top-module virus_host -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>$O.log | tar -C $O -xf - || { grep -A3 "%Error" $O.log; exit 1; }
g++ -O2 -march=native -std=c++17 -w -I$O -I$V -I$V/vltstd sim/demo/tb.cpp $O/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/demo/tb
P=(); for k in 0 1 2 3; do sim/demo/tb $ROM out/demo_words.txt $k > $O/$k.txt & P+=($!); done; r=0; for p in ${P[@]}; do wait $p || r=1; done; cat $O/?.txt; exit $r
