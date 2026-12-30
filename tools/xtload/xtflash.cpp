// What does the Microwave firmware write into its flash? usage: xtflash lower.bin upper.bin image_out.bin [image_in.bin] [stores]
// Stores a sound by SysEx and with the panel buttons, then <stores> more sounds; lists programmed words and erased 32 KB sectors after
// each step and which 512 byte blocks changed. image_in: start with this flash content (to check that the sounds are still there).
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>
#include <map>
#include <set>
#include <fstream>
#include <array>
#include <unistd.h>
#include "xtLib/xt.h"
#include "xtLib/xtHardware.h"
#include "synthLib/midiTypes.h"
#include "mc68k/mc68k.h"
#include "mc68k/cpuState.h"
static m68ki_cpu_core* g_core;
struct W { uint32_t a, v, pc, size; };
static std::vector<W> g_w; static uint64_t g_n = 0;
static void onAccess(uint32_t a, uint32_t size, bool w, uint32_t v, bool)
{
	a &= 0x1fffff; if(!w || a < 0x100000 || a >= 0x140000) return;
	++g_n; g_w.push_back({a, v, g_core ? m68k_get_reg(g_core, M68K_REG_PPC) : 0, size});
}
int main(int n, char** v)
{
	auto rd = [](const char* f) { std::ifstream s(f, std::ios::binary); return std::vector<uint8_t>((std::istreambuf_iterator<char>(s)), {}); };
	auto a = rd(v[1]), b = rd(v[2]); std::vector<uint8_t> rom; for(size_t i = 0; i < a.size(); ++i) { rom.push_back(a[i]); rom.push_back(b[i]); }
	if(n > 4 && strcmp(v[4], "-")) rom = rd(v[4]);
	const int stores = n > 5 ? atoi(v[5]) : 0;
	mc68k::g_accessHook = onAccess;
	auto* xt = new xt::Xt(rom, "mw2"); auto& uc = xt->getHardware()->getUC(); g_core = uc.getCpuState();
	std::vector<uint8_t> prev = rom, mo;
	auto flash = [&] { auto& r = uc.getRomRuntimeData(); return std::vector<uint8_t>(r.begin(), r.end()); };
	auto run = [&](double s) { for(int k = 0; k < int(s * 40000 / 64); ++k) { xt->process(64); std::vector<uint8_t> r; xt->receiveMidi(r); mo.insert(mo.end(), r.begin(), r.end()); } };
	auto midi = [&](int x, int y, int z) { xt->sendMidiEvent(synthLib::SMidiEvent(synthLib::MidiEventSource::Host, x, y, z)); run(0.3); };
	auto sysex = [&](std::vector<uint8_t> s, double t = 1) { synthLib::SMidiEvent e(synthLib::MidiEventSource::Host); e.sysex.assign(s.begin(), s.end()); xt->sendMidiEvent(e); run(t); };
	auto lcd = [&](const std::string& t) { std::array<char, 80> l; xt->readLCD(l); printf("%-34s |%.40s|\n%-34s |%.40s|\n", t.c_str(), l.data(), "", l.data() + 40); };
	auto report = [&](const std::string& t, bool show = true)
	{
		if(show) lcd(t);
		int prog = 0; std::map<uint32_t, int> er; std::set<uint32_t> pcs; uint32_t lo = ~0u, hi = 0; bool isProg = false;
		for(auto& w : g_w) { pcs.insert(w.pc); if(isProg) { ++prog; lo = std::min(lo, w.a); hi = std::max(hi, w.a); isProg = false; } else if(w.v == 0xa0a0) isProg = true; else if(w.v == 0x3030) ++er[w.a]; }
		auto f = flash(); std::set<uint32_t> bl; for(size_t i = 0; i < f.size(); ++i) if(f[i] != prev[i]) bl.insert(i / 512); prev = f;
		if(show || !er.empty()) { printf("   %s: %zu flash writes, %d words programmed", show ? "" : t.c_str(), g_w.size(), prog); if(prog) printf(" (%06x-%06x)", lo, hi); for(auto& e : er) printf(", erase %06x x%d", e.first, e.second); printf(", %zu blocks of 512 bytes changed:", bl.size());
			int k = 0; for(auto x : bl) if(k++ < 12) printf(" %x", 0x100000 + x * 512); printf("; pc"); k = 0; for(auto p : pcs) if(k++ < 14) printf(" %x", p); printf("\n"); }
		g_w.clear(); fflush(stdout);
	};
	while(!xt->isBootCompleted()) xt->process(64);
	run(3); report("boot");
	sysex({0xf0, 0x3e, 0x0e, 0x00, 0x17, 0x00, 0xf7}); report("single mode");
	auto edit = [&] { mo.clear(); sysex({0xf0, 0x3e, 0x0e, 0x00, 0x00, 0x20, 0x00, 0xf7}, 0.7); size_t f0 = 0; while(f0 < mo.size() && mo[f0] != 0xf0) ++f0; return std::vector<uint8_t>(mo.begin() + f0, mo.end()); };
	if(n > 4 && strcmp(v[4], "-")) { for(int p : {5, 6, 7}) { midi(0xc0, p, 0); run(0.5); auto e = edit(); lcd("sound " + std::to_string(p + 1)); if(e.size() > 170) printf("   cutoff %d, name %.16s\n", e[7 + 62], e.data() + 153); } report("reading"); _exit(0); }
	midi(0xc0, 5, 0); run(0.5); report("program 6");
	midi(0xb0, 50, 99); report("controller 50 = 99");
	auto d = edit(); printf("edit buffer dump: %zu bytes, cutoff %d, name %.16s\n", d.size(), d[7 + 62], d.data() + 153);
	auto store = [&](std::vector<uint8_t> x, int bank, int prog, const char* name, double t) { x[5] = bank; x[6] = prog; memcpy(&x[153], name, 16); int c = 0; for(int i = 7; i < 263; ++i) c += x[i]; x[263] = c & 0x7f; x.resize(265); x[264] = 0xf7; sysex(x, t); };
	if(d.size() == 265) { store(d, 0, 6, "SysEx store     ", 3); report("SysEx dump to A007"); }
	midi(0xc0, 6, 0); run(0.5); report("program 7");
	auto press = [&](xt::ButtonType t) { uc.setButton(t, true); run(0.1); uc.setButton(t, false); run(0.5); };
	midi(0xb0, 50, 42); press(xt::ButtonType::Store); report("button Store"); press(xt::ButtonType::Store); run(2); report("button Store again");
	run(5); report("5 s later");
	for(int i = 0; i < stores; ++i) { char nm[17]; snprintf(nm, 17, "Many %03d        ", i); auto x = d; x[7 + 62] = i & 127; for(int k = 1; k < 100; k += 7) x[7 + k] = (x[7 + k] ^ (i & 1)); store(x, i & 1, 8 + (i % 100), nm, 0.6); report("store " + std::to_string(i), i < 2 || i == stores - 1); }
	{ auto f = flash(); std::ofstream o(v[3], std::ios::binary); o.write((char*)f.data(), f.size()); }
	int sect[8] = {}; auto f = flash(); for(size_t i = 0; i < f.size(); ++i) if(f[i] != rom[i]) ++sect[i >> 15]; printf("bytes changed per 32 KB sector:"); for(int x : sect) printf(" %d", x); printf("\n");
	fflush(stdout); _exit(0);
}
