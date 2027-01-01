// Listens to the DSP program of the Virus A: filter coefficients of the voices and new notes, as rtl/filter_view.sv does.
// Records of 21 words: sample, voice state address, X 620-624 of filter 1, of filter 2, 2ddc6..2ddcb, gain of the second 24 dB stage, filter 1 twice, routing (0 serial, 1 parallel, 2 split).
// New note: bit 31 of the sample set, the other words without meaning. Call from the onMem hook.
#pragma once
#include <cstdio>
#include "dsp56kEmu/dsp.h"
struct FilterLog
{
	uint32_t x[5] = {}, cf[21] = {}, pos = 0; int pass = 2; FILE* f = nullptr;
	void mem(const dsp56k::DSP* d, dsp56k::EMemArea a, uint32_t ad, bool w, uint32_t val)
	{
		if(!f) return;
		if(w && a == dsp56k::MemArea_X && ad >= 0x620 && ad < 0x625) { x[ad - 0x620] = val; if(ad == 0x622 && pass < 2) { for(int i = 0; i < 5; ++i) cf[2 + pass * 5 + i] = x[i]; if(++pass == 2) { cf[0] = pos; fwrite(cf, 4, 21, f); } } }
		else if(w && ad == 0x2ddcc) { cf[1] = val; cf[18] = cf[16]; pass = 0; }
		else if(w && ad >= 0x2ddc6 && ad < 0x2ddcc) cf[12 + ad - 0x2ddc6] = val;
		else if(w && ad >= 0x2f90b && ad <= 0x2fb52 && (ad - 0x2f90b) % 0x35 == 0) { uint32_t n[21] = { pos | 0x80000000u, ad + 14 }; fwrite(n, 4, 21, f); }
		else if(!w && a == dsp56k::MemArea_X && pass < 2 && d)
		{
			// pointers to the filter routines: single sound X $58c, $58e, parts $25a64, $25a66 + $188 n
			auto part = [](uint32_t x) { return x == 0x58c || (x >= 0x25a64 && x < 0x25a64 + 16 * 0x188 && (x - 0x25a64) % 0x188 == 0); };
			if(part(ad)) cf[19] = d->memory().get(a, ad) == 0x27d3c;                                                                                                // others: 27d09, 27d08 (parallel), 2b607 (split)
			else if(part(ad - 2)) { const uint32_t p = d->memory().get(a, ad); cf[20] = p == 0x27da4 ? 1 : p == 0x2b623 ? 2 : 0; }    // serial: 27d68
		}
	}
};
