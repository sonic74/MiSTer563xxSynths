// The firmware's demo song: which buttons start it? usage: xtdemo lower.bin upper.bin [seconds] [out.wav] [button to stop, -1 = none] [dial movements]
// Encoder movements need the hook g_encoders in xtPic.cpp (patches/gearmulator.patch).
// Without seconds: tries every pair of buttons (first one held), prints the display; with seconds: starts the demo and records it.
#include <array>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <string>
#include <vector>
#include <unistd.h>
#include <sys/wait.h>
#include "xtLib/xt.h"
#include "xtLib/xtHardware.h"
#include "synthLib/midiTypes.h"
typedef std::vector<uint8_t> V;
namespace xt { extern int8_t g_encoders[8]; }
int main(int n, char** v)
{
	auto rd = [](const char* f) { std::ifstream s(f, std::ios::binary); return V((std::istreambuf_iterator<char>(s)), {}); };
	auto a = rd(v[1]), b = rd(v[2]); V rom; for(size_t i = 0; i < a.size(); ++i) { rom.push_back(a[i]); rom.push_back(b[i]); }
	const char* nm[] = {"Play", "Store", "Recall", "Compare", "Undo", "Utility", "Power"};
	if(n > 3)
	{
		auto* xt = new xt::Xt(rom, "mw2"); auto& uc = xt->getHardware()->getUC(); std::vector<int16_t> wav; double t = 0; std::string last;
		auto show = [&](const char* w, bool always) { std::array<char, 80> l; xt->readLCD(l); for(auto& c : l) if(c < 32 || c > 126) c = '.'; std::string s(l.data(), 40), u(l.data() + 40, 40); if(s + u != last || always) { printf("RESULT %7.2f %-14s |%s|%s|\n", t, w, s.c_str(), u.c_str()); fflush(stdout); } last = s + u; };
		auto run = [&](double s) { for(int k = 0; k < int(s * 40000 / 64); ++k) { xt->process(64); V r; xt->receiveMidi(r); t += 64 / 40000.; auto& o = xt->getAudioOutputs(); for(int i = 0; i < 64; ++i) for(int c = 0; c < 2; ++c) wav.push_back(int16_t(std::max(-8388608, std::min(8388607, int(int32_t(o[c][i] << 8) >> 8))) >> 8)); if(k % 60 == 59) show("", false); } };
		auto btn = [&](int i, bool on) { uc.setButton((xt::ButtonType)i, on); run(0.15); };
		while(!xt->isBootCompleted()) xt->process(64);
		run(2.5); show("boot", true); auto before = uc.getRomRuntimeData();
		btn(0, true); btn(6, true); btn(6, false); btn(0, false); run(0.5); show("Play + Power", true);
		auto mode = [&](int m) { synthLib::SMidiEvent e(synthLib::MidiEventSource::Host); for(int x : {0xf0, 0x3e, 0x0e, 0x00, 0x17, m, 0xf7}) e.sysex.push_back(x); xt->sendMidiEvent(e); run(0.5); };
		auto dial = [&](int d) { xt::g_encoders[4] = d; run(0.3); };                    // encoder 4 = the big dial
		mode(1); show("multi mode", true); for(const char* d = n > 6 ? v[6] : "-3 3"; *d; ) { char* e; const int m = strtol(d, &e, 10); if(e == d) break; dial(m); show(("dial " + std::to_string(m)).c_str(), true); d = e; }
		run(atof(v[3]));
		if(n > 5)                                                                        // stop with this button, leave the demo mode, back to single mode, program 6
		{
			const int b = atoi(v[5]); if(b >= 0) { btn(b, true); btn(b, false); run(0.3); show("stop button", true); }
			btn(0, true); btn(6, true); btn(6, false); btn(0, false); run(0.3); show("Play + Power", true); mode(0); show("single mode", true);
			xt->sendMidiEvent(synthLib::SMidiEvent(synthLib::MidiEventSource::Host, 0xb0, 32, 0)); xt->sendMidiEvent(synthLib::SMidiEvent(synthLib::MidiEventSource::Host, 0xc0, 5, 0)); run(0.5); show("program 6", true);
			const size_t m = wav.size(); run(3); double q = 0; for(size_t i = m + 80000; i < wav.size(); ++i) q = std::max(q, std::abs(wav[i] / 32768.)); printf("RESULT level 1 s later %.5f\n", q); show("3 s later", true);
		}
		auto after = uc.getRomRuntimeData(); printf("RESULT flash %s\n", before == after ? "unchanged" : "CHANGED"); fflush(stdout);
		if(n > 4) { std::ofstream o(v[4], std::ios::binary); auto w = [&](uint32_t x, int c) { o.write((char*)&x, c); }; const uint32_t d = wav.size() * 2; o.write("RIFF", 4); w(d + 36, 4); o.write("WAVEfmt ", 8); w(16, 4); w(1, 2); w(2, 2); w(40000, 4); w(160000, 4); w(4, 2); w(16, 2); o.write("data", 4); w(d, 4); o.write((char*)wav.data(), d); }
		_exit(0);
	}
	auto test = [&](int h, int p)
	{
		auto* xt = new xt::Xt(rom, "mw2"); auto& uc = xt->getHardware()->getUC();
		auto run = [&](double s) { for(int k = 0; k < int(s * 40000 / 64); ++k) { xt->process(64); V r; xt->receiveMidi(r); } };
		auto btn = [&](int i, bool on) { uc.setButton((xt::ButtonType)i, on); run(0.15); };
		while(!xt->isBootCompleted()) xt->process(64);
		run(2.5); if(h != p) btn(h, true); btn(p, true); btn(p, false); if(h != p) btn(h, false); run(0.5);
		std::array<char, 80> l; xt->readLCD(l); for(auto& c : l) if(c < 32 || c > 126) c = '.';
		printf("RESULT %-8s + %-8s |%.40s|%.40s|\n", nm[h], h == p ? "-" : nm[p], l.data(), l.data() + 40); fflush(stdout);
	};
	for(int h = 0; h < 7; ++h) for(int p = 0; p < 7; ++p) if(!fork()) { test(h, p); _exit(0); } else if((h * 7 + p) % 6 == 5) while(wait(nullptr) > 0);
	while(wait(nullptr) > 0);
	_exit(0);
}
