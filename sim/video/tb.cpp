// Video timing test: renders a frame progressive and interlaced, rebuilds the frame from the sync signals and compares;
// checks line and field timing, that a 1 kHz (left) and 4 kHz (right) tone shows up in the right columns of the spectrum, the half line between the vertical syncs, F1. Writes PPM pictures.
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
#include <string>
#include "Vtop.h"
static Vtop* T;
static uint64_t cyc = 0;
static const char* text = "Waldorf Microwave XT  Version 2.33     | Play Multi  002  |  Mode   |Main Vol. |";
static bool audio = false; static int fs = 40000; static uint64_t samples = 0;
static void tick() {
	T->strobe = 0;
	if(audio && cyc % (72000000 / fs) == 0) {
		T->strobe = 1; const double t = double(samples++) / fs;
		T->l = int16_t(16000 * sin(2 * M_PI * 1000 * t)); T->r_in = int16_t(8000 * sin(2 * M_PI * 4000 * t));
	}
	T->clk = 1; T->eval();
	T->lcd_rd = T->lcd_ra < 80 ? text[T->lcd_ra] : ' ';
	T->clk = 0; T->eval(); ++cyc;
}
struct Res { std::vector<uint32_t> img; int w = 0, h = 0; };
static int fails = 0;
#define CHECK(c, ...) do { if(!(c)) { printf("FAIL: " __VA_ARGS__); printf("\n"); ++fails; } } while(0)
// runs until n vertical syncs; records per field: lines (hsync count), pixels per line, positions of vsync relative to hsync
static Res run(int il) {
	T->il = il;
	// let the mode take effect (changes at a frame end) and two frames settle
	int vsn = 0; int pvs = T->vs;
	while(vsn < 4) { tick(); if(T->ce_pix) { if(T->vs && !pvs) ++vsn; pvs = T->vs; } }
	Res r; r.w = 640; r.h = 480; r.img.assign(640 * 480, 0xff00ff);
	int phs = T->hs; pvs = T->vs; int pde = T->de;
	uint64_t lastHs = 0, lastVsCyc = 0; std::vector<uint64_t> hsCyc;
	int fields = 0, line = -1, x = 0, f1 = 0, deLines = 0;
	std::vector<double> vsPhase; std::vector<int> deCount, f1s, hsPer;
	while(fields < 3) {
		tick();
		if(!T->ce_pix) continue;
		if(T->hs && !phs) { if(lastHs) hsPer.push_back(int(cyc - lastHs)); lastHs = cyc; hsCyc.push_back(cyc); }
		if(T->vs && !pvs) {
			// phase of the vsync start relative to the last hsync, in lines
			vsPhase.push_back(double(cyc - lastHs) / (il ? 764 * 6 : 764 * 3));
			if(fields > 0) deCount.push_back(deLines);
			++fields; line = -1; deLines = 0;
			if(lastVsCyc) printf("  field length %.2f lines\n", double(cyc - lastVsCyc) / (il ? 764 * 6 : 764 * 3));
			lastVsCyc = cyc;
		}
		if(T->de && !pde) { ++line; x = 0; ++deLines; f1 = T->f1; if(line == 0 && fields > 0) f1s.push_back(f1); }
		if(T->de && fields > 0 && fields < 3) {
			int y = il ? line * 2 + (f1 ? 0 : 1) : line;
			if(y < 480 && x < 640) r.img[y * 640 + x] = (T->r << 16) | (T->g << 8) | T->b;
			++x;
		}
		phs = T->hs; pvs = T->vs; pde = T->de;
	}
	int hmin = 1 << 30, hmax = 0; for(int p : hsPer) { hmin = std::min(hmin, p); hmax = std::max(hmax, p); }
	printf(" il=%d: line %d..%d clocks = %.3f kHz; active lines per field", il, hmin, hmax, 72e3 / hmin);
	for(int d : deCount) printf(" %d", d);
	printf("; vsync phase"); for(double p : vsPhase) printf(" %.3f", p);
	printf("; F1"); for(int f : f1s) printf(" %d", f);
	printf("\n");
	CHECK(hmin == hmax, "hsync period varies");
	CHECK(hmin == (il ? 764 * 6 : 764 * 3), "line length");
	for(int d : deCount) CHECK(d == (il ? 240 : 480), "active lines %d", d);
	if(il) {
		CHECK(vsPhase.size() >= 3, "fields");
		for(size_t i = 1; i < vsPhase.size(); ++i) CHECK(std::abs(std::abs(vsPhase[i] - vsPhase[i - 1]) - 0.5) < 0.01, "vsyncs not half a line apart");
		CHECK(f1s.size() >= 2 && f1s[0] != f1s[1], "F1 does not alternate");
	}
	return r;
}
static void ppm(const char* fn, const Res& r) {
	FILE* f = fopen(fn, "wb"); fprintf(f, "P6 %d %d 255\n", r.w, r.h);
	for(uint32_t p : r.img) { uint8_t b[3] = { uint8_t(p >> 16), uint8_t(p >> 8), uint8_t(p) }; fwrite(b, 1, 3, f); }
	fclose(f);
}
int main(int argc, char** argv) {
	T = new Vtop; T->il = 0; T->clk = 0; T->eval();
	std::string name = argc > 1 ? argv[1] : "video";
	Res p = run(0);
	Res i = run(1);
	Res p2 = run(0);
	ppm((name + "_p.ppm").c_str(), p); ppm((name + "_i.ppm").c_str(), i);
	int diff = 0; for(size_t k = 0; k < p.img.size(); ++k) if(p.img[k] != i.img[k]) ++diff;
	int diff2 = 0; for(size_t k = 0; k < p.img.size(); ++k) if(p.img[k] != p2.img[k]) ++diff2;
	int lit = 0; for(uint32_t c : p.img) if(c != p.img[0]) ++lit;
	printf(" %d pixels differ between progressive and interlaced, %d after switching back, %d pixels not background\n", diff, diff2, lit);
	CHECK(diff == 0, "pictures differ"); CHECK(diff2 == 0, "switching back"); CHECK(lit > 1000, "empty picture");
	// audio: half a second, then a picture; the tones must be the two highest bars (96 columns of 6 pixels, Microwave 3 from x 32, 30 Hz .. 20 kHz)
	const bool virus = name.find("virus") != std::string::npos; fs = virus ? 46875 : 40000;
	audio = true; for(uint64_t n = 36000000; n; --n) tick();
	Res a = run(0); ppm((name + "_a.ppm").c_str(), a);
	int hgt[96]; for(int c = 0; c < 96; ++c) { hgt[c] = 0; for(int y = virus ? 288 : 304; y < 448; ++y) { const uint32_t p = a.img[y * 640 + 32 + c * (virus ? 6 : 3) + 1]; if(p == 0xff5020 || p == 0xe0c020 || p == 0x30c050 || p == 0x2080a0) ++hgt[c]; } }
	int peaks = 0; printf(" spectrum:"); 
	for(int c = 1; c < 95; ++c) if(hgt[c] > 40 && hgt[c] >= hgt[c - 1] && hgt[c] > hgt[c + 1]) { const double f0 = 30 * pow(20000 / 30.0, c / 96.0), f1 = 30 * pow(20000 / 30.0, (c + 1) / 96.0); printf(" column %d (%.0f-%.0f Hz) %d", c, f0, f1, hgt[c]);
		const double w = peaks == 0 ? 1000 : 4000; CHECK(w > f0 * 0.93 && w < f1 * 1.07, "tone in the wrong column"); ++peaks; }
	printf("\n"); CHECK(peaks == 2, "%d tones in the spectrum", peaks);
	int tl = 0, tr = 0; for(int y = virus ? 119 : 150; y < (virus ? 279 : 294); ++y) for(int x = 32; x < (virus ? 608 : 320); ++x) { const uint32_t p = a.img[y * 640 + x]; tl += p == 0x30e0ff; tr += p == 0xff8030; }
	printf(" waveform: %d pixels left, %d right\n", tl, tr); CHECK(tl > 1000 && tr > 1000, "no waveform");
	printf(fails ? "%s: %d FAILS\n" : "%s: OK\n", name.c_str(), fails);
	return fails ? 1 : 0;
}
