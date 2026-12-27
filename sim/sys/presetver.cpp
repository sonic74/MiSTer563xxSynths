// How does the Virus A OS take sounds of other models? Sends one factory single with different version bytes / random newer
// parameters to the emulated DSP, reports the confirmation, what it changed, and the level of a test note.
#include <cstdio>
#include <unistd.h>
#include <thread>
#include <atomic>
#include <cmath>
#include <vector>
#include "virusLib/romloader.h"
#include "virusLib/dspSingle.h"
#include "dsp56kEmu/dsp.h"
#include "dsp56kEmu/hdi08.h"
using namespace virusLib;
int main(int, char** v)
{
	const auto rom = ROMLoader::findROM(v[1], DeviceModel::A); DspSingle dsp(0x40000, false, nullptr, true);
	auto& a = dsp.getAudio(); auto& h = dsp.getHDI08(); std::atomic<uint64_t> fr{0}; std::vector<uint32_t> q; size_t qi = 0; std::atomic<bool> done{false};
	ROMFile::TPreset base{}; rom.getSingle(0, 3, base); while(a.getAudioInputs().size() < 1024) a.getAudioInputs().push_back({});
	struct T { const char* n; int ver; bool junk; }; const T tests[] = {{"2 normal", 2, false}, {"7 with volume 0", 7, true}, {"7 normal", 7, false}, {"6 with volume 0", 6, true}, {"6 normal", 6, false}, {"8 with volume 0", 8, true}, {"8 normal", 8, false}, {"12 with volume 0", 12, true}, {"2 normal again", 2, false}};
	int t = -1; uint64_t t0 = 3000; ROMFile::TPreset cur{}; std::vector<uint8_t> back; int left = 0; double e = 0;
	auto cmd = [&](uint32_t f, uint32_t w) { h.setHostFlags(f & 1, f >> 1 & 1); h.writeRX(&w, 1); };
	auto pack = [&](const ROMFile::TPreset& p) { for(int i = 0; i < 86; ++i) { auto g = [&](int k) { return k < 256 ? p[k] : 0; }; q.push_back(g(3 * i) << 16 | g(3 * i + 1) << 8 | g(3 * i + 2)); } };
	a.setCallback([&](dsp56k::Audio* au) {
		if(done) return; const auto f = au->getAudioOutputs().pop_front(); au->getAudioInputs().push_back({}); const uint64_t n = ++fr; const double s = int32_t(uint32_t(f[0][0]) << 8) / 2147483648.0; e += s * s;
		if(n == 2040) { dsp.disableESSI1(); for(uint32_t c : {0x6a01, 0x7c00, 0x5e01, 0x5f00, 0x7f7f, 0x5c40, 0x5d10, 0x7a00}) { q.push_back(0xf4f472); q.push_back(c); } }
		while(qi < q.size() && !h.dataRXFull() && h.rxData().size() < 8) { const uint32_t w = q[qi++]; cmd(w >> 24 ? 3 : 2, w & 0xffffff); }
		while(h.hasTX()) { const auto w = h.readTX(); if(left) { back.push_back(w >> 16); back.push_back(w >> 8); back.push_back(w); --left; } else if(w == 0xf400f4) { left = 86; back.clear(); } }
		if(n < t0) return; const uint64_t r = (n - t0) % 30000;
		if(r == 0)
		{
			if(t >= 0) { int d = 0; for(int i = 0; i < 256 && back.size() >= 256; ++i) if(back[i] != cur[i]) { if(d++ < 8) printf(" [%d] %d->%d", i, cur[i], back[i]); } printf("  (%d bytes changed by the OS)\n", d); }
			if(++t >= int(std::size(tests))) { done = true; return; }
			cur = base; cur[0] = tests[t].ver; if(tests[t].junk) cur[91] = 0;
			back.clear(); q.push_back(0xf47555); q.push_back(0x104000); pack(cur);
		}
		if(r == 6000) printf("version %-28s confirmed: %s", tests[t].n, back.size() >= 256 ? "yes" : "NO");
		if(r == 6000) for(uint32_t b : {0x90, 60, 100}) q.push_back(0x1000000 | b << 16);
		if(r == 8000) e = 0; if(r == 18000) { printf("  note level %.4f", std::sqrt(e / 10000)); for(uint32_t b : {0x80, 60, 0}) q.push_back(0x1000000 | b << 16); }
	});
	auto boot = rom.bootDSP(dsp); dsp.startDSPThread(false); boot.detach(); while(!done) std::this_thread::sleep_for(std::chrono::milliseconds(20)); fflush(stdout); _exit(0);
}
