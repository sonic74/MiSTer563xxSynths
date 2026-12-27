// usage: tb in.f32(mono) out.f32 new|old  : 46875 Hz in, 48 kHz out through MiSTer's audio_out
#include <cstdio>
#include <cstring>
#include <cmath>
#include <cstdlib>
#include <vector>
#include "Vtop.h"
#include "verilated.h"
int main(int c_, char** v)
{
	std::vector<float> x; FILE* f = fopen(v[1], "rb"); float s; while(fread(&s, 4, 1, f) == 1) x.push_back(s); fclose(f);
	auto& T = *new Vtop; std::vector<float> o; T.use_new = !strcmp(v[3], "new"); T.use_ideal = !strcmp(v[3], "ideal"); const double w = c_ > 4 ? 2 * M_PI * atof(v[4]) / 72e6 : 0; T.rst = T.areset = 1;
	for(int i = 0; i < 8; ++i) { T.clk72 = T.clka = i & 1; T.eval(); } T.rst = T.areset = 0; T.clk72 = T.clka = 0; T.eval();
	uint64_t c = 0, a = 0; size_t k = 0; bool pce = false;
	while(k < x.size())
	{
		// next edge of either clock: 72 MHz and 24.576 MHz
		if(double(c) / 72e6 <= double(a) / 24.576e6)
		{
			T.strobe = c % 1536 == 0; if(T.strobe) { const int32_t q = int32_t(x[k++] * 8388607.f); T.l = q & 0xffffff; T.r = q & 0xffffff; }
			if(T.use_ideal && c % 8 == 0) T.ideal = int16_t(lrint(16384 * sin(w * double(c)))) & 0xffff;   // practically continuous (9 MHz)
			T.clk72 = 1; T.eval(); T.clk72 = 0; T.eval(); ++c;
		}
		else { T.clka = 1; T.eval(); T.clka = 0; T.eval(); ++a; if(T.oce && !pce) o.push_back(int16_t(T.ol) / 32768.f); pce = T.oce; }
	}
	f = fopen(v[2], "wb"); fwrite(o.data(), 4, o.size(), f); fclose(f);
}
