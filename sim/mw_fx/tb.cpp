// Effects memory (mw_fx_mem) against a plain memory: random and moving addresses, several delay lines, bursts of stores, DDR3 with random delays.
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <deque>
#include <vector>
#include "Vmw_fx_mem.h"
int main(int argc, char** argv)
{
	const int seed = argc > 1 ? atoi(argv[1]) : 1; srand(seed); auto& T = *new Vmw_fx_mem; const uint32_t W = 0x18000;
	std::vector<uint32_t> ref(W), ddr(W); for(uint32_t i = 0; i < W; ++i) ref[i] = ddr[i] = (i * 7919u + seed) & 0xffffff;
	struct Rd { int t; uint32_t a; }; std::deque<Rd> q; uint64_t cyc = 0; int lat = 10 + seed % 40, busyp = seed % 5;
	T.clk = 0; T.rst = 1; T.l_req = T.s_req = 0; T.d_busy = 0; T.d_valid = 0; T.eval();
	uint64_t loads = 0, wait = 0, err = 0, stores = 0, maxw = 0;
	auto tick = [&] {                                              // inputs were set; the DDR3 side answers
		T.d_busy = rand() % 10 < busyp; T.d_valid = 0;
		if(!q.empty() && --q.front().t <= 0) { T.d_valid = 1; const uint32_t a = q.front().a; T.d_dout = (uint64_t(0xa5) << 56) | (uint64_t(ddr[a + 1]) << 32) | ddr[a]; q.pop_front(); if(!q.empty() && q.front().t <= 0) q.front().t = rand() % 4 == 0 ? 3 : 1; }
		T.eval();
		if(!T.d_busy && T.d_we) { const uint32_t a = T.d_addr * 2u; if(T.d_be != 0x07 && T.d_be != 0x70) ++err; if(T.d_be & 1) ddr[a] = T.d_din & 0xffffff; else ddr[a + 1] = (T.d_din >> 32) & 0xffffff; }
		if(!T.d_busy && T.d_rd) { const uint32_t a = T.d_addr * 2u; for(int i = 0; i < 4; ++i) q.push_back({i ? 0 : lat + rand() % 30, a + 2 * i}); }
		T.clk = 1; T.eval(); T.clk = 0; T.eval(); ++cyc; };
	tick(); tick(); T.rst = 0;
	auto store = [&](uint32_t a, uint32_t d) { T.s_req = 1; T.s_addr = a; T.s_data = d; for(;;) { T.eval(); const bool ok = T.s_ok; tick(); if(ok) break; } T.s_req = 0; ref[a] = d; ++stores; };
	auto load = [&](uint32_t a) { T.l_req = 1; T.l_addr = a; uint64_t w = 0; for(;;) { T.eval(); const bool ok = T.l_ok; tick(); if(ok) break; if(++w > 100000) { printf("STUCK\n"); exit(1); } } T.l_req = 0; T.eval();
		if(T.l_q != ref[a]) { if(err++ < 5) printf("load %05x: %06x, expected %06x at %llu\n", a, (unsigned)T.l_q, ref[a], (unsigned long long)cyc); } ++loads; wait += w; if(w > maxw) maxw = w; };
	auto idle = [&](int n) { while(n-- > 0) tick(); };
	// clear and read back, as the firmware does at the start
	for(uint32_t a = 0; a < 3000; ++a) store(a, rand() & 0xffffff); for(uint32_t a = 0; a < 3000; ++a) load(a);
	// random accesses in a small and a large range, close together; now and then a reset of the DSP
	for(int i = 0; i < 60000; ++i) { const uint32_t a = (rand() % 3 ? rand() % 200 : rand() % W); switch(rand() % 5) { case 0: case 1: store(a, rand() & 0xffffff); break; case 2: case 3: load(a); break; default: idle(rand() % 20); }
		if(rand() % 20000 == 0) { T.rst = 1; idle(1 + rand() % 3); T.rst = 0; } }
	printf("seed %d: random: %llu loads, %.1f clocks waiting on average\n", seed, (unsigned long long)loads, double(wait) / loads);
	// delay lines: 6 reads and 6 writes per sample of 1800 clocks
	loads = wait = maxw = 0; uint32_t p[6], d[6]; for(int i = 0; i < 6; ++i) { p[i] = rand() % 0x3000; d[i] = 1 + rand() % (i < 2 ? 12 : 0x2f00); } const int dir = seed & 1 ? 1 : 0x2fff;
	for(int s = 0; s < 6000; ++s) { for(int i = 0; i < 6; ++i) { const uint32_t b = i * 0x3000 + 0x6000 * 0; store(b + p[i], rand() & 0xffffff); load(b + (p[i] + (dir == 1 ? 0x3000 - d[i] : d[i])) % 0x3000); p[i] = (p[i] + dir) % 0x3000; if(rand() % 300 == 0 && d[i] > 2 && d[i] < 0x2ef0) d[i] += rand() % 3 - 1; idle(rand() % 40); } idle(1500); }
	printf("seed %d: delay lines: %.3f clocks waiting per load (longest %llu)\n", seed, double(wait) / loads, (unsigned long long)maxw);
	for(uint32_t a = 0; a < W; a += 1 + rand() % 3) load(a); idle(2000); if(ref != ddr) { puts("DDR3 contents differ"); ++err; }
	printf("seed %d: %s, %llu errors\n", seed, err ? "FAIL" : "OK", (unsigned long long)err); return err != 0;
}
