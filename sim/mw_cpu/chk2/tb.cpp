// A program of random CHK2.x / CMP2.x (a0),Rn; flags and exception (vector 6, format 2) compared with the definition.
#include "Vcpu32.h"
#include "verilated.h"
#include <cstdio>
#include <cstdlib>
#include <random>
#include <vector>
double sc_time_stamp() { return 0; }
static std::vector<uint8_t> m(0x800000);
static uint32_t at; static void w(uint32_t v) { m[at++] = v >> 8; m[at++] = v; } static void l(uint32_t v) { w(v >> 16); w(v & 0xffff); }
static uint32_t rd(uint32_t a, int n) { uint32_t v = 0; while(n--) v = v << 8 | m[a++ & 0x7fffff]; return v; }
int main(int c, char** v)
{
	const int N = c > 1 ? atoi(v[1]) : 20000; std::mt19937 g(1); std::vector<std::vector<uint16_t>> want; const uint32_t OUT = 0x600000, TBL = 0x400000, H = 0x300;
	at = 6 * 4; l(H); at = H; w(0x32fc); w(0x55aa); w(0x32d7); w(0x32ef); w(6); w(0x22ef); w(8); w(0x4e73);	// marker, SR, format word, address of the instruction; rte
	at = 0x1000; w(0x227c); l(OUT); int traps = 0;
	for(int i = 0; i < N; ++i)
	{
		const int s = g() % 3, bits = 8 << s, n = 1 << s; const bool ar = g() & 1, chk = g() & 1; const uint32_t mask = s == 2 ? ~0u : (1u << bits) - 1;
		auto val = [&] { uint32_t x = g(); switch(g() % 4) { case 0: return x; case 1: return x % 7; case 2: return uint32_t(-int(x % 7)); default: return x & mask; } };
		auto sx = [&](uint32_t x) { return s == 0 ? int32_t(int8_t(x)) : s == 1 ? int32_t(int16_t(x)) : int32_t(x); };
		uint32_t lo = val() & mask, hi = val() & mask, r = val(); if(g() % 5 == 0) r = lo; else if(g() % 5 == 0) r = hi;
		const uint32_t t = TBL + i * 8; for(int k = 0; k < n; ++k) { m[t + k] = lo >> (8 * (n - 1 - k)); m[t + n + k] = hi >> (8 * (n - 1 - k)); }
		w(0x207c); l(t); w(ar ? 0x267c : 0x263c); l(r); const int cc = g() & 31; w(0x44fc); w(cc); const uint32_t pc = at;
		w(0x00d0 | s << 9); w((ar ? 0xb000 : 0x3000) | (chk ? 0x800 : 0)); w(0x40d9);
		// the core (like Musashi) does not extend an address register of byte or word size
		const int32_t cp = ar ? int32_t(r & mask) : sx(r); const bool z = cp == sx(lo) || cp == sx(hi), cf = cp < sx(lo) || cp > sx(hi);
		const uint16_t sr = 0x2700 | (cc & 0x1a) | z << 2 | cf; std::vector<uint16_t> e;
		if(chk && cf) { ++traps; e = {0x55aa, sr, uint16_t(0x2018), uint16_t(pc >> 16), uint16_t(pc)}; } e.push_back(sr); want.push_back(e);
	}
	w(0x4e72); w(0x2700); if(at > TBL) { puts("too many cases"); return 1; }
	Vcpu32 t; t.rst = 1; t.ce = 1; t.reset_pc = 0x1000; t.reset_sp = 0x700000; t.irq_level = 0; long clk = 0, n = 0;
	for(; !t.stopped && clk < 400000000; ++clk) { t.rst = clk < 10; t.clk = 0; t.eval(); t.bus_ack = 0; if(t.bus_req && clk > 10 && !(clk & 1)) { const int b = 1 << t.bus_sz; if(t.bus_we) { for(int k = 0; k < b; ++k) m[(t.bus_addr + k) & 0x7fffff] = t.bus_wdata >> (8 * (b - 1 - k)); } else t.bus_rdata = rd(t.bus_addr, b); t.bus_ack = 1; } t.eval(); t.clk = 1; t.eval(); n += t.dbg_insn; }
	uint32_t p = OUT; int bad = 0; for(int i = 0; i < N && bad < 5; ++i) for(auto x : want[i]) { const uint32_t h = rd(p, 2); p += 2; if(h != x) { printf("case %d: %04x, expected %04x (at %06x)\n", i, h, x, p - 2); ++bad; break; } }
	printf("CHK2/CMP2: %d cases, %d exceptions, %ld instructions, %ld clocks, stopped %d: %s\n", N, traps, n, clk, t.stopped, bad || !t.stopped ? "FAILED" : "OK"); return bad || !t.stopped;
}
