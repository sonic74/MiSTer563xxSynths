// Filter curve of the Virus (rtl/filter_view.sv) against the same formulas in double precision.
// usage: tb file.cf ... : records of tools/vatrace/filter_log.h; of each file the last calculation is played as the DSP would write it, then the curve and the picture are checked
#include <cmath>
#include <complex>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
#include "Vfilter_view.h"
#include "Vfilter_view___024root.h"
using C = std::complex<double>; static Vfilter_view* T; static uint64_t cyc = 0;
#define V(n) T->rootp->filter_view__DOT__##n
static void tick() { T->clk = 1; T->eval(); T->clk = 0; T->eval(); ++cyc; }
static void idle() { T->t_sx = T->t_sy = T->t_rd = 0; tick(); }
static void sx(uint32_t a, uint32_t d) { T->t_sx = 1; T->t_xa = a; T->t_xd = d & 0xffffff; tick(); idle(); idle(); }
static void sy(uint32_t a, uint32_t d) { T->t_sy = 1; T->t_ya = a; T->t_yd = d & 0xffffff; tick(); idle(); idle(); }
static void load(uint32_t a, uint32_t d) { T->t_rd = 1; T->t_ra = a; T->t_xq = d; tick(); idle(); idle(); }
static double f24(uint32_t x) { return double(int32_t(x << 8) >> 8) / 8388608.; }
static void calc(const uint32_t* r)
{
	sy(0x2ddca, r[18]); sy(0x2ddc6, r[12]); sy(0x2ddc8, r[14]); sy(0x2ddcc, r[1]); load(0x58c, r[19] ? 0x27d3c : 0x27d09);
	static const int o[5] = { 4, 3, 1, 0, 2 };
	for(int k : o) sx(0x620 + k, r[2 + k]);
	sy(0x2ddc7, r[13]); sy(0x2ddca, r[16]); sy(0x2ddcb, r[17]); load(0x58e, r[20] == 2 ? 0x2b623 : r[20] ? 0x27da4 : 0x27d68);
	for(int k : o) sx(0x620 + k, r[7 + k]);
}
// curves in lines (0.75 dB)
static void model(const uint32_t* r, double f, double& y1, double& y2, int& col)
{
	const C z = std::exp(C(0, -2 * M_PI * f / 46875)); auto H = [&](const uint32_t* c) { return 2. * (f24(c[0]) + f24(c[1]) * z + f24(c[2]) * z * z) / (1. - 2. * (f24(c[3]) * z + f24(c[4]) * z * z)); };
	C a = H(r + 2), b = H(r + 7); const double m = f24(r[17]), g1 = f24(r[18]), g2 = f24(r[16]); if(r[19]) a *= a * g1; C h = r[20] == 1 ? b + 2 * m * a : m >= 0 ? a * (b + sqrt(.5) * m) : b * (-m + (1 + m) * a);
	auto L = [](double x) { return 4 * std::log2(std::max(x * x, 1e-30)); }; y1 = 116 + L(std::abs(r[20] == 2 ? a * sqrt(.5) : h)); y2 = r[20] == 2 ? 116 + L(std::abs(b)) : 0;
	const double d1 = m < -.5 ? 0 : fabs(L(std::abs(a)) - L(g1)), d2 = m >= .5 ? 0 : fabs(L(std::abs(b)) - L(g2)), lim = 4 * 26 / 64.; col = r[20] == 2 ? 1 : r[20] == 1 ? (L(std::abs(2 * m * a)) - L(std::abs(b)) > lim ? 1 : L(std::abs(b)) - L(std::abs(2 * m * a)) > lim ? 2 : 0) : d1 > lim && d1 >= d2 ? 1 : d2 > lim ? 2 : 0;
}
int main(int n, char** v)
{
	T = new Vfilter_view; T->clk = 0; T->eval(); int bad = 0, files = 0; double worst = 0; int steep = 0; uint64_t maxClk = 0; uint32_t note = 0; const char* out = getenv("PIC");
	for(int i = 1; i < n; ++i)
	{
		FILE* f = fopen(v[i], "rb"); if(!f) continue; std::vector<uint32_t> d; uint32_t q[21]; uint32_t last[21] = {}; bool have = false;
		fseek(f, 0, SEEK_END); const long recs = ftell(f) / 84, skip = getenv("AT") ? atol(getenv("AT")) : recs - 50; fseek(f, std::max(0l, skip) * 84, SEEK_SET);
		while(fread(q, 4, 21, f) == 21) if(!(q[0] >> 31)) { memcpy(last, q, 84); have = true; if(getenv("AT")) break; } fclose(f); if(!have) continue;
		++files; sx(last[1] - 14, 0x123456); T->multi = 0; T->frame_end = 1; idle(); T->frame_end = 0; ++note;
		const uint64_t c0 = cyc; for(int k = 0; k < 60; ++k) idle(); calc(last); int guard = 0; while(V(st) != 0 && ++guard < 900000) idle(); calc(last);
		T->frame_end = 1; idle(); T->frame_end = 0; for(int k = 0; k < 60; ++k) idle(); const uint64_t c1 = cyc; calc(last); guard = 0; while(V(st) != 0 && ++guard < 900000) idle(); maxClk = std::max(maxClk, cyc - c1);
		for(int k = 0; k < 4; ++k) idle();
		int wrong = 0, cols = 0; double dev = 0; static const int lim = 160; int y[576], yb[576];
		for(int x = 0; x < 576; ++x)
		{
			double y1, y2; int c; model(last, 30 * pow(20000 / 30., x / 576.), y1, y2, c); y[x] = V(mem1)[x] & 255; yb[x] = V(mem2)[x] & 255;
			// smallest distance within half a column: band stop filters fall almost vertically
			auto cl = [](double a) { return std::min(160., std::max(0., a)); }; double e1 = 1e9, e2 = 1e9, hi = -1e9, lo = 1e9; for(int q = -5; q <= 5; ++q) { double a1, a2; int cc; model(last, 30 * pow(20000 / 30., (x + q * .1) / 576.), a1, a2, cc); e1 = std::min(e1, fabs(y[x] - cl(a1))); e2 = std::min(e2, fabs(yb[x] - cl(a2))); hi = std::max(hi, cl(a1)); lo = std::min(lo, cl(a1)); }
			if(hi - lo > 8) { ++steep; continue; } dev = std::max(dev, std::max(e1, e2));
			if(e1 > 1.01 || e2 > 1.01) { if(!wrong) printf("   column %d: %d/%d, expected %.2f/%.2f\n", x, y[x], yb[x], y1, y2); ++wrong; } cols += int(V(mem1)[x] >> 8) != c;
		}
		// picture: every column has the curve at its height
		int miss = 0; std::vector<uint32_t> pic(640 * 480, 0x080818);
		for(int vv = 287; vv < 449; ++vv) for(int h = 20; h < 620; ++h) { T->h = h; T->v = vv; for(int k = 0; k < 3; ++k) { T->ce_pix = k == 2; if(k == 2) { T->eval(); if(T->on) pic[vv * 640 + h] = T->rgb; } tick(); } }
		for(int x = 0; x < 576; ++x) if(y[x] > 0 && y[x] <= 160 && pic[(448 - y[x]) * 640 + x + 32] == 0x080818) ++miss; for(int vv = 0; vv < 480; ++vv) for(int h = 0; h < 640; ++h) if((vv < 288 || vv > 447 || h < 32 || h > 607) && pic[vv * 640 + h] != 0x080818) ++miss;
		if(out) { const std::string fn = std::string(out) + std::to_string(files) + ".ppm"; FILE* p = fopen(fn.c_str(), "wb"); fprintf(p, "P6 640 480 255\n"); for(uint32_t c : pic) { const uint8_t b[3] = { uint8_t(c >> 16), uint8_t(c >> 8), uint8_t(c) }; fwrite(b, 1, 3, p); } fclose(p); }
		if(wrong || miss || cols > 20 || V(sel) != (last[1] - 0x2f919) / 0x35) { ++bad; printf("%s: %d columns wrong, %d other color, %d missing in the picture, voice %d (%d)\n", v[i], wrong, cols, miss, int(V(sel)), (last[1] - 0x2f919) / 0x35); } worst = std::max(worst, dev);
	}
	printf("%s: %d curves, %d wrong, largest deviation %.2f lines, %d columns at notches not compared, %llu clocks\n", bad || !files ? "FAIL" : "OK", files, bad, worst, steep, (unsigned long long)maxClk); return bad || !files;
}
