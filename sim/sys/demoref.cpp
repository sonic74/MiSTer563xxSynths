// The demo song of the Virus A (behind the ROM sounds in the second OS file) on gearmulator's DSP, words as rtl/virus_host.sv sends them.
// usage: demoref 1.mid song.bin out.wav seconds [start mode 0-2, -1 = not sent] [stop after seconds, then single mode, program 0 and a note]
// song.bin: from the byte $F0 of the first packet on. A note is played before the song and after it. DUMPW=file: words sent, with the audio frame.
#include <cstdio>
#include <cmath>
#include <unistd.h>
#include <thread>
#include <atomic>
#include <vector>
#include "virusLib/romloader.h"
#include "virusLib/dspSingle.h"
#include "synthLib/wavWriter.h"
#include "dsp56kEmu/dsp.h"
#include "dsp56kEmu/hdi08.h"
#include "../../tools/vatrace/filter_log.h"
using namespace virusLib;
// CF=file: filters and notes of the voices, see filter_log.h
static FilterLog g_f; static dsp56k::DSP* g_dsp = nullptr;
int main(int n, char** v)
{
	const auto rom = ROMLoader::findROM(v[1], DeviceModel::A); DspSingle dsp(0x40000, false, nullptr, true); auto& a = dsp.getAudio(); auto& h = dsp.getHDI08();
	std::vector<uint8_t> s(65536); FILE* f = fopen(v[2], "rb"); s.resize(fread(s.data(), 1, s.size(), f)); fclose(f);
	const uint64_t len = uint64_t(atof(v[4]) * 46875); const int mode = n > 5 ? atoi(v[5]) : -1; const uint64_t stop = n > 6 ? uint64_t(atof(v[6]) * 46875) : ~0ull, start = getenv("START") ? atoll(getenv("START")) : 60000;   // START: song at this frame, no note before it
	if(getenv("CF")) { g_f.f = fopen(getenv("CF"), "wb"); g_dsp = &dsp.getDSP(); dsp56k::g_traceHooks.onMem = [](dsp56k::EMemArea ar, dsp56k::TWord ad, bool w, dsp56k::TWord x) { g_f.mem(g_dsp, ar, ad, w, x); }; }
	std::atomic<bool> done{false}; uint64_t fr = 0; std::vector<uint32_t> q; size_t qi = 0, pos = 0; double due = start + 9 * 4630e-6 * 46875; bool end = false, stopped = false; uint64_t endAt = 0; std::vector<float> wav; size_t maxq = 0;
	FILE* dw = getenv("DUMPW") ? fopen(getenv("DUMPW"), "w") : nullptr;
	ROMFile::TPreset p{}; rom.getSingle(0, 0, p); while(a.getAudioInputs().size() < 1024) a.getAudioInputs().push_back({});
	auto preset = [&] { q.push_back(0xf47555); q.push_back(0x104000); for(int i = 0; i < 86; ++i) { auto g = [&](int k) { return k < 256 ? p[k] : 0; }; q.push_back(g(3 * i) << 16 | g(3 * i + 1) << 8 | g(3 * i + 2)); } };
	auto ctl = [&](uint32_t c) { q.push_back(0xf4f472); q.push_back(c); };
	auto midi = [&](std::initializer_list<int> m) { for(uint32_t b : m) q.push_back(0x1000000 | b << 16); };
	a.setCallback([&](dsp56k::Audio* au) {
		if(done) return; const auto o = au->getAudioOutputs().pop_front(); au->getAudioInputs().push_back({}); ++fr; g_f.pos = uint32_t(fr);
		for(int c = 0; c < 2; ++c) wav.push_back(float(int32_t(uint32_t(o[c][0]) << 8) >> 8) / 8388608.f);
		if(fr == 2040) { dsp.disableESSI1(); for(uint32_t c : {0x6a01, 0x7c00, 0x5e01, 0x5f00, 0x7f7f, 0x5c40, 0x5d10, 0x7a00}) ctl(c); preset(); }
		if(!getenv("START")) { if(fr == 10240) midi({0x90, 60, 100}); if(fr == 30720) midi({0x80, 60, 0}); }
		if(fr == start && mode >= 0) ctl(0x7a00 | mode);
		while(!end && fr >= start && fr >= due)
		{
			const uint8_t b = s[pos]; size_t e = pos;
			if(b == 0xfc || fr - start >= stop) { end = true; endAt = fr; printf("song ends at %.3f s\n", (fr - start) / 46875.); break; }
			if(b == 0xf0) { while(s[e] != 0xf7) ++e; ++e; for(size_t i = pos; i < e; i += 3) q.push_back(s[i] << 16 | (i + 1 < e ? s[i + 1] : 0) << 8 | (i + 2 < e ? s[i + 2] : 0)); }
			else { e = pos + (b == 0xfe ? 1 : (b & 0xf0) == 0xd0 ? 2 : 3); if(b < 0xf0) for(size_t i = pos; i < e; ++i) q.push_back(0x1000000 | s[i] << 16); else if(b == 0xfe) midi({0xfe}); }
			due += s[e] * 4630e-6 * 46875; pos = e + 1;
		}
		if(end && !stopped && fr == endAt + 10) { for(int c = 0; c < 16; ++c) midi({0xb0 | c, 123, 0}); }
		if(end && !stopped && fr == endAt + 4000) { stopped = true; ctl(0x7a00); preset(); }
		if(stopped) { const uint64_t t = (endAt + 4000 + 511) / 512 * 512 + 60 * 512; if(fr == t) { printf("note after the song at frame %llu\n", (unsigned long long)fr); midi({0x90, 60, 100}); } if(fr == t + 20480) midi({0x80, 60, 0}); }
		if(fr % 12000 == 0 && qi == q.size()) midi({0xfe});
		maxq = std::max(maxq, q.size() - qi);
		while(qi < q.size() && !h.dataRXFull() && h.rxData().size() < 8) { const uint32_t w = q[qi++]; const int fl = w >> 24 ? 3 : 2; h.setHostFlags(fl & 1, fl >> 1); const uint32_t d = w & 0xffffff; h.writeRX(&d, 1); if(dw && fr >= start) fprintf(dw, "%llu %d %06x\n", (unsigned long long)fr, fl, d); }
		while(h.hasTX()) h.readTX();
		if(fr >= len) done = true;
	});
	auto boot = rom.bootDSP(dsp); dsp.startDSPThread(false); boot.detach(); while(!done) std::this_thread::sleep_for(std::chrono::milliseconds(20));
	if(dw) fclose(dw); if(g_f.f) fclose(g_f.f); printf("longest queue %zu words\n", maxq); synthLib::WavWriter w; w.write(v[3], 32, true, 2, 46875, wav); fflush(stdout); _exit(0);
}
