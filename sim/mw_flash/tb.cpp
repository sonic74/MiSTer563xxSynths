// mw_flash + mw_rom against a model: random programming, erasing and reading as the firmware does it (random data, no firmware needed),
// sound file: new, load, save only the changed blocks, wrong files, write errors, read only, file before the firmware, changes while saving
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <vector>
#include "Vtop.h"
#include "verilated.h"
typedef std::vector<uint8_t> V;
static Vtop* T; static V ddr(0x40000), ref(0x40000), file; static uint64_t cyc = 0; static int evs[6], errs = 0, writes = 0, wrfail = 0; static std::vector<int> wrBlocks;
static std::deque<std::pair<int, uint64_t>> rdq; static int sdst = 0, sdw = 0, sdi = 0, sdop = 0;
#define CHECK(c, ...) do { if(!(c)) { printf("FAIL: "); printf(__VA_ARGS__); printf("\n"); ++errs; } } while(0)
static void tick()
{
	T->DDRAM_BUSY = rand() % 6 == 0; T->DDRAM_DOUT_READY = 0;
	if(!rdq.empty() && --rdq.front().first <= 0) { T->DDRAM_DOUT = rdq.front().second; T->DDRAM_DOUT_READY = 1; rdq.pop_front(); }
	T->sd_buff_wr = 0;
	switch(sdst) {
	case 0: if(T->sd_rd || T->sd_wr) { sdop = T->sd_wr; sdw = 50 + rand() % 200; sdst = 1; } break;
	case 1: if(!--sdw) { T->sd_ack = 1; T->sd_buff_addr = 0; sdi = 0; sdst = 2; sdw = 8; } break;
	case 2: if(--sdw == 3 && !sdop) { T->sd_buff_dout = file[T->sd_lba * 512 + sdi]; T->sd_buff_wr = 1; }
		if(sdw == 2 && sdop && !(wrfail && sdi == 300)) file[T->sd_lba * 512 + sdi] = T->sd_buff_din;
		if(sdw <= 0) { sdw = 5 + rand() % 3; if(++sdi == 512) { T->sd_ack = 0; if(sdop) { ++writes; wrBlocks.push_back(T->sd_lba); } sdst = 0; } else T->sd_buff_addr = sdi; } break;
	}
	T->eval();
	if(!T->DDRAM_BUSY) {
		const uint32_t a = (T->DDRAM_ADDR & 0x7fff) * 8;
		if(T->DDRAM_WE) for(int i = 0; i < 8; ++i) if(T->DDRAM_BE >> i & 1) ddr[a + i] = T->DDRAM_DIN >> (8 * i);
		if(T->DDRAM_RD) { uint64_t d = 0; for(int i = 0; i < 8; ++i) d |= uint64_t(ddr[a + i]) << (8 * i); rdq.push_back({3 + rand() % 15, d}); }
	}
	for(int i = 0; i < 6; ++i) evs[i] += T->ev >> i & 1;
	T->clk = 1; T->eval(); T->clk = 0; T->eval(); ++cyc;
}
static void run(int n) { while(n--) tick(); }
static uint16_t rd(uint32_t a, bool prog)
{
	T->addr = a >> 1; T->prog = prog; T->take = 0; T->req = 0; T->DDRAM_DOUT_READY = 0; T->eval();
	if(T->hit) { const uint16_t v = T->fdata >> 16; T->take = 1; tick(); T->take = 0; return v; }
	T->req = 1; int n = 0; while(!T->ack && ++n < 5000) tick(); const uint16_t v = T->data >> 16; if(!T->ack) CHECK(false, "no answer to a read"); T->req = 0; tick(); return v;
}
static void check(uint32_t a, bool prog) { const uint16_t v = rd(a, prog), e = ref[a] << 8 | ref[a + 1]; if(errs < 10) CHECK(v == e, "read %05x: %04x expected %04x", a, v, e); }
static int longest = 0;
static void wr(uint32_t a, uint16_t d) { T->w_addr = a >> 1; T->w_data = d; T->w_word = 1; T->w_req = 1; int n = 0; do tick(); while(!T->w_ack && ++n < 2000000); longest = std::max(longest, n); T->w_req = 0; tick(); if(rand() % 4 == 0) check(rand() & 0x3fffe, true); }
static void prog(uint32_t a, uint16_t d) { wr(0xaaaa, 0xaaaa); wr(0x5554, 0x5555); wr(0xaaaa, 0xa0a0); wr(a, d); ref[a] &= d >> 8; ref[a + 1] &= d; check(a, false); check(a, true); }
static void erase(uint32_t a) { wr(0xaaaa, 0xaaaa); wr(0x5554, 0x5555); wr(0xaaaa, 0x8080); wr(0xaaaa, 0xaaaa); wr(0x5554, 0x5555); wr(a, 0x3030); memset(&ref[a & 0x38000], 0xff, 0x8000); check(a, false); check((a & 0x38000) + 0x7ffe, false); }
static void clr() { memset(evs, 0, sizeof evs); writes = 0; wrBlocks.clear(); }
static void mount(bool ro = false) { T->img_size = file.size(); T->img_readonly = ro; T->img_mounted = 1; run(20); T->img_mounted = 0; run(3); }
static void settle() { int q = 0; for(int n = 0; n < 6000000 && q < 450000; ++n) { tick(); q = (sdst || T->hold || T->sd_rd || T->sd_wr) ? 0 : q + 1; } }
static bool same() { return ddr == ref && file.size() == 98816 && !memcmp(&file[512], &ref[0x28000], 0x18000) && !memcmp(&file[0], "MWXT FLASH 1\0\0\0\0", 16); }
static void ev(const char* t, int l, int n, int s, int b, int nf, int e) { const int w[] = {l, n, s, b, nf, e}; const bool ok = !memcmp(w, evs, sizeof w); printf("%-46s %4d blocks written  %s\n", t, writes, ok ? "" : "EVENTS WRONG"); if(!ok) { for(int x : evs) printf(" %d", x); puts(""); } errs += !ok; }
int main(int argc, char** argv)
{
	srand(argc > 1 ? atoi(argv[1]) : 1); T = new Vtop; for(auto& b : ref) b = rand(); const V factory = ref; ddr = ref;
	T->reset = 1; run(20); T->reset = 0; run(1100);
	// file chosen before the firmware is there
	file.assign(98816, 0); mount(); run(20000); ev("new file before the firmware", 0, 0, 0, 0, 0, 0); T->rom_loaded = 1; settle(); ev("  firmware loaded", 0, 1, 1, 0, 0, 0); CHECK(same() && writes == 193, "new file"); CHECK(ref == factory, "content changed");
	// one sound: 96 words
	clr(); erase(0x38000); settle(); ev("sector erased", 0, 0, 1, 0, 0, 0); CHECK(same() && writes == 64, "erase");
	clr(); for(int i = 0; i < 96; ++i) prog(0x3d99a + 2 * i, rand()); settle(); ev("96 words", 0, 0, 1, 0, 0, 0); CHECK(same() && writes == 2, "one sound");
	clr(); for(int i = 0; i < 200; ++i) { const uint32_t a = 0x28000 + (rand() % 0x18000 & ~1); prog(a, rand()); if(i % 50 == 49) erase(0x28000 + (rand() % 3) * 0x8000); } settle(); ev("random words and sectors", 0, 0, 1, 0, 0, 0); CHECK(same(), "random");
	clr(); prog(0x29000, 0); for(int i = 0; i < 1000000 && !T->sd_wr; ++i) tick(); for(int i = 0; i < 300; ++i) { prog(0x29000 + (rand() & 0xffe), rand()); run(rand() % 200); } settle(); ev("changes while a block is saved", 0, 0, evs[2], 0, 0, 0); CHECK(same() && evs[2] >= 1, "changes while saving");
	clr(); for(uint32_t i = 0; i < 20000; ++i) check(rand() & 0x3fffe, rand() & 1); settle(); ev("only reading", 0, 0, 0, 0, 0, 0); CHECK(writes == 0, "written without a change");
	clr(); wr(0xaaaa, 0xaaaa); wr(0x5554, 0x5555); wr(0x1000, 0xf0f0); wr(0x38000, 0x3030); wr(0xaaaa, 0xaaaa); wr(0x38000, 0); settle(); ev("incomplete commands", 0, 0, 0, 0, 0, 0); CHECK(same(), "incomplete command did something");
	// firmware loaded again, the file wins
	clr(); { V keep = ref; ddr = factory; T->rom_loaded = 0; run(100); T->rom_loaded = 1; settle(); ev("firmware loaded again", 1, 0, 0, 0, 0, 0); CHECK(same(), "file not loaded again"); }
	for(int i = 0; i < 20000; ++i) check(rand() & 0x3fffe, rand() & 1);
	// write error, then a good one
	clr(); wrfail = 1; prog(0x30000, 0x1234 & (ref[0x30000] << 8 | ref[0x30001])); ref = ddr; prog(0x30000 + 300, 0); settle(); ev("write error", 0, 0, 0, 0, 0, 1); wrfail = 0; clr(); prog(0x31000, 0); settle(); ev("  next change", 0, 0, 1, 0, 0, 0); CHECK(same(), "not repaired after an error");
	// wrong files are never written
	V good = file;
	for(int k = 0; k < 4; ++k) { clr(); file = good; if(k == 0) file.resize(65536); if(k == 1) file[3] ^= 1; if(k == 2) { file.assign(98816, 0); file[98000] = 1; } if(k == 3) file[400] = 7; const V b = file; mount(); settle(); prog(0x28000 + 2 * k, 0); settle(); ev(k == 0 ? "wrong size" : k == 1 ? "wrong header" : k == 2 ? "zeros but not all" : "header not clean", 0, 0, 0, 2, 0, 0); CHECK(file == b && writes == 0, "wrong file changed"); }
	clr(); file.clear(); mount(); settle(); prog(0x2a000, 0); settle(); ev("no file", 0, 0, 0, 0, 1, 0);
	clr(); file = good; mount(true); settle(); memcpy(&ref[0x28000], &good[512], 0x18000); prog(0x2a000, 0); settle(); ev("read only file", 1, 0, 0, 0, 0, 1); CHECK(file == good, "read only file changed");
	clr(); mount(); settle(); memcpy(&ref[0x28000], &good[512], 0x18000); ev("same file, writable", 1, 0, 0, 0, 0, 0); CHECK(same(), "load");
	printf("longest wait of the CPU %d clocks (%.2f ms at 72 MHz)\n%s\n", longest, longest / 72e3, errs ? "FAILED" : "all OK"); return errs != 0;
}
