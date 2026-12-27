// Is "sound + controllers" the same for the OS as a sound with these values written at position = controller number?
// Runs both, compares the parameter table in DSP memory, and shows what the OS sends back after loading a sound.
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
	const int prog = atoi(v[2]), ver = atoi(v[3]);
	const auto rom = ROMLoader::findROM(v[1], DeviceModel::A); DspSingle dsp(0x40000, false, nullptr, true); auto& a = dsp.getAudio(); auto& h = dsp.getHDI08(); auto& m = dsp.getMemory();
	std::atomic<bool> done{false}; uint64_t fr = 0; std::vector<uint32_t> q, tx; size_t qi = 0; ROMFile::TPreset p{}; rom.getSingle(prog >> 7, prog & 127, p); if(ver >= 0) p[0] = ver; while(a.getAudioInputs().size() < 1024) a.getAudioInputs().push_back({});
	std::vector<int> ccs; for(int c = 5; c < 120; ++c) { if((c >= 6 && c <= 16 && c != 10) || c == 32 || c == 50 || (c >= 64 && c <= 66) || c == 92 || c == 95 || c == 96 || c == 103 || c == 104 || c == 111 || c == 112) continue; ccs.push_back(c); }
	auto newval = [&](int c) { return (p[c] + 1) & 1 ? 1 : 0; };
	auto preset = [&](const uint8_t* d) { q.push_back(0xf47555); q.push_back(0x104000); for(int i = 0; i < 86; ++i) { auto g = [&](int k) { return k < 256 ? d[k] : 0; }; q.push_back(g(3 * i) << 16 | g(3 * i + 1) << 8 | g(3 * i + 2)); } };
	std::vector<uint32_t> t0, t1, t2; std::vector<uint8_t> back(256); auto snap = [&] { std::vector<uint32_t> r; for(uint32_t i = 0; i < 0x200; ++i) r.push_back(m.get(dsp56k::MemArea_P, 0x20000 + 0x10670 - 0x2000 + i)); return r; };
	a.setCallback([&](dsp56k::Audio* au) {
		if(done) return; au->getAudioOutputs().pop_front(); au->getAudioInputs().push_back({}); ++fr;
		if(fr == 2040) { dsp.disableESSI1(); for(uint32_t c : {0x6a01, 0x7c00, 0x5e01, 0x5f00, 0x7f7f, 0x5c40, 0x5d10, 0x7a00}) { q.push_back(0xf4f472); q.push_back(c); } tx.clear(); preset(p.data()); }
		if(fr == 8000) { t0 = snap(); size_t i = 0; while(i < tx.size() && tx[i] != 0xf400f4) ++i; printf("answer: %zu words, marker at %zu\n", tx.size(), i); back.assign(p.begin(), p.begin() + 256); if(i + 86 < tx.size()) { int n = 0; for(int k = 0; k < 256; ++k) { back[k] = tx[i + 1 + k / 3] >> (16 - 8 * (k % 3)); if(back[k] != p[k]) { ++n; printf(" [%d] %d->%d", k, p[k], back[k]); } } printf("\n%d bytes differ from the sound sent\n", n); }
			}
		if(fr >= 8000 && fr < 8000 + 60 * ccs.size() && fr % 60 == 20) { const int c = ccs[(fr - 8000) / 60]; for(uint32_t b : {0xb0, c, newval(c)}) q.push_back(0x1000000 | b << 16); }
		if(fr == 16000) { t1 = snap(); for(int c : ccs) back[c] = newval(c); tx.clear(); preset(back.data()); }
		if(fr == 24000) { t2 = snap(); int d = 0, chg = 0; for(size_t i = 0; i < t1.size(); ++i) { chg += t0[i] != t1[i]; if(t1[i] != t2[i]) { ++d; printf(" %zx(%zu): cc %x preset %x\n", i, i / 2, t1[i], t2[i]); } } printf("%zu controllers sent, %d table words changed by them, %d differ between controllers and saved sound\n", ccs.size(), chg, d); done = true; }
		while(qi < q.size() && !h.dataRXFull() && h.rxData().size() < 8) { const uint32_t w = q[qi++]; const int f = w >> 24 ? 3 : 2; h.setHostFlags(f & 1, f >> 1); const uint32_t d = w & 0xffffff; h.writeRX(&d, 1); }
		while(h.hasTX()) tx.push_back(h.readTX());
	});
	auto boot = rom.bootDSP(dsp); dsp.startDSPThread(false); boot.detach(); while(!done) std::this_thread::sleep_for(std::chrono::milliseconds(20)); fflush(stdout); _exit(0);
}
