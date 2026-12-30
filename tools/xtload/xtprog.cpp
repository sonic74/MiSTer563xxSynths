// What do bank select and program change do on the Microwave XT firmware? Prints the LCD after each step. usage: xtprog lower.bin upper.bin
#include <cstdio>
#include <vector>
#include <fstream>
#include <array>
#include <cmath>
#include <unistd.h>
#include "xtLib/xt.h"
#include "synthLib/midiTypes.h"
#include "dsp56kEmu/dsp.h"
#include <atomic>
static std::atomic<int> g_pokes{0};
static void onInt(dsp56k::DSP*, dsp56k::TWord v) { if(v == 0x94) ++g_pokes; }
int main(int n, char** v)
{
	auto rd = [](const char* f) { std::ifstream s(f, std::ios::binary); return std::vector<uint8_t>((std::istreambuf_iterator<char>(s)), {}); };
	auto a = rd(v[1]), b = rd(v[2]); std::vector<uint8_t> rom; for(size_t i = 0; i < a.size(); ++i) { rom.push_back(a[i]); rom.push_back(b[i]); }
	dsp56k::g_traceHooks.onInterrupt = onInt;
	auto* xt = new xt::Xt(rom, "mw2");
	while(!xt->isBootCompleted()) xt->process(64);
	std::vector<uint8_t> mo;
	auto run = [&](double s) { for(int k = 0; k < int(s * 40000 / 64); ++k) { xt->process(64); std::vector<uint8_t> r; xt->receiveMidi(r); mo.insert(mo.end(), r.begin(), r.end()); } };
	auto midi = [&](int x, int y, int z) { xt->sendMidiEvent(synthLib::SMidiEvent(synthLib::MidiEventSource::Host, x, y, z)); run(0.3); };
	auto sysex = [&](std::vector<uint8_t> s) { synthLib::SMidiEvent e(synthLib::MidiEventSource::Host); e.sysex.assign(s.begin(), s.end()); xt->sendMidiEvent(e); run(1); };
	auto lcd = [&](const char* t) { std::array<char, 80> l; xt->readLCD(l); printf("%-22s |%.40s|\n%-22s |%.40s|\n", t, l.data(), "", l.data() + 40); fflush(stdout); };
	run(3); lcd("boot");
	{ std::vector<uint8_t> r; xt->receiveMidi(r); sysex({0xf0, 0x3e, 0x0e, 0x00, 0x04, 0xf7}); run(0.5); r.clear(); xt->receiveMidi(r); printf("global dump:"); for(auto c : r) printf(" %02x", c); puts(""); }
	midi(0xc0, 5, 0); lcd("multi: PC 5 ch1");
	sysex({0xf0, 0x3e, 0x0e, 0x00, 0x17, 0x00, 0xf7}); lcd("single mode");
	midi(0xc0, 5, 0); lcd("PC 5");
	midi(0xb0, 32, 1); midi(0xc0, 5, 0); lcd("CC32=1 PC 5");
	midi(0xb0, 32, 0); midi(0xc0, 5, 0); lcd("CC32=0 PC 5");
	midi(0xb0, 0, 1); midi(0xc0, 6, 0); lcd("CC0=1 PC 6");
	midi(0xc0, 127, 0); lcd("PC 127");
	auto rms = [&](const char* t) { double e = 0; int n = 0; for(int k = 0; k < 125; ++k) { xt->process(64); auto& o = xt->getAudioOutputs(); for(int i = 0; i < 64; ++i) { const double f = (int32_t(o[0][i] << 8) >> 8) / 8388608.0; e += f * f; ++n; } } printf("%-24s rms %.4f, DSP pokes %d\n", t, sqrt(e / n), g_pokes.exchange(0)); fflush(stdout); };
	midi(0xc0, 5, 0); xt->sendMidiEvent(synthLib::SMidiEvent(synthLib::MidiEventSource::Host, 0x90, 48, 110)); run(0.3); rms("note");
	midi(0xb0, 50, 0); rms("CC 50 = 0 (cutoff)"); midi(0xb0, 50, 127); rms("CC 50 = 127");
	midi(0xb0, 57, 10); rms("CC 57 = 10 (volume)"); midi(0xb0, 57, 120); rms("CC 57 = 120");
	sysex({0xf0, 0x3e, 0x0e, 0x00, 0x24, 27, 3, 0xf7}); rms("receive = 3");
	midi(0xb0, 57, 10); rms("CC 57 = 10 (volume)"); midi(0xb0, 57, 120); rms("CC 57 = 120");
	midi(0xb0, 50, 10); lcd("CC 50 = 10");
	auto dump = [&](const char* t) { mo.clear(); sysex({0xf0, 0x3e, 0x0e, 0x00, 0x00, 0x20, 0x00, 0xf7}); run(0.5); size_t f0 = 0; while(f0 < mo.size() && mo[f0] != 0xf0) ++f0; std::vector<uint8_t> r(mo.begin() + f0, mo.end());
		printf("%s: %zu bytes, cutoff(62) %d reso(63) %d type(64) %d wave(25) %d o1oct(1) %d, head %02x %02x %02x %02x %02x %02x %02x\n", t, r.size(), r.size() > 80 ? r[7 + 62] : -1, r.size() > 80 ? r[7 + 63] : -1, r.size() > 80 ? r[7 + 64] : -1, r.size() > 80 ? r[7 + 25] : -1, r.size() > 80 ? r[7 + 1] : -1, r[0], r[1], r[2], r[3], r[4], r[5], r[6]); fflush(stdout); };
	dump("after CC 50 = 10"); midi(0xb0, 50, 99); midi(0xb0, 56, 33); midi(0xb0, 70, 20); dump("after CC 50 = 99, 56 = 33, 70 = 20");
	midi(0xb0, 70, 20); lcd("CC 70 = 20");
	midi(0xb0, 54, 3); lcd("CC 54 = 3");
	fflush(stdout); _exit(0);
}
