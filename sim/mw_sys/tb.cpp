// Whole Microwave II core (rtl/mw/mw_core.sv) with the firmware: boot, LCD, MIDI in, audio out.
// usage: tb lower.bin upper.bin seconds out.wav [midi schedule: "t:b1,b2,b3 t:..." with t in seconds]
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cstdint>
#include <vector>
#include <string>
#include <fstream>
#include <deque>
#include <cmath>
#include "Vtop.h"
#include "Vtop___024root.h"
#include "verilated.h"

int main(int argc, char** argv)
{
	if(argc < 5) { puts("usage: tb lower.bin upper.bin seconds out.wav [schedule]"); return 1; }
	auto rd = [](const char* f) { std::ifstream s(f, std::ios::binary); return std::vector<uint8_t>((std::istreambuf_iterator<char>(s)), {}); };
	auto a = rd(argv[1]), b = rd(argv[2]);
	std::vector<uint8_t> rom; for(size_t i = 0; i < a.size(); ++i) { rom.push_back(a[i]); rom.push_back(b[i]); }
	const double secs = atof(argv[3]);
	// MIDI schedule
	std::deque<std::pair<double, uint8_t>> midi;
	if(argc > 5)
	{
		std::string s = argv[5]; size_t p = 0;
		while(p < s.size())
		{
			size_t e = s.find(' ', p); if(e == std::string::npos) e = s.size();
			std::string item = s.substr(p, e - p); p = e + 1;
			const auto c = item.find(':'); if(c == std::string::npos) continue;
			const double t = atof(item.substr(0, c).c_str());
			std::string bytes = item.substr(c + 1); size_t q = 0;
			while(q < bytes.size()) { size_t f = bytes.find(',', q); if(f == std::string::npos) f = bytes.size(); midi.push_back({t, (uint8_t)strtoul(bytes.substr(q, f - q).c_str(), nullptr, 16)}); q = f + 1; }
		}
	}
	Verilated::commandArgs(argc, argv);
	auto& T = *new Vtop;
	auto* R = T.rootp;
	T.clk = 0; T.rst = 1; T.rom_ack = 0; T.u_valid = 0; T.single = 0; T.multi = 0; T.step_valid = 0; T.knob_mode = getenv("KNOB") ? atoi(getenv("KNOB")) : 0;
	T.lcd_ra = 0;
	auto tick = [&] { T.clk = 1; T.eval(); T.clk = 0; T.eval(); };
	for(int i = 0; i < 10; ++i) tick();
	T.rst = 0;
	const uint64_t maxCyc = uint64_t(secs * 72e6);
	std::vector<int16_t> wav;
	uint64_t insn = 0, frames = 0, romWait = 0;
	std::string lastLcd;
	uint64_t nextMidi = 0;	// cycle at which the next byte may go (31250 baud: 2304 clocks per byte)
	for(uint64_t cyc = 0; cyc < maxCyc; ++cyc)
	{
		T.u_valid = 0; T.single = (cyc == 288000000) && getenv("SINGLE");
		if(!midi.empty() && cyc >= nextMidi && cyc >= uint64_t(midi.front().first * 72e6)) { T.u_valid = 1; T.u_data = midi.front().second; midi.pop_front(); nextMidi = cyc + 23040; }
		// ROM: 6 clocks per word
		T.rom_ack = 0;
		T.eval();
		if(T.rom_req) { if(++romWait >= 6) { const uint32_t ad = (T.rom_addr << 1) & 0x3ffff; T.rom_data = (rom[ad] << 8) | rom[ad + 1]; T.rom_ack = 1; romWait = 0; } }
		T.eval();
		static uint64_t idle = 0, lastInsn = 0, lastIdle = 0;
		if(T.dbg_insn) { ++insn; const uint32_t pc = T.dbg_pc & 0xffffff; if((pc >= 0x105abc && pc <= 0x105ac4) || (pc >= 0x1004b0 && pc <= 0x1004b4)) ++idle; }
		if(cyc % 72000000 == 71999999) { printf("second %.0f: %.2f M instructions, %.0f %% in the tick wait loops\n", cyc / 72e6, (insn - lastInsn) / 1e6, 100.0 * (idle - lastIdle) / std::max<uint64_t>(1, insn - lastInsn)); lastInsn = insn; lastIdle = idle; }
		if(T.dbg_bad) { printf("CPU: instruction not implemented at %06x\n", T.dbg_pc); break; }
		if(T.dbg_dsp_unimpl) { printf("DSP: instruction not implemented\n"); break; }
		static int ntx = 0, nrx = 0;
		if(T.fw_valid && getenv("FWLOG")) printf("%.3f s to firmware %02x\n", cyc / 72e6, T.fw_data);
		if(T.mo_valid && getenv("FWLOG")) printf("%.3f s MIDI out %02x\n", cyc / 72e6, T.mo_data);
		tick();
		if(T.audio_strobe)
		{
			++frames;
			auto s = [&](int i) { const uint32_t w = (uint32_t)((((__uint128_t)T.audio4[2] << 64) | ((__uint128_t)T.audio4[1] << 32) | T.audio4[0]) >> (24 * i)) & 0xffffff; return int16_t(int32_t(w << 8) >> 16); };
			wav.push_back(s(0)); wav.push_back(s(2));
		}
		if(cyc % 720000 == 0 || T.lcd_changed)
		{
			std::string l;
			for(int i = 0; i < 80; ++i) { T.lcd_ra = i; T.eval(); const char c = T.lcd_rd; l += (c >= 32 && c < 127) ? c : '.'; }
			if(l != lastLcd && cyc % 720000 == 0) { printf("%7.3f s LCD |%s|\n                |%s|\n", cyc / 72e6, l.substr(0, 40).c_str(), l.substr(40).c_str()); lastLcd = l; }
		}
		if(cyc % 7200000 == 0) { printf("%.2f s: %llu instructions, pc %06x, %llu audio frames, DSP %s\n", cyc / 72e6, (unsigned long long)insn, T.dbg_pc, (unsigned long long)frames,
			R->top__DOT__core__DOT__hdi__DOT__dsp_rst ? "in reset" : "running"); fflush(stdout); }
	}
	// WAV 16 bit stereo 40 kHz
	FILE* f = fopen(argv[4], "wb");
	auto w4 = [&](uint32_t x) { fwrite(&x, 4, 1, f); }; auto w2 = [&](uint16_t x) { fwrite(&x, 2, 1, f); };
	const uint32_t n = wav.size() * 2;
	fwrite("RIFF", 4, 1, f); w4(n + 36); fwrite("WAVEfmt ", 8, 1, f); w4(16); w2(1); w2(2); w4(40000); w4(160000); w2(4); w2(16); fwrite("data", 4, 1, f); w4(n);
	fwrite(wav.data(), 2, wav.size(), f); fclose(f);
	double e = 0; for(auto v : wav) e += double(v) * v; printf("end: %llu instructions, %llu frames, rms %.1f\n", (unsigned long long)insn, (unsigned long long)frames, wav.empty() ? 0 : sqrt(e / wav.size()));
	return 0;
}
