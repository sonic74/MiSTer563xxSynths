// Complete core (virus_core.sv) with a ROM image and serial MIDI. usage: coretb boot.rom out.wav seconds
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <cmath>
#include <vector>
#include <deque>
#include "Vvirus_core.h"
#include "Vvirus_core___024root.h"
#include "verilated.h"
#include <string>
#include <sstream>
#include <fstream>
int main(int argc, char** argv)
{
	std::vector<uint32_t> rom(0x18000);
	FILE* f = fopen(argv[1], "rb"); if(!f || fread(rom.data(), 4, rom.size(), f) != rom.size()) { puts("bad rom"); return 1; } fclose(f);
	const uint64_t maxFrames = uint64_t(atof(argv[3]) * 46875);
	auto& T = *new Vvirus_core; std::vector<int32_t> wav;
	auto tick = [&] { T.clk = 1; T.eval(); T.clk = 0; T.eval(); };
	T.rst = 1; T.midi_rx = T.midi_rx2 = 1; static const bool port2 = getenv("PORT2");   // PORT2: MIDI at the user port
	 T.midi_channel = 0; for(int i = 0; i < 20; ++i) tick(); T.rst = 0;
	const int bit = 72000000 / 31250; std::deque<int> bits; int bcnt = 0, lat = 0; uint64_t frames = 0; int prog = -1; bool run = false;
	auto send = [&](std::initializer_list<int> m) { for(int b : m) { bits.push_back(0); for(int i = 0; i < 8; ++i) bits.push_back((b >> i) & 1); bits.push_back(1); } };
	const bool getenv_events = getenv("EVENTS"); T.multi_mode = 0;
	for(uint64_t cyc = 0; frames < maxFrames; ++cyc)
	{
		T.rom_ack = 0;
		if(T.rom_req) { if(++lat == 40) { T.rom_ack = 1; T.rom_data = rom[T.rom_addr] & 0xffffff; lat = 0; } } else lat = 0;
		if(++bcnt == bit) { bcnt = 0; int b = 1; if(!bits.empty()) { b = bits.front(); bits.pop_front(); } (port2 ? T.midi_rx2 : T.midi_rx) = b; }
		T.eval();
		if(T.running && !run) { run = true; printf("running at frame %llu, cycle %llu\n", (unsigned long long)frames, (unsigned long long)cyc); }
		if(T.program_no != prog) { prog = T.program_no; printf("frame %llu: program %d\n", (unsigned long long)frames, prog); }
		if((frames == 5000 || frames == 50000) && T.audio_strobe) { char n[11] = {}; for(int i = 0; i < 10; ++i) { const int b = 72 - 8 * i; n[i] = char(T.program_name[b / 32] >> (b % 32)); } printf("frame %llu: name '%s'\n", (unsigned long long)frames, n); }
		if(T.rom_bad) { puts("ROM rejected"); return 1; }
		static int nc = 0; if(T.cc_valid && ++nc <= 3) printf("controller %d = %d\n", T.cc_num, T.cc_val); if(frames == maxFrames - 1 && T.audio_strobe) printf("%d controllers shown\n", nc);
		if(T.audio_strobe)
		{
			wav.push_back(T.audio_l); wav.push_back(T.audio_r); ++frames;
			const int64_t g = int64_t(frames) - 26 - 5960;       // schedule of systb "mono", 26 frames start-up difference
			if(g >= 0 && g % 512 == 0 && !getenv_events)
			{
				const int k = int(g / 512);
				if(k == 0) send({0x90, 60, 100}); else if(k < 40) send({0xb0, 40, (k * 3) & 127}); else if(k == 40) send({0x80, 60, 0});
				else if(k == 60) send({0xc0, 3}); else if(k == 70) send({0x90, 48, 110}); else if(k == 74) send({55, 110});   // running status
				else if(k == 100) send({0x80, 48, 0}); else if(k == 101) send({0x80, 55, 0});
			}
		}
		T.step_valid = 0; T.demo_req = 0;
		// EVENTS=file: lines "frame demo | mode 0/1 | step n | midi hex bytes..." instead of the notes. WLOG=file: words for the DSP, see sim/sys/replay.cpp
		static std::ifstream ev(getenv("EVENTS") ? getenv("EVENTS") : "/dev/null"); static std::string line; static bool have = false; static FILE* wl = getenv("WLOG") ? fopen(getenv("WLOG"), "w") : nullptr;
		if(getenv_events && T.audio_strobe)
		{
			if(!have) have = bool(std::getline(ev, line));
			if(have) { std::istringstream is(line); uint64_t at; std::string c; int x; is >> at >> c; if(frames >= at) { have = false; if(c == "demo") T.demo_req = 1; else if(c == "mode") { is >> x; T.multi_mode = x; } else if(c == "step") { is >> x; T.step = uint8_t(x); T.step_valid = 1; } else while(is >> std::hex >> x) send({x}); } }
		}
		if(wl && T.rootp->virus_core__DOT__rx_wr) { static int fl = 0; const uint32_t d = T.rootp->virus_core__DOT__rx_data; if(d >> 24) fl = d & 3; else if(frames >= 2040) fprintf(wl, "%llu %d %06x\n", (unsigned long long)frames, fl, d); }
		if(getenv("STEPS") && T.audio_strobe)
		{
			// +1 +1 +1 +10 within one load, later bank, later -1 twice
			static const std::pair<uint64_t, int> st[] = {{8000, 1}, {8003, 1}, {8006, 1}, {8009, 10}, {16000, 128}, {24000, -1}, {24002, -1}};
			for(auto& s : st) if(frames == s.first) { T.step_valid = 1; T.step = uint8_t(s.second); }
			if(frames % 4000 == 3999) { char n[11] = {}; for(int i = 0; i < 10; ++i) { const int b = 72 - 8 * i; n[i] = char(T.program_name[b / 32] >> (b % 32)); } printf("frame %llu: %d '%s'\n", (unsigned long long)frames, T.program_no, n); }
		}
		tick();
	}
	FILE* o = fopen(argv[2], "wb"); const uint32_t n = wav.size() * 4;
	auto w32 = [&](uint32_t v) { fwrite(&v, 4, 1, o); }; auto w16 = [&](uint16_t v) { fwrite(&v, 2, 1, o); };
	fwrite("RIFF", 1, 4, o); w32(36 + n); fwrite("WAVEfmt ", 1, 8, o); w32(16); w16(3); w16(2); w32(46875); w32(46875 * 8); w16(8); w16(32); fwrite("data", 1, 4, o); w32(n);
	float pk = 0; for(int32_t v : wav) { const float x = float(int32_t(uint32_t(v) << 8) >> 8) / 8388608.0f; pk = std::max(pk, std::fabs(x)); fwrite(&x, 4, 1, o); }
	fclose(o); fflush(nullptr); printf("wrote %llu frames, peak %f\n", (unsigned long long)frames, pk); return 0;
}
