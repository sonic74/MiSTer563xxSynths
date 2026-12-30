// All 256 sounds as the firmware sends them, for tools/mister/microwave_export.sh. usage: xtdump lower.bin upper.bin image.bin|- out_prefix [rounds] [stores per round] [seed]
// Environment REPLAY=file.syx GAP=seconds: sends these dumps (265 bytes each) with this distance before prefix0.
// Writes prefix0.bin (flash image) and prefix0.syx (dumps), then after each round of random stores prefix1..., with the original firmware storing them.
#include <cstdio>
#include <cstring>
#include <cstdlib>
#include <fstream>
#include <string>
#include <vector>
#include <unistd.h>
#include "xtLib/xt.h"
#include "xtLib/xtHardware.h"
#include "synthLib/midiTypes.h"
typedef std::vector<uint8_t> V;
int main(int n, char** v)
{
	auto rd = [](const char* f) { std::ifstream s(f, std::ios::binary); return V((std::istreambuf_iterator<char>(s)), {}); };
	auto a = rd(v[1]), b = rd(v[2]); V rom; for(size_t i = 0; i < a.size(); ++i) { rom.push_back(a[i]); rom.push_back(b[i]); }
	if(strcmp(v[3], "-")) rom = rd(v[3]);
	const std::string pre = v[4]; const int rounds = n > 5 ? atoi(v[5]) : 0, stores = n > 6 ? atoi(v[6]) : 30; srand(n > 7 ? atoi(v[7]) : 1);
	auto* xt = new xt::Xt(rom, "mw2"); auto& uc = xt->getHardware()->getUC(); V mo;
	auto run = [&](double s) { for(int k = 0; k < int(s * 40000 / 64); ++k) { xt->process(64); V r; xt->receiveMidi(r); mo.insert(mo.end(), r.begin(), r.end()); } };
	auto sysex = [&](const V& s, double t) { synthLib::SMidiEvent e(synthLib::MidiEventSource::Host); e.sysex.assign(s.begin(), s.end()); xt->sendMidiEvent(e); run(t); };
	auto all = [&](int r)
	{
		V out;
		for(int i = 0; i < 256; ++i) for(int t = 0; ; ++t)
		{
			mo.clear(); sysex({0xf0, 0x3e, 0x0e, 0x00, 0x00, uint8_t(i >> 7), uint8_t(i & 127), 0xf7}, 0.01);
			for(int k = 0; k < 100 && (mo.size() < 265 || mo.back() != 0xf7); ++k) run(0.01);
			size_t f = 0; while(f < mo.size() && mo[f] != 0xf0) ++f;
			if(mo.size() - f >= 265 && mo[f + 5] == i >> 7 && mo[f + 6] == (i & 127)) { out.insert(out.end(), mo.begin() + f, mo.begin() + f + 265); break; }
			if(t == 3) { fprintf(stderr, "no dump of sound %d (%zu bytes)\n", i, mo.size()); _exit(1); }
		}
		auto& m = uc.getRomRuntimeData(); std::ofstream(pre + std::to_string(r) + ".bin", std::ios::binary).write((const char*)m.data(), m.size());
		std::ofstream(pre + std::to_string(r) + ".syx", std::ios::binary).write((const char*)out.data(), out.size()); return out;
	};
	while(!xt->isBootCompleted()) xt->process(64);
	run(3); sysex({0xf0, 0x3e, 0x0e, 0x00, 0x17, 0x00, 0xf7}, 1); if(const char* f = getenv("REPLAY")) { auto d = rd(f); const double gap = getenv("GAP") ? atof(getenv("GAP")) : 0.75; for(size_t i = 0; i + 265 <= d.size(); i += 265) sysex(V(d.begin() + i, d.begin() + i + 265), gap); run(5); }
	V cur = all(0);
	for(int r = 1; r <= rounds; ++r)
	{
		for(int i = 0; i < stores; ++i)
		{
			const int src = rand() & 255, dst = rand() % 3 ? rand() & 15 : rand() & 255; V x(cur.begin() + src * 265, cur.begin() + src * 265 + 265);
			for(int k = rand() % 40; k > 0; --k) x[7 + rand() % 240] = rand() & 127;
			for(int k = 0; k < 16; ++k) x[7 + 240 + k] = 32 + rand() % 95;
			x[5] = dst >> 7; x[6] = dst & 127; int c = 0; for(int k = 7; k < 263; ++k) c += x[k]; x[263] = c & 127; x[264] = 0xf7; sysex(x, 0.6);
		}
		run(3); cur = all(r);
	}
	_exit(0);
}
