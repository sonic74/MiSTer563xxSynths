// mw_rom: download through ioctl into a DDR3 model, then random word reads through the cache, then an instruction
// stream (words and longs, jumps, data reads in between) as mw_core does it: buffer first, else the cache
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
	T.prog = 0; T.take = 0; T.take2 = 0; T.faddr = 0;
	T.reset = 1; for(int i = 0; i < 3000; ++i) tick(); T.reset = 0;
	int bad = 0; auto chk = [&](const char* t, bool ok) { bad += !ok; printf("%-60s %s\n", t, ok ? "ok" : "WRONG"); };
	typedef std::vector<uint8_t> V;
	auto load = [&](const V& d, int index)
	{
		T.ioctl_index = index; T.ioctl_download = 1; for(int i = 0; i < 20; ++i) tick();
		for(uint32_t i = 0; i < d.size(); ++i) { T.ioctl_addr = i; T.ioctl_dout = d[i]; T.ioctl_wr = 1; tick(); T.ioctl_wr = 0; while(T.ioctl_wait) tick(); }
		for(int i = 0; i < 50; ++i) tick();
		T.ioctl_download = 0; for(int i = 0; i < 3000; ++i) tick();
	};
	img[0] = 0xc0; img[1] = 0xde; img[2] = 0; V lo, up; for(size_t i = 0; i < img.size(); i += 2) { lo.push_back(img[i]); up.push_back(img[i + 1]); }
	auto clear = [&] { for(auto& b : ddr) b = 0x5a; };
	auto is = [&](bool l, bool b, bool n) { return T.loaded == l && T.bad == b && T.need2 == n; };
	clear(); load(img, 0); chk("both halves in one file", is(1, 0, 0) && ddr == img);
	clear(); load(lo, 0x40); chk("lower half: other one missing", is(0, 0, 1)); load(up, 1); chk("upper half: loaded, same image", is(1, 0, 0) && ddr == img);
	load(up, 1); chk("one of them again: other one missing", is(0, 0, 1)); load(lo, 0); chk("other order: loaded, same image", is(1, 0, 0) && ddr == img);
	clear(); load(lo, 0); load(lo, 1); chk("the same half twice: still missing", is(0, 0, 1)); V x = up; x[0] = 0x4d; load(x, 1); chk("another file: refused, nothing written", is(0, 1, 1) && ddr[1] == 0x5a);
	x = up; x.resize(100000); load(x, 1); chk("cut off: refused", is(0, 1, 1)); x = up; x.resize(140000); load(x, 1); chk("too long: refused", is(0, 1, 1)); load(up, 1); chk("right one: loaded, same image", is(1, 0, 0) && ddr == img);
	x = lo; x.resize(1); load(x, 0); chk("one byte: refused", is(0, 1, 0)); x.clear(); load(x, 0); chk("empty file: refused", is(0, 1, 0)); x = img; x.resize(524288); load(x, 0); chk("both in one file, too long: refused", is(0, 1, 0));
	load(up, 0x40); load(img, 0); chk("one half, then both in one file: loaded", is(1, 0, 0) && ddr == img);
	clear(); load(up, 0); load(lo, 1); chk("the pair for the tests below", is(1, 0, 0) && ddr == img);
	int errs = 0; uint64_t cyc = 0;
	for(int k = 0; k < 200000; ++k)
	{
		const uint32_t a = (k < 100000) ? (rand() & 0x3fffe) : ((k * 2) & 0x3ffe);	// random, then a loop that fits the cache
		T.addr = a >> 1; T.req = 1;
		int n = 0; do { tick(); ++cyc; } while(!T.ack && ++n < 1000);
		const uint16_t w = (img[a] << 8) | img[a + 1];
		if(!T.ack || (T.data >> 16) != w) { if(errs++ < 10) printf("addr %05x: %04x expected %04x ack %d\n", a, T.data >> 16, w, T.ack); }
		T.req = 0; tick(); ++cyc;
	}
	printf("%s, %d errors, %.1f clocks per read\n", errs ? "FAILED" : "OK", errs, double(cyc) / 200000);
	// instruction stream
	auto word = [&](uint32_t a) { a &= 0x3ffff; return uint32_t(img[a] << 8 | img[a + 1]); };
	uint32_t pc = 0; int serr = 0; uint64_t clocks = 0, fast = 0, acc = 0, slowTwo = 0;
	const int N = 1000000;
	for(int k = 0; k < N; ++k)
	{
		const int r = rand() % 100;
		const bool data = r < 10, lng = rand() % 3 == 0;
		if(r >= 90) pc = (rand() % 20 ? rand() & 0x1ffe : rand() & 0x3fffe);	// jump, mostly within the cache size
		if(pc > 0x3fff0) pc = 0;
		const uint32_t a = data ? (rand() & 0x3fff8) + (rand() & 6) : pc;
		if(!data) pc += lng ? 4 : 2;
		++acc;
		for(int part = 0; part < (lng ? 2 : 1); )
		{
			const uint32_t ca = a + 2 * part;
			T.prog = !data; T.addr = (ca & 0x3ffff) >> 1; T.faddr = (a & 0x3ffff) >> 1; T.take2 = lng; T.take = 0; T.req = 0; T.DDRAM_DOUT_READY = 0;
			T.eval();
			const bool f = part == 0 && (lng ? T.hit2 : T.hit);
			if(f)
			{
				const uint32_t e = lng ? word(a) << 16 | word(a + 2) : word(a);
				const uint32_t g = lng ? T.fdata : T.fdata >> 16;
				if(g != e && serr++ < 10) printf("buffer %05x: %08x expected %08x\n", a, g, e);
				T.take = 1; ++fast; tick(); ++clocks; T.take = 0; break;
			}
			T.req = 1; int n = 0;
			bool late = false;
			do { tick(); ++clocks; if(!T.ack && part == 0 && (lng ? T.hit2 : T.hit)) { late = true; break; } } while(!T.ack && ++n < 1000);
			if(late) continue;	// the buffer got it meanwhile
			if(!T.ack) { printf("no answer at %05x\n", ca); return 1; }
			const uint32_t d = T.data; const bool two = T.two;
			if((d >> 16) != word(ca) && serr++ < 10) printf("cache %05x: %04x expected %04x\n", ca, d >> 16, word(ca));
			if(two && (d & 0xffff) != word(ca + 2) && serr++ < 10) printf("cache %05x second word: %04x expected %04x\n", ca, d & 0xffff, word(ca + 2));
			if(two != ((ca & 6) != 6) && serr++ < 10) printf("two wrong at %05x\n", ca);
			tick(); ++clocks;	// the acknowledge clock
			if(lng && part == 0 && two) { ++slowTwo; break; }
			++part;
		}
		T.req = 0; for(int i = rand() % 6; i > 0; --i) tick();
	}
	printf("%s, stream: %d errors, %.1f %% from the buffer, %.2f clocks per access\n", serr ? "FAILED" : "OK", serr, 100.0 * fast / acc, double(clocks) / acc);
	return errs != 0 || serr != 0 || bad;
}
