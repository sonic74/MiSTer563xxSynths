// The firmware's front panel. usage: xtpanel lower.bin upper.bin commands...    prints display and LEDs after every command
// p<buttons> press together (first one first) and release, h<n> hold, r<n> release, d<encoder>:<steps>, w<seconds>, m<hex bytes> MIDI,
// x<word>:<hex mask> inverts bits of a word the panel controller sends (12, 13 = buttons) for 0.12 s, X<word>:<hex mask> until the next X. Buttons: 0 Play/Shift 1 Store 2 Recall 3 Compare 4 Undo 5 Utility 6 Power
#include <array>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <string>
#include <vector>
#include <unistd.h>
#include "xtLib/xt.h"
#include "xtLib/xtHardware.h"
#include "synthLib/midiTypes.h"
typedef std::vector<uint8_t> V;
namespace xt { extern int8_t g_encoders[8]; extern uint16_t g_picXor[16]; }
int main(int n, char** v)
{
	auto rd = [](const char* f) { std::ifstream s(f, std::ios::binary); return V((std::istreambuf_iterator<char>(s)), {}); };
	auto a = rd(v[1]), b = rd(v[2]); V rom; for(size_t i = 0; i < a.size(); ++i) { rom.push_back(a[i]); rom.push_back(b[i]); }
	auto* xt = new xt::Xt(rom, "mw2"); auto& uc = xt->getHardware()->getUC(); uint32_t seen = 0;
	auto leds = [&] { uint32_t l = 0; for(int i = 0; i < 32; ++i) l |= uint32_t(uc.getLedState((xt::LedType)i)) << i; return l; };
	auto run = [&](double s) { for(int k = 0; k < int(s * 40000 / 64); ++k) { xt->process(64); V r; xt->receiveMidi(r); seen |= leds(); } };
	auto btn = [&](int i, bool on) { uc.setButton((xt::ButtonType)i, on); run(0.12); };
	auto show = [&](const char* w) { std::array<char, 80> l; xt->readLCD(l); for(auto& c : l) if(c < 32 || c > 126) c = '.'; printf("RESULT %-14s |%.40s|%.40s| LEDs %08x lit meanwhile %08x\n", w, l.data(), l.data() + 40, leds(), seen); fflush(stdout); seen = 0; };
	while(!xt->isBootCompleted()) xt->process(64);
	run(2.5); show("start");
	for(int i = 3; i < n; ++i)
	{
		const std::string c = v[i];
		if(c[0] == 'p') { for(size_t k = 1; k < c.size(); ++k) btn(c[k] - '0', true); for(size_t k = c.size(); --k; ) btn(c[k] - '0', false); run(0.3); }
		if(c[0] == 'h' || c[0] == 'r') { btn(c[1] - '0', c[0] == 'h'); run(0.2); }
		if(c[0] == 'd') { xt::g_encoders[c[1] - '0'] = int8_t(atoi(c.c_str() + 3)); run(0.4); }
		if(c[0] == 'x') { const int k = atoi(c.c_str() + 1); const int m = strtol(c.c_str() + c.find(':') + 1, nullptr, 16); xt::g_picXor[k] ^= m; run(0.12); show((c + " on").c_str()); xt::g_picXor[k] ^= m; run(0.3); }
		if(c[0] == 'X') { xt::g_picXor[atoi(c.c_str() + 1)] ^= strtol(c.c_str() + c.find(':') + 1, nullptr, 16); run(0.05); }
		if(c[0] == 'w') run(atof(c.c_str() + 1));
		if(c[0] == 'm') { V m; for(size_t k = 1; k + 1 < c.size(); k += 2) m.push_back(strtol(c.substr(k, 2).c_str(), nullptr, 16)); synthLib::SMidiEvent e(synthLib::MidiEventSource::Host); if(m[0] == 0xf0) e.sysex.assign(m.begin(), m.end()); else { e.a = m[0]; e.b = m[1]; e.c = m.size() > 2 ? m[2] : 0; } xt->sendMidiEvent(e); run(0.15); }
		show(c.c_str());
	}
	_exit(0);
}
