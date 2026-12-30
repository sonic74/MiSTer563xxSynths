// Words for the DSP with the audio frame at which they are sent ("frame flags word", as sim/core/coretb writes them with WLOG=file) on gearmulator's DSP.
// usage: replay 1.mid words.txt out.wav seconds [frames to add]     like the host, it waits for the answer before the next preset; prints the presets sent and the DSP's answers ($F400F4)
#include <cstdio>
#include <unistd.h>
#include <thread>
#include <atomic>
#include <vector>
#include "virusLib/romloader.h"
#include "virusLib/dspSingle.h"
#include "synthLib/wavWriter.h"
#include "dsp56kEmu/dsp.h"
#include "dsp56kEmu/hdi08.h"
using namespace virusLib;
int main(int n, char** v)
{
	const auto rom = ROMLoader::findROM(v[1], DeviceModel::A); DspSingle dsp(0x40000, false, nullptr, true); auto& a = dsp.getAudio(); auto& h = dsp.getHDI08();
	struct W { long long t; int f; uint32_t d; }; std::vector<W> q; { FILE* f = fopen(v[2], "r"); W w; while(fscanf(f, "%lld %d %x", &w.t, &w.f, &w.d) == 3) { if(n > 5) w.t += atoi(v[5]); q.push_back(w); } fclose(f); }
	const uint64_t len = uint64_t(atof(v[4]) * 46875); std::atomic<bool> done{false}; long long fr = 0; size_t qi = 0; std::vector<float> wav; uint32_t last = 0; int left = 0; bool wait = false; uint32_t kindw = 0;
	while(a.getAudioInputs().size() < 1024) a.getAudioInputs().push_back({});
	a.setCallback([&](dsp56k::Audio* au) {
		if(done) return; const auto o = au->getAudioOutputs().pop_front(); au->getAudioInputs().push_back({}); ++fr;
		for(int c = 0; c < 2; ++c) wav.push_back(float(int32_t(uint32_t(o[c][0]) << 8) >> 8) / 8388608.f);
		if(fr == 2040) dsp.disableESSI1();
		while(qi < q.size() && fr >= q[qi].t && !h.dataRXFull() && h.rxData().size() < 8) { if(wait && q[qi].d == 0xf47555) break; const auto& w = q[qi++]; if(kindw && kindw-- == 86) wait = (w.d >> 16) < 6; h.setHostFlags(w.f & 1, w.f >> 1); h.writeRX(&w.d, 1); if(last == 0xf47555) kindw = 86; if(last == 0xf47555) printf("%lld: preset %06x\n", fr, w.d); last = w.d; }
		while(h.hasTX()) { const uint32_t t = h.readTX(); if(left) { if(!--left) { wait = false; } if(!left) printf("%lld: answer complete\n", fr); } else if(t == 0xf400f4) left = 86; }
		if(fr >= (long long)len) done = true;
	});
	auto boot = rom.bootDSP(dsp); dsp.startDSPThread(false); boot.detach(); while(!done) std::this_thread::sleep_for(std::chrono::milliseconds(20));
	synthLib::WavWriter w; w.write(v[3], 32, true, 2, 46875, wav); fflush(stdout); _exit(0);
}
