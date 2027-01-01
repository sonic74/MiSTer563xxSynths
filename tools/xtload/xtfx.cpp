// effects memory traffic per sample with notes / long delays / demo song, and wave banks used. usage: xtfx lower upper single|multi|demo
#include <array>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <string>
#include <vector>
#include <algorithm>
#include <unistd.h>
#include "xtLib/xt.h"
#include "xtLib/xtHardware.h"
#include "synthLib/midiTypes.h"
#include "dsp56kEmu/dsp.h"
namespace xt { extern int8_t g_encoders[8]; }
static uint64_t smp, fr, fw, jump, xyr; static uint32_t mr, mw, cr, cw, bw[8], br[8], lo = ~0u, hi; static std::vector<uint32_t> last, now;
static uint32_t lines[64]; static int nl; static uint64_t miss[4];   // direct mapped read buffers of 16/32/64/128 lines of 8 words
static std::vector<uint32_t> tg[4] = {std::vector<uint32_t>(16, ~0u), std::vector<uint32_t>(32, ~0u), std::vector<uint32_t>(64, ~0u), std::vector<uint32_t>(128, ~0u)};
static void ex(dsp56k::DSP*, dsp56k::TWord p) { if(p == 0x100) { ++smp; mr = std::max(mr, cr); mw = std::max(mw, cw); cr = cw = 0; last.swap(now); now.clear(); } }
static void mem(dsp56k::EMemArea a, dsp56k::TWord ad, bool w, dsp56k::TWord)
{
	if(!a) return;
	if(ad >= 0x80000 && ad < 0xa0000)
	{
		lo = std::min(lo, ad); hi = std::max(hi, ad);
		for(int i = 0; i < 4; ++i) { const uint32_t l = ad >> 3, k = l & ((16 << i) - 1); if(tg[i][k] != l) { if(!w) ++miss[i]; if(!w) tg[i][k] = l; } }
		if(w) { ++fw; ++cw; } else { ++fr; ++cr; bool s = false; for(auto x : last) s |= x - ad + 1 < 3; jump += !s; now.push_back(ad); }
	}
	else if(ad >= 0x20000 && ad < 0x40000) { const int b = (ad - 0x20000) >> 14; if(w) ++bw[b]; else ++br[b]; }
}
int main(int n, char** v)
{
	setvbuf(stdout, nullptr, _IOLBF, 0);
	auto r = [](const char* f) { std::ifstream s(f, std::ios::binary); return std::vector<uint8_t>((std::istreambuf_iterator<char>(s)), {}); };
	auto a = r(v[1]), b = r(v[2]); std::vector<uint8_t> rom; for(size_t i = 0; i < a.size(); ++i) { rom.push_back(a[i]); rom.push_back(b[i]); }
	auto* xt = new xt::Xt(rom, "mw2"); auto& uc = xt->getHardware()->getUC(); while(!xt->isBootCompleted()) xt->process(64);
	auto run = [&](double s) { for(int k = 0; k < int(s * 40000 / 64); ++k) { xt->process(64); std::vector<uint8_t> q; xt->receiveMidi(q); } };
	auto sysex = [&](std::vector<uint8_t> s) { synthLib::SMidiEvent e(synthLib::MidiEventSource::Host); e.sysex.assign(s.begin(), s.end()); xt->sendMidiEvent(e); run(0.03); };
	auto midi = [&](int x, int y, int z) { xt->sendMidiEvent(synthLib::SMidiEvent(synthLib::MidiEventSource::Host, x, y, z)); };
	auto rep = [&](const char* t, double s) { smp = fr = fw = jump = 0; mr = mw = 0; lo = ~0u; hi = 0; for(auto& m : miss) m = 0; for(int i = 0; i < 8; ++i) bw[i] = br[i] = 0; run(s);
		printf("RES %-16s reads %.1f max %u, writes %.1f max %u, jumps %.4f, misses/sample 16/32/64/128 lines %.3f %.3f %.3f %.3f, %x-%x | bank w", t, double(fr) / smp, mr, double(fw) / smp, mw, double(jump) / smp, double(miss[0]) / smp, double(miss[1]) / smp, double(miss[2]) / smp, double(miss[3]) / smp, lo, hi);
		for(int i = 0; i < 8; ++i) printf(" %u", bw[i]); printf(" r"); for(int i = 0; i < 8; ++i) printf(" %u", br[i]); puts(""); };
	run(2.3); const bool demo = v[3][0] == 'd', multi = v[3][0] == 'm';
	dsp56k::g_traceHooks.onExec = ex; dsp56k::g_traceHooks.onMem = mem;
	if(demo)
	{
		auto btn = [&](int i, bool on) { uc.setButton((xt::ButtonType)i, on); run(0.15); };
		btn(0, true); btn(6, true); btn(6, false); btn(0, false); run(.3); sysex({0xf0, 0x3e, 0x0e, 0, 0x17, 1, 0xf7}); run(.4);
		xt::g_encoders[4] = -3; rep("dial -3", .3); xt::g_encoders[4] = 3; rep("dial +3", .3); for(int k = 0; k < 12; ++k) rep("demo song", .5);
	}
	else
	{
		sysex({0xf0, 0x3e, 0x0e, 0, 0x17, uint8_t(multi), 0xf7}); run(.3); const int P = multi ? 8 : 1;
		if(multi) for(int i = 0; i < 8; ++i) sysex({0xf0, 0x3e, 0x0e, 0, 0x21, uint8_t(i), 2, uint8_t(i + 1), 0xf7});
		for(int k = 0; k < 8; ++k) midi(0x90 | (multi ? k : 0), 40 + 5 * k, 100);
		for(int f : {1, 2, 3, 4, 5, 6, 7, 32, 33, 34}) { for(int p = 0; p < P; ++p) sysex({0xf0, 0x3e, 0x0e, 0, 0x20, uint8_t(p), 0, 76, uint8_t(f), 0xf7});
			for(int i : {77, 78, 79, 80, 81, 82, 83, 84, 85, 86}) if(!multi || i == 81) for(int p = 0; p < P; ++p) sysex({0xf0, 0x3e, 0x0e, 0, 0x20, uint8_t(p), 0, uint8_t(i), 127, 0xf7});
			char t[20]; sprintf(t, "%s fx %d", v[3], f); rep(t, .12); }
	}
	_exit(0);
}
