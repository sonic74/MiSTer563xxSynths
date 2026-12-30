// rtl/waveform.sv: how often does the picture change, does it show the right samples, does it stand still. usage: tb
#include <cstdio>
#include <cmath>
#include <vector>
#include <deque>
#include "Vwaveform.h"
#include "verilated.h"
int main()
{
	int bad = 0; const double FS = 46875; const int CPF = 1200000 / 16;   // clock: 72 MHz / 16
	struct Sig { const char* n; double f, a; bool still; } sg[] = {{"440 Hz", 440, 12000, true}, {"55 Hz", 55, 12000, true}, {"30 Hz", 30, 12000, true}, {"5 kHz", 5000, 12000, false}, {"quiet 440 Hz", 440, 150, false}, {"noise", 0, 12000, false}};
	for(auto& s : sg)
	{
		auto& T = *new Vwaveform; T.strobe = T.vblank = 0; T.x = 0; std::vector<int> pts; double acc = 0; uint64_t n = 0; bool half = false; std::vector<int> last; int pics = 0, changed = 0, wrong = 0; double maxAge = 0, jit = 0; uint32_t rng = 1;
		auto tick = [&] { T.clk = 0; T.eval(); T.clk = 1; T.eval(); };
		for(int fr = 0; fr < 120; ++fr)
		{
			std::vector<int> pic;
			for(int c = 0; c < CPF; ++c)
			{
				T.strobe = 0; acc += FS / (72e6 / 16); if(acc >= 1) { acc -= 1; rng = rng * 1664525 + 1013904223; const double v = s.f ? s.a * sin(2 * M_PI * s.f * n++ / FS) : (int(rng >> 16) - 32768) * .4; T.l = T.r = int16_t(lrint(v)); T.strobe = 1; if(half) pts.push_back((int16_t(T.l) * 5) >> 11); half = !half; }
				T.vblank = c == 0; if(c >= 100 && c % 100 == 0 && pic.size() < 576) T.x = c / 100 - 1;
				tick(); if(c >= 100 && c % 100 == 50 && pic.size() < 576) pic.push_back(int8_t(T.yl));
			}
			if(fr < 10) continue; ++pics; if(pic != last) ++changed;
			// where is this picture in what was recorded? the newest possible place
			int p = -1; for(int k = int(pts.size()) - 576; k >= 0 && k > int(pts.size()) - 2300; --k) if(std::equal(pic.begin(), pic.end(), pts.begin() + k)) { p = k; break; }
			if(p < 0) ++wrong; else maxAge = std::max(maxAge, (pts.size() - p - 576) * 2 / FS * 1e3);
			if(s.still && last.size() && std::abs(pic[0] - last[0]) > jit) jit = std::abs(pic[0] - last[0]);
			last = pic;
		}
		const bool ok = !wrong && (!s.still || jit <= std::max(1., s.a * 5 / 2048 * 2 * M_PI * s.f * 2 / FS + 1)); bad += !ok;
		printf("%-13s %3d pictures, %3d with new contents, %d not from the recording, end of the recording at most %.0f ms old at the end of the picture, first point moves by up to %.0f lines  %s\n", s.n, pics, changed, wrong, maxAge, jit, ok ? "OK" : "WRONG");
	}
	return bad > 0;
}
