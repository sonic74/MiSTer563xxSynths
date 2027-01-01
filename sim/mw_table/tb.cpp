// Picture of the wavetables (rtl/mw/mw_table_view.sv in the whole screen): plays a recording of tools/xtload/xtwave and compares pictures with one
// that is painted here from back to front. Environment: TEXT, LEDS (hex), SHIFT=1, DEMO=1, MSG=1. usage: tb recording out_prefix records-per-comparison multi(0/1) [every n-th comparison is written as a PPM]
// "choice" as out_prefix: no pictures, only which tables are chosen, every record is a video frame
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
#include <algorithm>
#include "Vtop.h"
#include "Vtop___024root.h"
#define V(x) T->rootp->top__DOT__v__DOT__tables__DOT__##x
static const int W = 280, H = 250;
int main(int argc, char** argv)
{
	auto* T = new Vtop; T->il = 0; T->clk = 0; T->eval(); std::vector<uint32_t> d; { FILE* f = fopen(argv[1], "rb"); uint32_t x; while(fread(&x, 4, 1, f) == 1) d.push_back(x); }
	const int step = atoi(argv[3]), every = argc > 5 ? atoi(argv[5]) : 1; T->multi = atoi(argv[4]); { auto e = [](const char* n) { const char* x = getenv(n); return x ? strtoul(x, nullptr, 16) : 0ul; }; T->shift = e("SHIFT"); T->demo = e("DEMO"); T->nomsg = !e("MSG"); T->leds = e("LEDS"); } std::vector<int8_t> mem(0x20000, 0); uint32_t lv[10] = {}, ad[20] = {}; uint64_t cyc = 0, busy = 0, maxb = 0; const std::string pre = argv[2];
	const char* text = getenv("TEXT") ? getenv("TEXT") : "  Waldorf Microwave XT   wavetable view    table picture test             ";
	auto cl = [](uint32_t x) { x &= 0xffffff; return x >> 20 ? 3 : x >> 18 ? 2 : x >> 15 ? 1 : 0; };
	auto tick = [&] { T->clk = 1; T->eval(); T->lcd_rd = T->lcd_ra < 80 && T->lcd_ra < strlen(text) ? text[T->lcd_ra] : ' '; T->clk = 0; T->eval(); ++cyc; if(V(st)) ++busy; };
	auto write = [&](uint32_t a, uint32_t v) { mem[a] = int8_t(v >> 16); T->wv_we = 1; T->wv_a = a; T->wv_d = v >> 16; tick(); T->wv_we = 0; };
	size_t i = 0; int n = 0, cmp = 0, bad = 0, fails = 0, twos = 0; std::vector<uint32_t> img(640 * 480);
	if(pre == "choice")
	{
		// reference for the movement: wave changes of sounding voices per bank
		uint32_t pl[10] = {}, pa[20] = {}; int chg = 0, la = -1, lb = -1, since = 1000, minStay = 1000; double seen = 0, all = 0; int mvf = 0, mvs = 0; char line[200] = ""; std::vector<int> useA(8, 0);
		while(i < d.size())
		{
			while(i < d.size() && d[i] == 2) { write(d[i + 1], d[i + 2]); i += 3; } if(i + 31 > d.size()) break; std::copy(&d[i + 1], &d[i + 11], lv); std::copy(&d[i + 11], &d[i + 31], ad); i += 31; ++n;
			for(int k = 0; k < 20; ++k) { T->rs_we = 1; T->rs_k = k; T->rs_w = ad[k] >> 8; tick(); } T->rs_we = 0;
			for(int k = 0; k < 10; ++k) { T->lv_we = 1; T->lv_n = k; T->lv_c = cl(lv[k]); tick(); } T->lv_we = 0; tick();
			bool mv[8] = {}; for(int k = 0; k < 20; ++k) if(cl(lv[k / 2]) && cl(lv[k / 2]) <= cl(pl[k / 2]) && ad[k] >> 8 != pa[k] >> 8 && ad[k] >> 14 == pa[k] >> 14) mv[ad[k] >> 14] = true; std::copy(lv, lv + 10, pl); std::copy(ad, ad + 20, pa);
			// one frame without the drawing: the state machine is set back when it starts to clear the picture
			V(st) = 1; V(k) = 0; V(snd) = V(moved) = V(began) = 0; V(isnew) = 0; for(int g = 0; g < 200 && V(st) != 9; ++g) tick(); V(st) = 0;
			const int a = V(a), b = V(multi) ? V(b) : V(a); bool any = false; for(int q = 0; q < 8; ++q) any |= mv[q]; mvf += any; mvs += any && (mv[a] || mv[b]);
			++since; if(a != la || b != lb) { if(la >= 0) { ++chg; minStay = std::min(minStay, since); } since = 0; la = a; lb = b; } if(n % 300 == 0) printf("%3d s: tables %d %d, frames with moving waves so far %d, of these shown %d\n", n / 60, a, b, mvf, mvs);
		}
		printf("choice: %d frames, %d changes, shortest time between two %d frames, moving waves shown in %.1f %% of the frames that have some\n", n, chg, minStay, mvf ? 100. * mvs / mvf : 0); return 0;
	}
	// state of the picture that is being drawn
	std::vector<uint8_t> want(W * H), next(W * H);
	auto paint = [&](std::vector<uint8_t>& o, int a, int b, bool two)
	{
		std::fill(o.begin(), o.end(), 0);
		for(int p = 0; p <= int(two); ++p)
		{
			const int bank = p ? b : a, y0 = two ? (p ? 220 : 90) : 214; std::vector<uint8_t> q(W * H, 0);
			auto row = [&](int w, int col, int ofs)
			{
				int yo = 0; std::vector<int> ys; for(int s = 0; s < 128; ++s) { const int sm = (mem[(bank << 14) | (w << 8) | s] >> 1) * 2; const int y = y0 - (two ? w : w * 3) - (two ? (sm * 7) >> 5 : sm >> 2) + ofs; if(s && !(s & 1)) ys.push_back((y + yo) >> 1); ys.push_back(y); yo = y; }
				for(size_t c = 0; c < ys.size(); ++c)
				{
					const int x = 4 + int(c) + w + (w >> 2); int y = ys[c], e = c ? ys[c - 1] : y; const int top = y == e ? y : y < e ? y : e + 1, bot = y == e ? y : y < e ? e - 1 : y;
					for(int k = top; k <= bot; ++k) if(k >= 0 && k < H) q[k * W + x] = col;
					if(col == 4) for(int k = bot + 1; k < H; ++k) q[k * W + x] = 0;	// hides everything behind it
				}
			};
			for(int w = 60; w >= 0; w -= two ? 2 : 1) row(w, 4, 0);
			for(int k = 19; k >= 0; --k) if(cl(lv[k / 2]) && int(ad[k] >> 14) == bank) for(int f = 0; f < 2; ++f) row((ad[k] >> 8) & 63, (k & 1) * 4 + cl(lv[k / 2]), f);
			for(int k = 0; k < W * H; ++k) if(q[k]) o[k] = q[k];
		}
	};
	while(i < d.size())
	{
		for(int s = 0; s < step && i < d.size(); ) { if(d[i] == 2) { write(d[i + 1], d[i + 2]); i += 3; } else { std::copy(&d[i + 1], &d[i + 11], lv); std::copy(&d[i + 11], &d[i + 31], ad); i += 31; ++s; ++n; } }
		for(int k = 0; k < 20; ++k) { T->rs_we = 1; T->rs_k = k; T->rs_w = ad[k] >> 8; tick(); } T->rs_we = 0;
		for(int k = 0; k < 10; ++k) { T->lv_we = 1; T->lv_n = k; T->lv_c = cl(lv[k]); tick(); } T->lv_we = 0;
		// three frames without changes: drawn, shown
		for(int f = 0; f < 3; ++f)
		{
			int x = 0, y = -1, pde = 0; busy = 0; while(!V(frame_end)) tick(); tick(); maxb = std::max(maxb, busy);
			if(f == 1) while(V(st) < 9) tick();
			if(f < 2) { while(V(st)) tick(); maxb = std::max(maxb, busy); paint(next, V(a), V(b), V(two)); continue; }
			want.clear(); want.resize(W * H); paint(want, V(a), V(b), V(two_d)); twos += V(two_d); const int pa = V(a), pb = V(b);
			for(;;) { tick(); if(!T->ce_pix) continue; if(T->de && !pde) { ++y; x = 0; } if(T->de && y >= 0 && y < 480 && x < 640) img[y * 640 + x++] = (T->r << 16) | (T->g << 8) | T->b; pde = T->de; if(y == 479 && x == 640) break; }
			int df = 0, lit = 0; for(int yy = 0; yy < H; ++yy) for(int xx = 0; xx < 279; ++xx) { const uint32_t p = img[(198 + yy) * 640 + 329 + xx]; const int c = p == 0x101018 ? 0 : p == 0x1c7c98 ? 1 : p == 0x28b0d0 ? 2 : p == 0x40f0ff ? 3 : p == 0x985020 ? 5 : p == 0xd06c28 ? 6 : p == 0xff9038 ? 7 : 4; const bool fr = V(two_d) && (yy == 120 || yy == 129); lit += c && c != 4; if(!fr && c != want[yy * W + xx]) { if(!df++) printf("  first difference at x %d y %d: %d, expected %d\n", xx, yy, c, want[yy * W + xx]); } }
			if(df) ++bad; printf("record %d: banks %d %d, %s, %d pixels of played waves, %d different\n", n, pa, pb, V(two_d) ? "two" : "one", lit, df);
			if(cmp++ % every == 0) { char fn[300]; sprintf(fn, "%s_%03d.ppm", pre.c_str(), cmp - 1); FILE* q = fopen(fn, "wb"); fprintf(q, "P6 640 480 255\n"); for(uint32_t p : img) { uint8_t b[3] = {uint8_t(p >> 16), uint8_t(p >> 8), uint8_t(p)}; fwrite(b, 1, 3, q); } fclose(q); }
		}
	}
	printf("%s: %d pictures compared (%d with two tables), %d wrong, drawing takes up to %llu of 1201000 clocks\n", bad ? "FAIL" : "OK", cmp, twos, bad, (unsigned long long)maxb); return bad != 0;
}
