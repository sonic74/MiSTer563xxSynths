// Records what the wavetable view of the Microwave core listens to (rtl/mw/mw_table_view.sv), once per picture (1/60 s).
// usage: xtwave lower.bin upper.bin out single|multi|demo    32 bit words: picture record = 1, 10 levels (X $134 + 4 v, xor $800000), 20 wave addresses
// (the last one read before the result went to Y $0c + k; k = 2 * voice + oscillator); wave write record = 2, address (0 - $1ffff), value
#include <array>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <mutex>
#include <string>
#include <vector>
#include <unistd.h>
#include "xtLib/xt.h"
#include "xtLib/xtHardware.h"
#include "synthLib/midiTypes.h"
#include "dsp56kEmu/dsp.h"
namespace xt { extern int8_t g_encoders[8]; }
static uint32_t lvl[10], adr[20], last; static std::vector<uint32_t> out; static std::mutex mx;
static void mem(dsp56k::EMemArea a, dsp56k::TWord ad, bool w, dsp56k::TWord v)
{
	if(!a) return;
	if(ad >= 0x20000 && ad < 0x40000) { if(!w) last = ad - 0x20000; else { std::lock_guard<std::mutex> l(mx); out.insert(out.end(), {2, ad - 0x20000, v}); } }
	else if(w && a == 2 && ad >= 0x0c && ad < 0x20) adr[ad - 0x0c] = last;
	else if(w && a == 1 && ad >= 0x134 && ad < 0x15c && !(ad & 3)) lvl[(ad - 0x134) >> 2] = v ^ 0x800000;
}
int main(int n, char** v)
{
	auto r = [](const char* f) { std::ifstream s(f, std::ios::binary); return std::vector<uint8_t>((std::istreambuf_iterator<char>(s)), {}); };
	auto a = r(v[1]), b = r(v[2]); std::vector<uint8_t> rom; for(size_t i = 0; i < a.size(); ++i) { rom.push_back(a[i]); rom.push_back(b[i]); }
	dsp56k::g_traceHooks.onMem = mem; auto* xt = new xt::Xt(rom, "mw2"); while(!xt->isBootCompleted()) xt->process(64); FILE* f = fopen(v[3], "wb"); double t = 0, p = 0; bool rec = false; int pics = 0;
	auto run = [&](double s) { for(int k = 0; k < int(s * 40000 / 64); ++k) { xt->process(64); std::vector<uint8_t> q; xt->receiveMidi(q); t += 64 / 40000.; if(rec && t >= p) { p = t + 1 / 60.; std::lock_guard<std::mutex> l(mx); fwrite(out.data(), 4, out.size(), f); out.clear(); uint32_t x = 1; fwrite(&x, 4, 1, f); fwrite(lvl, 4, 10, f); fwrite(adr, 4, 20, f); ++pics; } } };
	auto midi = [&](int x, int y, int z) { xt->sendMidiEvent(synthLib::SMidiEvent(synthLib::MidiEventSource::Host, x, y, z)); };
	auto sysex = [&](std::vector<uint8_t> s) { synthLib::SMidiEvent e(synthLib::MidiEventSource::Host); e.sysex.assign(s.begin(), s.end()); xt->sendMidiEvent(e); run(0.05); };
	run(2.3); const char m = v[4][0]; auto& uc = xt->getHardware()->getUC(); auto btn = [&](int i, bool on) { uc.setButton((xt::ButtonType)i, on); run(0.15); };
	if(m == 'd')
	{
		btn(0, true); btn(6, true); btn(6, false); btn(0, false); run(.5); sysex({0xf0, 0x3e, 0x0e, 0, 0x17, 1, 0xf7}); run(.5); xt::g_encoders[4] = -3; run(.3);
		for(int k = 0; k < 12; ++k) { std::array<char, 80> l; xt->readLCD(l); if(std::string(l.data(), 40).find(" 003") != std::string::npos) break; xt::g_encoders[4] = 1; run(.3); }
		rec = true; run(n > 5 ? atof(v[5]) : 32);
	}
	else
	{
		rec = true; sysex({0xf0, 0x3e, 0x0e, 0, 0x17, uint8_t(m == 'm'), 0xf7}); run(.3);
		if(m == 'm') { const int pr[8] = {0, 5, 20, 40, 77, 100, 12, 60}; for(int i = 0; i < 8; ++i) for(auto q : {std::pair<int, int>{0, 0}, {1, pr[i]}, {2, i + 1}, {7, 1}}) sysex({0xf0, 0x3e, 0x0e, 0, 0x21, (uint8_t)i, (uint8_t)q.first, (uint8_t)q.second, 0xf7});
			for(int i : {0, 2, 5}) { midi(0x90 | i, 48 + 7 * i, 100); run(1); } for(int i : {0, 2, 5}) midi(0x80 | i, 48 + 7 * i, 0); run(1); }
		else for(int q : {3, 5, 20, 41}) { midi(0xc0, q, 0); run(.4); midi(0x90, 48, 100); run(.5); midi(0x90, 64, 100); run(1); midi(0x80, 48, 0); midi(0x80, 64, 0); run(.4); }
	}
	fclose(f); printf("RES %d pictures\n", pics); fflush(stdout); _exit(0);
}
