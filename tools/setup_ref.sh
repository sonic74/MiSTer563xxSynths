#!/bin/bash
# fetches what the tests need: gearmulator (reference emulator, with the trace hooks from patches/), the Verilator image and its headers
set -e
cd "$(dirname "$0")/.."; mkdir -p ref out
[ -d ref/gearmulator ] || { git clone https://github.com/dsp56300/gearmulator ref/gearmulator; cd ref/gearmulator
	git checkout 8e7822c34aa9c1a8f5fc817f970f5515820a718b; git submodule update --init --recursive
	git apply ../../patches/gearmulator.patch; git -C source/cpu/dsp56300 apply "$PWD/../../patches/dsp56300.patch"; git -C source/cpu/mc68k apply "$PWD/../../patches/mc68k.patch"; cd ../..; }
docker image inspect m563xx-sim > /dev/null 2>&1 || docker build -t m563xx-sim docker
[ -d tools/verilator/include ] || { mkdir -p tools/verilator; docker run --rm m563xx-sim tar -C /usr/share/verilator -cf - include | tar -C tools/verilator -xf -; }
make -C sim/cosim obj/Vcosim_top.h; make -C sim/sys obj/Vdsp56303.h CLK=72000000
cmake -S ref/gearmulator -B ref/gearmulator/temp/interp -DCMAKE_BUILD_TYPE=Release -DDSP56K_FORCE_INTERPRETER=ON -Dgearmulator_BUILD_JUCEPLUGIN=OFF -DSYSTB_CLK_HZ=72000000
# Microwave II tools (tools/xtload): interpreter build with only the XT
O=""; for x in 88EMU CANDYVERB DIGISPACE GOLDFINGER JADE JE8086 NODALRED2X NOVA OL3S OSIRUS OSTIRUS SONIQVX SXX330 VAVRA; do O="$O -Dgearmulator_SYNTH_$x=OFF"; done
cmake -S ref/gearmulator -B ref/gearmulator/temp/xt -DCMAKE_BUILD_TYPE=Release -DDSP56K_FORCE_INTERPRETER=ON -Dgearmulator_BUILD_JUCEPLUGIN=OFF -Dgearmulator_SYNTH_XENIA=ON $O
# microQ load measurement (tools/mqload): the same with only the microQ
cmake -S ref/gearmulator -B ref/gearmulator/temp/mq -DCMAKE_BUILD_TYPE=Release -DDSP56K_FORCE_INTERPRETER=ON -Dgearmulator_BUILD_JUCEPLUGIN=OFF $O -Dgearmulator_SYNTH_XENIA=OFF -Dgearmulator_SYNTH_VAVRA=ON
echo "ready. Put 1.mid and 2.mid into fw/virus and run sim/run_mid.sh fw/virus/1.mid fw/virus/2.mid, it makes releases/boot.rom for the other tests"
