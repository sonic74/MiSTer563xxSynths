# generate verilated C++ (docker, output streamed out via tar because of userns-remap), then build
ROOT:=$(abspath $(dir $(lastword $(MAKEFILE_LIST)))/../..)
RTL=$(ROOT)/rtl/dsp/dsp56k_pkg.sv $(ROOT)/rtl/dsp/ram.sv $(ROOT)/rtl/dsp/dsp_mem.sv $(ROOT)/rtl/dsp/dsp56k_core.sv $(ROOT)/sim/cosim/cosim_top.sv
all: obj/Vcosim_top.h
	cd $(ROOT)/ref/gearmulator/temp/interp && cmake . > /dev/null && make -j32 cosim
obj/Vcosim_top.h: $(RTL) $(ROOT)/rtl/dsp/dsp56k_dec.svh $(ROOT)/rtl/dsp/dsp56k_uop.svh
	rm -rf obj && mkdir obj
	docker run --rm -v $(ROOT):$(ROOT):ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --public-flat-rw \
	  -Wno-fatal -Wno-WIDTH -Wno-MULTIDRIVEN -Wno-UNOPTFLAT -I$(ROOT)/rtl/dsp $(RTL) --top-module cosim_top -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." | tar -C obj -xf -
