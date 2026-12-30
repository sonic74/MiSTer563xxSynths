// Demo song in virus_host.sv: all words for the DSP and their time against sim/sys/demoref (which plays them on gearmulator's DSP).
// usage: tb boot.rom words.txt [stop kind: 0 whole song, 1 stop, 2 program change by MIDI, 3 step]   words.txt: frame flags word (DUMPW of demoref)
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <string>
#include <vector>
#include "Vvirus_host.h"
#include "verilated.h"
struct W { double t; int f; uint32_t d; };
int main(int argc, char** argv)
{
	std::vector<uint32_t> rom(0x18000); FILE* f = fopen(argv[1], "rb"); if(!f || fread(rom.data(), 4, rom.size(), f) != rom.size()) return puts("bad rom"), 1; fclose(f);
	std::vector<W> ref, got; f = fopen(argv[2], "r"); { unsigned long long t; int fl; unsigned d; while(fscanf(f, "%llu %d %x", &t, &fl, &d) == 3) if(!(fl == 3 && d == 0xfe0000)) ref.push_back({(double(t) - 60000) / 46875, fl, d}); } fclose(f);
	const int kind = argc > 3 ? atoi(argv[3]) : 0; const double HZ = 1e6; auto& T = *new Vvirus_host; int lat = 0; double fa = 0; int flags = 0; uint64_t cyc = 0; double start = -1, stop = 0, back = 0; std::deque<uint32_t> tx; int inpreset = 0; std::vector<W> tail; std::string name;
	memset((char*)&T.clk, 0, 1); T.rst = 1; T.tx_empty = 1; auto tick = [&] { T.clk = 1; T.eval(); T.clk = 0; T.eval(); ++cyc; }; for(int i = 0; i < 10; ++i) tick(); T.rst = 0; srand(1);
	std::deque<int> mq; auto midi = [&](std::initializer_list<int> m) { for(int b : m) mq.push_back(b); };
	bool on = false, was = false; uint64_t ready = 0; int fake = 0;
	while(cyc < 200e6)
	{
		T.rom_ack = 0; if(T.rom_req) { if(++lat == 4) { T.rom_ack = 1; T.rom_data = rom[T.rom_addr] & 0xffffff; lat = 0; } } else lat = 0;
		T.frame = 0; fa += 46875 / HZ; if(fa >= 1) { fa -= 1; T.frame = 1; }
		T.rx_full = rand() % 8 == 0; T.tx_empty = tx.empty(); T.tx_data = tx.empty() ? 0 : tx.front(); T.demo_req = 0; T.step_valid = 0;
		const double t = cyc / HZ;
		T.midi_valid = 0; if(cyc % 50 == 0 && !mq.empty()) { T.midi_data = mq.front(); mq.pop_front(); T.midi_valid = 1; }
		if(!ready && T.running && t > 1.2) { ready = cyc; T.demo_req = 1; start = t; }
		if(kind && ready && !stop && t > start + 5) { stop = t; if(kind == 1) T.demo_req = 1; if(kind == 3) { T.step = 1; T.step_valid = 1; } }
		T.eval(); if(T.tx_rd && !tx.empty()) tx.pop_front();
		if(T.rx_wr) { if(T.rx_data >> 24) flags = T.rx_data & 3; else { const W w{t - start, flags, uint32_t(T.rx_data)}; if(ready && !(flags == 3 && w.d == 0xfe0000)) (got.size() < ref.size() && !stop ? got : tail).push_back(w);
			if(flags == 2) { if(w.d == 0x104000) inpreset = 86; else if(inpreset && !--inpreset) { tx.push_back(0xf400f4); for(int i = 0; i < 86; ++i) tx.push_back(0); } } } }
		tick();
		if(kind == 2 && stop && !fake) { fake = 1; midi({0xc0, 7}); }
		if(T.demo && !was) { was = true; for(int i = 0; i < 10; ++i) { const int b = 72 - 8 * i; name += char(T.program_name[b / 32] >> (b % 32)); } }
		if(was && !T.demo && !back) back = t - start; if(back && t > start + back + 1) break;
		if(cyc % 5000 == 0 && ready && T.demo) midi({0x90, 60, 100});    // must not get through
	}
	size_t n = std::min(got.size(), ref.size()), bad = 0; double mx = 0; for(size_t i = 0; i < n; ++i) { if(got[i].f != ref[i].f || got[i].d != ref[i].d) { if(++bad < 5) printf("word %zu at %.4f: %d %06x expected %d %06x at %.4f\n", i, got[i].t, got[i].f, got[i].d, ref[i].f, ref[i].d, ref[i].t); } mx = std::max(mx, std::abs(got[i].t - ref[i].t)); }
	int off = 0; bool single = false, preset = false; for(auto& w : tail) { off += w.f == 3 && w.d == 0x7b0000; single |= w.d == 0x007a00; preset |= single && w.d == 0x104000; }
	// whole song: the reference contains the way back as well, and a note after it (6 words)
	const bool ok = !bad && mx < 0.004 && (kind ? n > 1600 && off == 16 && single && preset : n == ref.size() - 6) && !T.demo && T.program_no == (kind == 2 ? 7 : kind == 3 ? 1 : 0);
	printf("kind %d '%s': %zu of %zu words compared, %zu different, time difference at most %.2f ms, back in single mode after %.2f s, program %d  %s\n", kind, name.c_str(), n, ref.size(), bad, mx * 1e3, back, T.program_no, ok ? "OK" : "WRONG"); return !ok;
}
