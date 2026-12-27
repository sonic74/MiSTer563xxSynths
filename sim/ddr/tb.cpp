// ddr_rom: download the real boot.rom byte by byte, read all words back, random waitrequest and latency
#include <cstdio>
#include <cstdlib>
#include <vector>
#include <map>
#include <deque>
#include "Vddr_rom.h"
#include "verilated.h"
int main(int c, char** v)
{
	std::vector<uint8_t> rom(393216); FILE* f = fopen(v[1], "rb"); if(!f || fread(rom.data(), 1, rom.size(), f) != rom.size()) return 1;
	auto& T = *new Vddr_rom; std::map<uint32_t, uint64_t> mem; std::deque<std::pair<uint64_t, uint64_t>> q; uint64_t cyc = 0; srand(1);
	bool ack = false; uint32_t data = 0; bool wait = false;
	auto tick = [&] {
		T.DDRAM_BUSY = rand() % 3 == 0; T.DDRAM_DOUT_READY = !q.empty() && q.front().first <= cyc; T.DDRAM_DOUT = T.DDRAM_DOUT_READY ? q.front().second : 0xdeadbeefdeadbeefull;
		if(T.DDRAM_DOUT_READY) q.pop_front();
		T.eval(); wait = T.dl_wait;
		if(!T.DDRAM_BUSY && T.DDRAM_WE) for(int i = 0; i < 8; ++i) if(T.DDRAM_BE >> i & 1) { auto& m = mem[T.DDRAM_ADDR]; m = (m & ~(0xffull << 8 * i)) | (T.DDRAM_DIN & (0xffull << 8 * i)); }
		if(!T.DDRAM_BUSY && T.DDRAM_RD) q.push_back({cyc + 3 + rand() % 30, mem[T.DDRAM_ADDR]});
		T.clk = 1; T.eval(); ack = T.ack; data = T.data; T.clk = 0; T.eval(); ++cyc; };
	T.reset = 1; tick(); tick(); T.reset = 0;
	for(size_t i = 0; i < rom.size(); ++i) { T.dl_wr = 1; T.dl_addr = i; T.dl_data = rom[i]; tick(); T.dl_wr = 0; do tick(); while(wait); }
	size_t bad = 0; uint32_t lo = ~0u, hi = 0; for(auto& m : mem) { lo = std::min(lo, m.first); hi = std::max(hi, m.first); }
	for(size_t w = 0; w < rom.size() / 4; ++w) { T.req = 1; T.addr = w; int n = 0; do tick(); while(!ack && ++n < 1000); bad += data != (uint32_t)(rom[4 * w] | rom[4 * w + 1] << 8 | rom[4 * w + 2] << 16) || n >= 1000; T.req = 0; tick(); }
	printf("%zu words read back, %zu errors, DDR bytes %09llx..%09llx\n", rom.size() / 4, bad, lo * 8ull, hi * 8ull + 7); return bad != 0;
}
