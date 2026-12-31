// file_store with the firmware as boot.rom or as two .mid files: the image in the DDR3 must be the reference image
// usage: tb boot.rom first.mid second.mid part(a-d) | tb - first.mid second.mid w image (writes the image)
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <fstream>
#include <map>
#include <string>
#include <vector>
#include <unistd.h>
#include "Vfile_store.h"
#include "verilated.h"
typedef std::vector<uint8_t> V;
static Vfile_store* T; static std::vector<uint64_t> mem(1 << 18); static std::deque<std::pair<uint64_t, uint64_t>> q; static uint64_t cyc; static int bad;
static void tick()
{
	T->DDRAM_BUSY = rand() % 4 == 0; T->DDRAM_DOUT_READY = 0;
	if(!q.empty() && q.front().first <= cyc) { T->DDRAM_DOUT_READY = 1; T->DDRAM_DOUT = q.front().second; q.pop_front(); }
	T->eval();
	if(!T->DDRAM_BUSY && (T->DDRAM_WE || T->DDRAM_RD))
	{
		const uint32_t a = T->DDRAM_ADDR; if((a >> 25) != 3 || (a & 0x1ffffff) >= mem.size()) { printf("address %x\n", a); exit(1); }
		if(T->DDRAM_WE) { for(int i = 0; i < 8; ++i) if(T->DDRAM_BE >> i & 1) { mem[a & 0x3ffff] &= ~(255ull << 8 * i); mem[a & 0x3ffff] |= T->DDRAM_DIN & 255ull << 8 * i; } }
		else q.push_back({cyc + 10 + rand() % 10, mem[a & 0x3ffff]});
	}
	T->clk = 1; T->eval(); T->clk = 0; T->eval(); ++cyc;
}
static double load(const V& d, int index)
{
	const uint64_t c0 = cyc; T->ioctl_index = index; T->ioctl_download = 1; for(int i = 0; i < 20; ++i) tick();
	for(size_t i = 0; i < d.size(); ++i) { while(T->ioctl_wait) tick(); T->ioctl_wr = 1; T->ioctl_addr = i; T->ioctl_dout = d[i]; tick(); T->ioctl_wr = 0; tick(); tick(); }
	while(T->ioctl_wait) tick(); T->ioctl_download = 0; const uint64_t c1 = cyc; tick(); tick(); while(T->rom_loading) tick(); for(int i = 0; i < 50; ++i) tick(); return (cyc - c1) / 72e6;
}
static void clear() { for(auto& x : mem) x = 0x5a5a5a5a5a5a5a5aull; }
static int differ(const V& ref) { int n = 0, used = 0; for(size_t w = 0; w < ref.size() / 4; ++w) { const uint32_t r = *(const uint32_t*)&ref[w * 4] & 0xffffff, m = mem[w / 2] >> (w & 1 ? 32 : 0) & 0xffffff; if(m != r && !(r == 0 && m == 0x5a5a5a)) { if(n++ < 5) printf("  word %05zx: %06x, expected %06x\n", w, m, r); } used += m != 0x5a5a5a; } return used > 60000 ? n : -1; }
static void chk(const char* t, bool ok) { bad += !ok; printf("%-66s %s\n", t, ok ? "ok" : "WRONG"); fflush(stdout); }
static void reset() { T->reset = 1; for(int i = 0; i < 5; ++i) tick(); T->reset = 0; for(int i = 0; i < 5; ++i) tick(); }
int main(int, char** v)
{
	auto rd = [](const char* f) { std::ifstream s(f, std::ios::binary); return V((std::istreambuf_iterator<char>(s)), {}); }; const V rom = rd(v[1]), a = rd(v[2]), b = rd(v[3]);
	auto fresh = [&] { delete T; T = new Vfile_store; q.clear(); clear(); reset(); };
	const std::string part = v[4];
	if(part == "w")
	{
		fresh(); load(a, 0); load(b, 1); if(!T->rom_loaded) { puts("no image"); _exit(1); }
		std::ofstream o(v[5], std::ios::binary); for(size_t w = 0; w < 98304; ++w) { uint32_t m = mem[w / 2] >> (w & 1 ? 32 : 0); m = (m & 0xffffff) == 0x5a5a5a ? 0 : m & 0xffffff; if(!w) m |= 0x41000000; o.write((char*)&m, 4); } o.close(); puts("image written"); _exit(!o);
	}
	if(part == "a")
	{
		fresh(); load(a, 0); chk("first file alone: not loaded, other one missing", !T->rom_loaded && T->mid_need2 && !T->mid_bad);
		double t = load(b, 1); printf("building the image: %.2f s\n", t); chk("both files: loaded", T->rom_loaded && !T->mid_need2 && !T->mid_bad); chk("same image as the reference", differ(rom) == 0);
		load(a, 0); chk("one of them again: loaded, same image", T->rom_loaded && differ(rom) == 0);
	}
	if(part == "b")
	{
		fresh(); load(b, 0); chk("second file first: not loaded, other one missing", !T->rom_loaded && T->mid_need2);
		load(b, 1); chk("the same file twice: still missing", !T->rom_loaded && T->mid_need2);
		load(a, 1); chk("other order: loaded, same image", T->rom_loaded && differ(rom) == 0);
	}
	if(part == "c")
	{
		V x = a; x[300000] ^= 1; fresh(); load(b, 1); load(x, 0); chk("one bit wrong: refused", !T->rom_loaded && T->mid_bad);
		x = V(a.begin(), a.begin() + 400000); load(x, 0); chk("cut off: refused", !T->rom_loaded && T->mid_bad);
		x = V(a.begin(), a.begin() + 250000); x.insert(x.end(), a.begin() + 250000 + 141 * 3, a.end()); load(x, 0); chk("packets missing in the middle: refused", !T->rom_loaded && T->mid_bad);
	}
	if(part == "d")
	{
		V x = {'M', 'T', 'h', 'd'}; for(int i = 0; i < 20000; ++i) x.push_back(rand() & 127); fresh(); load(x, 0); chk("another .mid file: refused", !T->rom_loaded && T->mid_bad);
		load(rom, 0); chk("boot.rom afterwards: loaded, same image", T->rom_loaded && differ(rom) == 0);
		load(a, 0); chk("then one .mid file: boot.rom stays", T->rom_loaded && T->mid_need2 && differ(rom) == 0);
		load(b, 1); chk("and the other one: loaded, same image", T->rom_loaded && !T->mid_need2 && differ(rom) == 0);
	}
	puts(bad ? "FAILED" : "all OK"); fflush(stdout); _exit(bad != 0);
}
