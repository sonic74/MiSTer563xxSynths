// The coefficients the filter curve takes from the running core against the emulator's. usage: core_tb boot.rom case.cf seconds cc=value,... (note 24 half a second before the end)
// or: core_tb boot.rom out.cf seconds demo = the demo song, every calculation is written in the format of tools/vatrace/filter_log.h
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <vector>
#include "Vcore_top.h"
#include "Vcore_top___024root.h"
#define V(n) T.rootp->core_top__DOT__fv__DOT__##n
int main(int, char** v)
{
	std::vector<uint32_t> rom(0x18000); FILE* f = fopen(v[1], "rb"); if(!f || fread(rom.data(), 4, rom.size(), f) != rom.size()) return 1; fclose(f);
	const bool demo = !strcmp(v[4], "demo"); uint32_t q[21], e[21] = {}; if(!demo) { f = fopen(v[2], "rb"); if(!f) return 1; while(fread(q, 4, 21, f) == 21) if(!(q[0] >> 31)) memcpy(e, q, 84); fclose(f); }
	FILE* log = demo ? fopen(v[2], "wb") : nullptr; long calcs = 0;
	auto& T = *new Vcore_top; const uint64_t end = uint64_t(atof(v[3]) * 46875), on = end - 23437; T.midi_rx = 1; T.rst = 1; for(int i = 0; i < 20; ++i) { T.clk = 1; T.eval(); T.clk = 0; T.eval(); } T.rst = 0;
	std::deque<int> bits; auto send = [&](int b) { bits.push_back(0); for(int i = 0; i < 8; ++i) bits.push_back(b >> i & 1); bits.push_back(1); };
	int bc = 0, lat = 0, pics = 0; uint64_t fr = 0, lastst = 0; bool cc = false, nt = false;
	for(uint64_t c = 0; fr < end; ++c)
	{
		T.rom_ack = 0; if(T.rom_req) { if(++lat == 40) { T.rom_ack = 1; T.rom_data = rom[T.rom_addr] & 0xffffff; lat = 0; } } else lat = 0;
		if(++bc == 2304) { bc = 0; int b = 1; if(!bits.empty()) { b = bits.front(); bits.pop_front(); } T.midi_rx = b; }
		if(T.audio_strobe) ++fr;
		T.demo_req = 0;
		if(demo && !cc && fr > 5000 && T.running) { cc = nt = true; T.demo_req = 1; }
		if(!cc && fr > 5000 && T.running) { cc = true; for(const char* p = v[4]; *p;) { const int n = strtol(p, (char**)&p, 10); ++p; const int x = strtol(p, (char**)&p, 10); if(*p) ++p; send(0xb0); send(n); send(x); } }
		if(!nt && fr > on) { nt = true; send(0x90); send(24); send(100); }
		T.frame_end = c % 1201000 == 0; pics += T.frame_end && T.shown;
		T.clk = 1; T.eval(); T.clk = 0; T.eval();
		if(log && V(done)) { uint32_t g[21] = { uint32_t(fr), 0x2f919u + 0x35 * V(vc) }; for(int i = 0; i < 5; ++i) { g[2 + i] = V(c1)[i]; g[7 + i] = V(c2)[i]; } for(int i = 0; i < 6; ++i) g[12 + i] = V(y6)[i]; g[18] = V(g1); g[19] = V(twice); g[20] = V(rt); fwrite(g, 4, 21, log); ++calcs; }
	}
	if(demo) { fclose(log); printf("%ld calculations, curve in %d pictures\n", calcs, pics); return !calcs; }
	uint32_t g[21] = { 0, 0x2f919u + 0x35 * V(sel) }; for(int i = 0; i < 5; ++i) { g[2 + i] = V(hc1)[i]; g[7 + i] = V(hc2)[i]; } g[12] = V(hf1); g[13] = V(hf2); g[16] = V(hg2); g[17] = V(hm); g[18] = V(hg1); g[19] = V(htw); g[20] = V(hrt);
	int diff = 0; for(int i = 1; i < 21; ++i) if(i != 14 && i != 15 && g[i] != e[i]) { ++diff; printf("   word %d: core %06x, emulator %06x\n", i, g[i], e[i]); }
	printf("%s %s: %d of 18 values different, curve in %d pictures, live %d\n", diff || !pics ? "FAIL" : "OK", v[2], diff, pics, int(V(live))); return diff || !pics;
}
