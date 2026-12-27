// What does the OS store for controller values outside of a parameter's range? Finds the parameter in DSP memory, then sends all values.
#include <cstdio>
#include <unistd.h>
#include <thread>
#include <atomic>
#include <vector>
#include "virusLib/romloader.h"
#include "virusLib/dspSingle.h"
#include "dsp56kEmu/dsp.h"
#include "dsp56kEmu/hdi08.h"
using namespace virusLib;
int main(int, char** v)
{
	const auto rom = ROMLoader::findROM(v[1], DeviceModel::A); DspSingle dsp(0x40000, false, nullptr, true); auto& a = dsp.getAudio(); auto& h = dsp.getHDI08(); auto& m = dsp.getMemory();
	std::atomic<bool> done{false}; uint64_t fr = 0; std::vector<uint32_t> q; size_t qi = 0; ROMFile::TPreset p{}; rom.getSingle(0, 0, p); while(a.getAudioInputs().size() < 1024) a.getAudioInputs().push_back({});
	const int ccs[] = {51, 28, 68, 19, 49, 53, 35, 94, 97, 20, 118, 40, 57}; size_t ci = 0; int phase = 0; std::vector<uint32_t> cand; std::vector<std::vector<uint32_t>> res;
	auto cc = [&](int n, int x) { for(uint32_t b : {0xb0, n, x}) q.push_back(0x1000000 | b << 16); };
	auto rd = [&](uint32_t i) { return i < 0x1000 ? m.get(dsp56k::MemArea_X, i) : i < 0x2000 ? m.get(dsp56k::MemArea_Y, i - 0x1000) : m.get(dsp56k::MemArea_P, 0x20000 + i - 0x2000); };
	auto val = [&](uint32_t w) { return (w & 0xffff) == 0 && w < 0x800000 ? int(w >> 16) : w < 256 ? int(w) : -1; };
	const int probe[] = {1, 0, 1, 0, 1};
	a.setCallback([&](dsp56k::Audio* au) {
		if(done) return; au->getAudioOutputs().pop_front(); au->getAudioInputs().push_back({}); ++fr;
		if(fr == 2040) { dsp.disableESSI1(); for(uint32_t c : {0x6a01, 0x7c00, 0x5e01, 0x5f00, 0x7f7f, 0x5c40, 0x5d10, 0x7a00}) { q.push_back(0xf4f472); q.push_back(c); } q.push_back(0xf47555); q.push_back(0x104000); for(int i = 0; i < 86; ++i) { auto g = [&](int k) { return k < 256 ? p[k] : 0; }; q.push_back(g(3 * i) << 16 | g(3 * i + 1) << 8 | g(3 * i + 2)); } }
		while(qi < q.size() && !h.dataRXFull() && h.rxData().size() < 8) { const uint32_t w = q[qi++]; const int f = w >> 24 ? 3 : 2; h.setHostFlags(f & 1, f >> 1); const uint32_t d = w & 0xffffff; h.writeRX(&d, 1); }
		while(h.hasTX()) h.readTX();
		if(fr < 6000 || fr % 700) return; const int n = ccs[ci];
		if(phase > 0 && phase <= 5) { std::vector<uint32_t> c2; if(phase == 1) { for(uint32_t i = 0; i < 0x22000; ++i) if(val(rd(i)) == probe[0]) cand.push_back(i); } else { for(uint32_t i : cand) if(val(rd(i)) == probe[phase - 1]) c2.push_back(i); cand = c2; } }
		if(phase > 5) { std::vector<uint32_t> r; for(uint32_t i : cand) r.push_back(rd(i)); res.push_back(r); }
		if(phase < 5) cc(n, probe[phase]); else if(phase < 5 + 128) cc(n, phase - 5);
		if(++phase == 5 + 128 + 1) { for(size_t k = 0; k < cand.size(); ++k) { printf("CC %3d %05x:", n, cand[k]); for(int x : {0, 1, 2, 3, 4, 5, 6, 7, 8, 16, 32, 64, 65, 66, 67, 100, 126, 127}) printf(" %d=%x", x, res[x][k]); puts(""); } fflush(stdout); phase = 0; cand.clear(); res.clear(); if(++ci == std::size(ccs)) done = true; }
	});
	auto boot = rom.bootDSP(dsp); dsp.startDSPThread(false); boot.detach(); while(!done) std::this_thread::sleep_for(std::chrono::milliseconds(20)); fflush(stdout); _exit(0);
}
