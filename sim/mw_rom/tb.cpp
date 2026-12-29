// mw_rom: download through ioctl into a DDR3 model, then random word reads through the cache
#include <cstdio>
#include <cstdlib>
#include <vector>
#include <deque>
#include "Vmw_rom.h"
#include "verilated.h"
int main(int argc, char** argv)
{
	Verilated::commandArgs(argc, argv);
	auto& T = *new Vmw_rom;
	std::vector<uint8_t> ddr(0x40000, 0), img(0x40000);
	for(auto& b : img) b = rand();
	std::deque<std::pair<int, uint64_t>> rdq;	// delay, data
	auto tick = [&] {
		// DDR3 model, busy now and then, reads answered after 10-30 clocks
		T.DDRAM_BUSY = (rand() % 5) == 0;
		T.DDRAM_DOUT_READY = 0;
		if(!rdq.empty() && --rdq.front().first <= 0) { T.DDRAM_DOUT = rdq.front().second; T.DDRAM_DOUT_READY = 1; rdq.pop_front(); }
		T.eval();
		if(!T.DDRAM_BUSY)
		{
			const uint32_t a = (T.DDRAM_ADDR & 0x7fff) * 8;
			if(T.DDRAM_WE) for(int i = 0; i < 8; ++i) if(T.DDRAM_BE >> i & 1) ddr[a + i] = T.DDRAM_DIN >> (8 * i);
			if(T.DDRAM_RD) { uint64_t d = 0; for(int i = 0; i < 8; ++i) d |= uint64_t(ddr[a + i]) << (8 * i); rdq.push_back({10 + rand() % 20, d}); }
		}
		T.clk = 1; T.eval(); T.clk = 0; T.eval();
	};
	T.reset = 1; for(int i = 0; i < 3000; ++i) tick(); T.reset = 0;
	T.ioctl_index = 0; T.ioctl_download = 1;
	for(uint32_t i = 0; i < img.size(); ++i) { T.ioctl_addr = i; T.ioctl_dout = img[i]; T.ioctl_wr = 1; tick(); T.ioctl_wr = 0; while(T.ioctl_wait) tick(); }
	for(int i = 0; i < 50; ++i) tick();
	T.ioctl_download = 0; for(int i = 0; i < 3000; ++i) tick();
	printf("loaded %d bad %d\n", T.loaded, T.bad);
	int errs = 0; uint64_t cyc = 0;
	for(int k = 0; k < 200000; ++k)
	{
		const uint32_t a = (k < 100000) ? (rand() & 0x3fffe) : ((k * 2) & 0x3ffe);	// random, then a loop that fits the cache
		T.addr = a >> 1; T.req = 1;
		int n = 0; do { tick(); ++cyc; } while(!T.ack && ++n < 1000);
		const uint16_t w = (img[a] << 8) | img[a + 1];
		if(!T.ack || T.data != w) { if(errs++ < 10) printf("addr %05x: %04x expected %04x ack %d\n", a, T.data, w, T.ack); }
		T.req = 0; tick(); ++cyc;
	}
	printf("%s, %d errors, %.1f clocks per read\n", errs ? "FAILED" : "OK", errs, double(cyc) / 200000);
	return errs != 0;
}
