// status screen: feeds a float wav (46875 Hz stereo), writes the last frame as ppm and dumps the FFT memory
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <cstring>
#include <vector>
#include "Vstatus_video.h"
#include "Vstatus_video___024root.h"
#include "verilated.h"
static const char* argv_name() { const char* e = getenv("NAME"); return e ? e : "SuperSaw.B"; }
int main(int c, char** a)
{
	std::vector<uint8_t> d; FILE* f = fopen(a[1], "rb"); int ch; while((ch = fgetc(f)) != EOF) d.push_back(ch); fclose(f);
	size_t o = 0; while(memcmp(&d[o], "data", 4)) ++o; const float* s = (const float*)&d[o + 8]; const size_t n = (d.size() - o - 8) / 8;
	const size_t from = atof(a[3]) * 46875; const int frames = atoi(a[4]);
	auto& T = *new Vstatus_video; T.program_no = 7 * 128 + 42; const char* nm = argv_name(); for(int i = 0; i < 10; ++i) { const int b = 72 - 8 * i; T.program_name[b / 32] |= uint32_t(nm[i]) << (b % 32); } if(getenv("PROG")) T.program_no = atoi(getenv("PROG")); T.edited = getenv("ED") != nullptr; T.model = getenv("MODEL") ? getenv("MODEL")[0] << 8 | getenv("MODEL")[1] : 0x2020; T.midi_channel = getenv("CH") ? atoi(getenv("CH")) : 0; if(getenv("MSG")) { T.msg_on = 1; for(int i = 0; i < 16; ++i) { const int b = 120 - 8 * i; T.msg[b / 32] |= uint32_t(getenv("MSG")[i]) << (b % 32); } } T.running = 1; T.rom_loaded = 1; std::vector<uint8_t> img, last; bool pv = false; int fr = 0; size_t k = from; uint64_t cyc = 0;
	std::vector<int16_t> hist; auto* r = T.rootp; int st0 = 0; uint64_t t0 = 0, dur = 0;
	while(fr < frames)
	{
		T.strobe = cyc % 1536 == 0; if(T.strobe && k < n) { T.l = int16_t(s[2 * k] * 32767); T.r_in = int16_t(s[2 * k + 1] * 32767); ++k; hist.push_back((int16_t(T.l) + int16_t(T.r_in)) >> 1); }
		static bool sent = false; T.cc_valid = 0; if(fr == frames - 3 && !sent && getenv("CC")) { int n, v; sscanf(getenv("CC"), "%d,%d", &n, &v); T.cc_num = n; T.cc_val = v; T.cc_valid = 1; sent = true; }
		T.midi = fr == frames - 2; T.clk = 1; T.eval(); T.clk = 0; T.eval(); ++cyc;
		const int st = r->status_video__DOT__spectrum__DOT__st; if(st && !st0) { t0 = cyc; if(fr < frames - 1) { FILE* q = fopen("out/fft_in.bin", "wb"); fwrite(&hist[hist.size() >= 2048 ? hist.size() - 2048 : 0], 2, 2048, q); fclose(q); } }
		if(st == 3 && st0 == 2 && fr < frames - 1) { FILE* q = fopen("out/fft_out.bin", "wb"); for(int i = 0; i < 1024; ++i) { const uint64_t v = r->status_video__DOT__spectrum__DOT__work__DOT__mem[i]; const int64_t re = int64_t(v << 10) >> 37, im = int64_t(v << 37) >> 37; const double z[2] = {double(re), double(im)}; fwrite(z, 8, 2, q); } fclose(q); }
#define S(x) (unsigned long long)r->status_video__DOT__spectrum__DOT__##x
		static int dbg = 0; if(getenv("BARS") && st == 3 && fr == 5 && dbg++ < 20) printf("ph %llu aa %llu bin %llu bend %llu qa %llx ma %llu mi %llu mag %llu lg %llu best %llu c %llu\n", S(ph), S(aa), S(bin), S(bend), S(qa), S(ma), S(mi), S(mag), S(lg), S(best), S(c));
		if(!st && st0) dur = cyc - t0; st0 = st;
		if(T.ce_pix) { if(T.vs && !pv) { ++fr; if(img.size() == 640 * 480 * 3) last = img; img.clear(); } pv = T.vs; if(T.de) { img.push_back(T.r); img.push_back(T.g); img.push_back(T.b); } }
	}
	if(getenv("BARS")) { for(int i = 0; i < 96; i += 6) printf("%d ", (int)r->status_video__DOT__spectrum__DOT__bars[i]); printf("\nmag %llu lg %d best %d bin %d c %d sc %d\n", (unsigned long long)r->status_video__DOT__spectrum__DOT__mag, (int)r->status_video__DOT__spectrum__DOT__lg, (int)r->status_video__DOT__spectrum__DOT__best, (int)r->status_video__DOT__spectrum__DOT__bin, (int)r->status_video__DOT__spectrum__DOT__c, (int)r->status_video__DOT__sc); }
	f = fopen(a[2], "wb"); fprintf(f, "P6 640 480 255\n"); fwrite(last.data(), 1, last.size(), f); fclose(f); printf("%d frames, picture %zu bytes, FFT + columns %.2f ms\n", fr, last.size(), dur / 72000.0);
}
