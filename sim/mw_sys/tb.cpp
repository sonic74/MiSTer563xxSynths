// Whole Microwave II core (rtl/mw/mw_core.sv) with the firmware: boot, LCD, MIDI in, audio out.
// usage: tb lower.bin upper.bin seconds out.wav [midi schedule: "t:b1,b2,b3 t:..." with t in seconds]
#include <algorithm>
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
	T.clk = 0; T.rst = 1; T.DDRAM_BUSY = 0; T.DDRAM_DOUT_READY = 0; T.u_valid = 0; T.single = 0; T.multi = 0; T.step_valid = 0; T.knob_mode = getenv("KNOB") ? atoi(getenv("KNOB")) : 0;
	T.lcd_ra = 0; T.rom_loaded = 0; T.save = 0; T.demo = 0; T.img_mounted = 0; T.img_size = 0; T.sd_ack = 0; T.sd_buff_wr = 0;
	auto tick = [&] { T.clk = 1; T.eval(); T.clk = 0; T.eval(); };
	for(int i = 0; i < 10; ++i) tick();
	T.rst = 0; T.rom_loaded = 1;
	// SAV=file: sound file (created with zeros if missing), written back at the end; SAVE=seconds: "Save sound"
	std::vector<uint8_t> sav; const char* savfn = getenv("SAV"); const double saveAt = getenv("SAVE") ? atof(getenv("SAVE")) : 1e9;
	if(savfn) { sav.assign(98816, 0); if(FILE* f = fopen(savfn, "rb")) { sav.resize(fread(sav.data(), 1, sav.size(), f)); fclose(f); } }
	int sdst = 0, sdw = 0, sdi = 0, sdop = 0, sdWrites = 0;
	const uint64_t maxCyc = uint64_t(secs * 72e6);
	std::vector<int16_t> wav;
	uint64_t insn = 0, frames = 0, romWait = 0;
	std::string lastLcd;
	uint64_t nextMidi = 0;	// cycle at which the next byte may go (31250 baud: 2304 clocks per byte)
	for(uint64_t cyc = 0; cyc < maxCyc; ++cyc)
	{
		T.u_valid = 0; T.single = (cyc == 288000000) && getenv("SINGLE");
		if(!midi.empty() && cyc >= nextMidi && cyc >= uint64_t(midi.front().first * 72e6)) { T.u_valid = 1; T.u_data = midi.front().second; midi.pop_front(); nextMidi = cyc + 23040; }
		// MULTI=seconds: multi mode from then on; STEPS="seconds:steps ...": program keys
		static const double multiAt = getenv("MULTI") ? atof(getenv("MULTI")) : 1e9; T.multi_mode = cyc >= uint64_t(multiAt * 72e6); T.multi = cyc == uint64_t(multiAt * 72e6);
		static std::vector<std::pair<uint64_t, int>> steps = [] { std::vector<std::pair<uint64_t, int>> r; if(const char* d = getenv("STEPS")) { double x; int s, c; while(sscanf(d, " %lf:%d%n", &x, &s, &c) == 2) { r.push_back({uint64_t(x * 72e6), s}); d += c; } } return r; }();
		T.step_valid = 0; for(auto& x : steps) if(cyc == x.first) { T.step_valid = 1; T.step = uint8_t(x.second); printf("%.3f s STEP %d\n", cyc / 72e6, x.second); }
		T.save = cyc == uint64_t(saveAt * 72e6);
		// KEYS="seconds:code:milliseconds ..." (code hexadecimal, PS/2): keys of the front panel
		static std::vector<std::pair<uint64_t, int>> keys = [] { std::vector<std::pair<uint64_t, int>> r; if(const char* d = getenv("KEYS")) { double x; int s, m, c; while(sscanf(d, " %lf:%x:%d%n", &x, &s, &m, &c) == 3) { r.push_back({uint64_t(x * 72e6), s | 512}); r.push_back({uint64_t((x + m / 1000.) * 72e6), s}); d += c; } } return r; }();
		for(auto& x : keys) if(cyc == x.first) { T.ps2_key = ((T.ps2_key & 1024) ^ 1024) | x.second; printf("%.3f s KEY %02x %s\n", cyc / 72e6, x.second & 255, x.second & 512 ? "down" : "up"); }
		// DEMO="seconds seconds ...": demo song on / off
		static std::vector<uint64_t> demoAt = [] { std::vector<uint64_t> r; if(const char* d = getenv("DEMO")) for(char* e; ; d = e) { const double x = strtod(d, &e); if(e == d) break; r.push_back(uint64_t(x * 72e6)); } return r; }();
		T.demo = 0; for(auto x : demoAt) T.demo |= cyc == x;
		static bool demoOn = false; if(demoOn != bool(T.demo_on)) { demoOn = T.demo_on; printf("%.3f s DEMO %s\n", cyc / 72e6, demoOn ? "on" : "off"); fflush(stdout); }
		T.img_mounted = savfn && cyc >= 2000 && cyc < 2100; T.img_size = sav.size();
		// SD card, about 0.6 ms per block
		T.sd_buff_wr = 0;
		switch(sdst) {
		case 0: if(T.sd_rd || T.sd_wr) { sdop = T.sd_wr; sdw = 30000; sdst = 1; } break;
		case 1: if(!--sdw) { T.sd_ack = 1; T.sd_buff_addr = 0; sdi = 0; sdst = 2; sdw = 30; } break;
		case 2: if(--sdw == 10 && !sdop) { T.sd_buff_dout = sav[T.sd_lba * 512 + sdi]; T.sd_buff_wr = 1; }
			if(sdw == 5 && sdop) sav[T.sd_lba * 512 + sdi] = T.sd_buff_din;
			if(sdw == 0) { sdw = 24; if(++sdi == 512) { T.sd_ack = 0; sdWrites += sdop; sdst = 0; } else T.sd_buff_addr = sdi; } break;
		}
		{ static const char* en[] = {"sound file loaded", "new sound file", "saved on the card", "wrong file", "no file", "card error", "multi mode", "not saved", "dump sent to the firmware"};
		  for(int i = 0; i < 9; ++i) if(T.ev >> i & 1) printf("%.3f s EVENT %s (%d blocks written so far)\n", cyc / 72e6, en[i], sdWrites); }
		// DDR3: a read of 8 bytes answers after DDRLAT clocks (one at a time)
		static const int ddrLat = getenv("DDRLAT") ? atoi(getenv("DDRLAT")) : 16;
		static int ddrCnt = -1, ddrN = 0; static uint32_t ddrA = 0; static std::vector<uint8_t> fxm(0x80000, 0);   // firmware at 0, effects memory at $100000
		T.DDRAM_DOUT_READY = 0;
		if(ddrCnt > 0 && --ddrCnt == 0) {
			uint64_t d = 0; for(int i = 0; i < 8; ++i) d |= uint64_t((ddrA >> 17) & 1 ? fxm[(ddrA * 8 + i) & 0x7ffff] : rom[(ddrA * 8 + i) & 0x3ffff]) << (8 * i);
			T.DDRAM_DOUT = d; T.DDRAM_DOUT_READY = 1; ++ddrA; ddrCnt = --ddrN ? 1 : -1;
		}
		T.eval();
		// where the CPU's clocks go
		static uint64_t st[8] = {}, lastSt[8] = {}, romAcc = 0, romMiss = 0;
		{
			const bool act = R->top__DOT__core__DOT__bus_req && !R->top__DOT__core__DOT__bus_ack;
			int k = 0;	// 0 no access, 1 ROM hit, 2 ROM miss, 3 RAM, 4 other
			if(act) { if(R->top__DOT__core__DOT__is_rom) k = R->top__DOT__rom__DOT__waiting ? 2 : 1; else if(R->top__DOT__core__DOT__is_ram) k = 3; else k = 4; }
			++st[k];
			if(R->top__DOT__rom_ack) ++romAcc;
		}
		if(cyc % 72000000 == 71999999) {
			uint64_t d[5]; uint64_t tot = 0; for(int i = 0; i < 5; ++i) { d[i] = st[i] - lastSt[i]; tot += d[i]; lastSt[i] = st[i]; }
			printf("  clocks: no access %.1f %%, ROM hit %.1f %%, ROM miss %.1f %%, RAM %.1f %%, peripherals %.1f %%; words through the cache %llu, misses %llu (%.1f %%)\n",
				100.0 * d[0] / tot, 100.0 * d[1] / tot, 100.0 * d[2] / tot, 100.0 * d[3] / tot, 100.0 * d[4] / tot, (unsigned long long)romAcc, (unsigned long long)romMiss, 100.0 * romMiss / std::max<uint64_t>(1, romAcc));
			romAcc = 0; romMiss = 0;
		}
		// idle: loops waiting for the timer tick (only used while booting); loops: passes of the main loop $10051c, which polls the MIDI
		// queue all the time (about 107 instructions when there is nothing to do): the more passes, the less load
		static uint64_t idle = 0, lastInsn = 0, lastIdle = 0, loops = 0, lastLoops = 0;
		// profile from PROF seconds on: clocks per instruction class and per CPU state
		static const double profFrom = getenv("PROF") ? atof(getenv("PROF")) : 1e9;
		static uint64_t opClk[128] = {}, opCnt[128] = {}, stClk[64] = {}, irClk[65536] = {}, irCnt[65536] = {}, sinceInsn = 0;
		static uint64_t pcCnt[1 << 17] = {};	// ROM instructions by address
		if(cyc >= profFrom * 72e6) {
			++sinceInsn; ++stClk[R->top__DOT__core__DOT__cpu__DOT__st & 63];
			if(T.dbg_insn) { const int o = R->top__DOT__core__DOT__cpu__DOT__op & 127; const int ir = R->top__DOT__core__DOT__cpu__DOT__IR & 0xffff;
				opClk[o] += sinceInsn; ++opCnt[o]; irClk[ir] += sinceInsn; ++irCnt[ir]; sinceInsn = 0; if((T.dbg_pc >> 18) == 4) ++pcCnt[(T.dbg_pc & 0x3ffff) >> 1]; }
		}
		if(cyc == maxCyc - 1 && profFrom < 1e8) {
			static const char* stn[] = {"RESET","BOUND","FETCH","DECODE","EXEC","EA","EA_EXT","EA_IX","EA_BD","EA_ABSL","EA_IMM","BUS","EXC","DIV","STOP","HALT","DEC2","SHIFT"};
			static const char* opn[] = {"BAD","ILLEGAL","LINEA","LINEF","PRIV","BIT","MOVEP","IMM","IMMCCR","IMMSR","MOVES","CHK2","MOVE","MOVEA","UNARY","MOVEFSR","MOVEFCCR","MOVETCCR","MOVETSR","CHK","LEA","NBCD","SWAP","PEA","EXT","MOVEM","TST","TAS","MULL","DIVL","TRAP","LINK","UNLK","MOVEUSP","RESET","NOP","STOP","RTE","RTD","RTS","TRAPV","RTR","MOVEC","JSR","JMP","ADDQ","SCC","DBCC","TRAPCC","BCC","MOVEQ","ALU","ALUA","ADDX","BCD","CMPM","MULW","DIVW","EXG","SHR","SHM","TBL","LPSTOP"};
			uint64_t tot = 0; for(int i = 0; i < 64; ++i) tot += stClk[i];
			printf("PROFILE states:"); for(int i = 0; i < 18; ++i) if(stClk[i]) printf(" %s %.1f%%", stn[i], 100.0 * stClk[i] / tot); printf("\n");
			std::vector<int> o; for(int i = 0; i < 63; ++i) if(opCnt[i]) o.push_back(i);
			std::sort(o.begin(), o.end(), [&](int a, int b) { return opClk[a] > opClk[b]; });
			for(int i : o) printf("PROFILE op %-8s %5.1f%% of clocks, %9llu times, %.1f clocks each\n", opn[i], 100.0 * opClk[i] / tot, (unsigned long long)opCnt[i], double(opClk[i]) / opCnt[i]);
			// hottest code, and all of it as address:count for comparisons (PCDUMP=file)
			std::vector<int> pcs; for(int i = 0; i < 1 << 17; ++i) if(pcCnt[i]) pcs.push_back(i);
			if(getenv("PCDUMP")) { FILE* f = fopen(getenv("PCDUMP"), "w"); for(int i : pcs) fprintf(f, "%06x %llu\n", 0x100000 + i * 2, (unsigned long long)pcCnt[i]); fclose(f); }
			std::sort(pcs.begin(), pcs.end(), [&](int a, int b) { return pcCnt[a] > pcCnt[b]; });
			for(int k = 0; k < 20 && k < (int)pcs.size(); ++k) printf("PROFILE pc %06x %llu times\n", 0x100000 + pcs[k] * 2, (unsigned long long)pcCnt[pcs[k]]);
			std::vector<int> ir; for(int i = 0; i < 65536; ++i) if(irCnt[i]) ir.push_back(i);
			std::sort(ir.begin(), ir.end(), [&](int a, int b) { return irClk[a] > irClk[b]; });
			for(int k = 0; k < 40 && k < (int)ir.size(); ++k) printf("PROFILE opcode %04x %5.1f%% of clocks, %9llu times, %.1f clocks each\n", ir[k], 100.0 * irClk[ir[k]] / tot, (unsigned long long)irCnt[ir[k]], double(irClk[ir[k]]) / irCnt[ir[k]]);
		}
		if(T.dbg_insn) { ++insn; const uint32_t pc = T.dbg_pc & 0xffffff; if((pc >= 0x105abc && pc <= 0x105ac4) || (pc >= 0x1004b0 && pc <= 0x1004b4)) ++idle; if(pc == 0x106498) ++loops; }
		if(cyc % 72000000 == 71999999) { printf("second %.0f: %.2f M instructions, %.0f %% in the boot wait loops, %llu main loop passes (%.0f %% of the instructions if empty)\n", cyc / 72e6, (insn - lastInsn) / 1e6, 100.0 * (idle - lastIdle) / std::max<uint64_t>(1, insn - lastInsn), (unsigned long long)(loops - lastLoops), 107 * 100.0 * (loops - lastLoops) / std::max<uint64_t>(1, insn - lastInsn)); lastInsn = insn; lastIdle = idle; lastLoops = loops; }
		if(T.dbg_bad) { printf("CPU: instruction not implemented at %06x\n", T.dbg_pc); break; }
		if(T.dbg_dsp_unimpl) { printf("DSP: instruction not implemented\n"); break; }
		static int ntx = 0, nrx = 0;
		if(T.fw_valid && getenv("FWLOG")) printf("%.3f s to firmware %02x\n", cyc / 72e6, T.fw_data);
		if(T.mo_valid && getenv("FWLOG")) printf("%.3f s MIDI out %02x\n", cyc / 72e6, T.mo_data);
		tick();
		if(T.DDRAM_RD && ddrCnt < 0) { ddrA = T.DDRAM_ADDR & 0x3ffff; ddrN = T.DDRAM_BURSTCNT; ddrCnt = ddrLat; romMiss += !(ddrA >> 17); }
		if(T.DDRAM_WE) { const bool fx = (T.DDRAM_ADDR >> 17) & 1; const uint32_t w = (T.DDRAM_ADDR & (fx ? 0xffff : 0x7fff)) * 8; for(int i = 0; i < 8; ++i) if(T.DDRAM_BE >> i & 1) (fx ? fxm : rom)[w + i] = T.DDRAM_DIN >> (8 * i); }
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
	if(savfn) { FILE* f = fopen(savfn, "wb"); fwrite(sav.data(), 1, sav.size(), f); fclose(f); printf("%d blocks written to %s\n", sdWrites, savfn); }
	// WAV 16 bit stereo 40 kHz
	FILE* f = fopen(argv[4], "wb");
	auto w4 = [&](uint32_t x) { fwrite(&x, 4, 1, f); }; auto w2 = [&](uint16_t x) { fwrite(&x, 2, 1, f); };
	const uint32_t n = wav.size() * 2;
	fwrite("RIFF", 4, 1, f); w4(n + 36); fwrite("WAVEfmt ", 8, 1, f); w4(16); w2(1); w2(2); w4(40000); w4(160000); w2(4); w2(16); fwrite("data", 4, 1, f); w4(n);
	fwrite(wav.data(), 2, wav.size(), f); fclose(f);
	double e = 0; for(auto v : wav) e += double(v) * v; printf("end: %llu instructions, %llu frames, rms %.1f\n", (unsigned long long)insn, (unsigned long long)frames, wav.empty() ? 0 : sqrt(e / wav.size()));
	return 0;
}
