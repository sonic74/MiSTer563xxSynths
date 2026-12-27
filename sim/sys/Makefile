ROOT:=$(abspath $(dir $(lastword $(MAKEFILE_LIST)))/../..)
# simulated DSP clock, use 'make clean all CLK=60000000' to change
CLK?=96000000
D=$(ROOT)/rtl/dsp
RTL=$(D)/dsp56k_pkg.sv $(D)/ram.sv $(D)/dsp_mem.sv $(D)/dsp56303_periph.sv $(D)/dsp56k_core.sv $(D)/dsp56303.sv
all: obj/Vdsp56303.h
	cd $(ROOT)/ref/gearmulator/temp/interp && cmake -DSYSTB_CLK_HZ=$(CLK) . > /dev/null && make -j32 systb
obj/Vdsp56303.h: $(RTL) $(D)/dsp56k_dec.svh $(D)/dsp56k_uop.svh
	rm -rf obj && mkdir obj
	docker run --rm -v $(ROOT):$(ROOT):ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --public-flat-rw \
	  -Wno-fatal -Wno-WIDTH -Wno-MULTIDRIVEN -Wno-UNOPTFLAT -I$(D) $(RTL) --top-module dsp56303 -GCLK_HZ=$(CLK) -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." | tar -C obj -xf -
clean:
	rm -rf obj
.PHONY: all clean
