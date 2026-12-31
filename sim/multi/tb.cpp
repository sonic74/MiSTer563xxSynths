// Multi mode of virus_host.sv: runs a list of actions, prints all words for the DSP ("flags word") behind a line for each action. See check.py
// usage: tb boot.rom < actions    actions: mode 0|1, step n, demo, midi bytes(hex)..., wait ms
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <vector>
#include <sstream>
#include <iostream>
#include "Vvirus_host.h"
#include "verilated.h"
int main(int argc, char** argv)
{
	std::vector<uint32_t> rom(0x18000); FILE* f = fopen(argv[1], "rb"); if(!f || fread(rom.data(), 4, rom.size(), f) != rom.size()) return puts("bad rom"), 1; fclose(f); rom.resize(0x40000);
	const double HZ = 1e6; auto& T = *new Vvirus_host; int lat = 0, flags = 0, left = 0, ucount = 0; double fa = 0; uint64_t cyc = 0; std::deque<uint32_t> tx; std::vector<uint32_t> pre; std::deque<int> mq; T.demo_req = T.step_valid = T.save_req = 0;
	T.rst = 1; T.tx_empty = 1; srand(1); T.edit_part = T.edit_val = 0; T.mmy_count = 0; T.mbank_busy = 0; static uint8_t mb[256]; int sv = 0, slot = 0; bool isnew = false;   // multi bank: edit buffer, save
	auto cycle = [&] {
		T.rom_ack = 0; if(T.rom_req) { if(++lat == 4) { T.rom_ack = 1; T.rom_data = rom[T.rom_addr] & 0xffffff; lat = 0; } } else lat = 0;
		T.sx_ack = T.sx_req && cyc % 5 == 0; if(T.sx_ack) { uint32_t& w = rom[T.sx_addr >> 2]; const int s = 8 * (T.sx_addr & 3); w = (w & ~(255u << s)) | uint32_t(T.sx_data) << s; }   // received sounds
		T.frame = 0; fa += 46875 / HZ; if(fa >= 1) { fa -= 1; T.frame = 1; }
		T.rx_full = rand() % 8 == 0; T.tx_empty = tx.empty() || cyc % 3; T.tx_data = tx.empty() ? 0 : tx.front();
		T.midi_valid = 0; if(cyc % 50 == 0 && !mq.empty()) { T.midi_data = mq.front(); mq.pop_front(); T.midi_valid = 1; }
		T.eval(); if(T.tx_rd) tx.pop_front();
		if(T.rx_wr) { if(T.rx_data >> 24) flags = T.rx_data & 3; else { const uint32_t w = T.rx_data; if(T.running) printf("%d %06x\n", flags, w);
			if(flags == 2) { if(left) { pre.push_back(w); if(!--left && (pre[0] >> 16) < 6) { tx.push_back(0xf400f4); for(size_t i = 0; i < 86; ++i) tx.push_back(i > 5 && i < 40 ? 0x050505 : pre[i]); } } else if(w >> 20 == 1 && (w & 0xff) == 0) { left = 86; pre.clear(); } } } }   // answer with other contents: must not be taken for the multi
		const uint8_t q = mb[T.mb_raddr]; if(T.mb_wr) mb[T.mb_addr] = T.mb_data; if(T.msave) { sv = 200; isnew = T.msave_new; slot = isnew ? T.mmy_count : T.msave_slot; T.mbank_busy = 1; }
		T.msave_copied = sv == 100; T.msave_done = sv == 1; if(sv == 2) { if(isnew) { ++T.mmy_count; mb[11] = ' '; mb[12] = '0' + slot / 10; mb[13] = '0' + slot % 10; } for(int i = 0; i < 256; ++i) { uint32_t& w = rom[0x3d000 + slot * 86 + i / 3]; const int s = 16 - 8 * (i % 3); w = (w & ~(255u << s)) | mb[i] << s; } T.mbank_busy = 0; }
		T.msave_result = 0; T.msaved_slot = slot; T.msave_done_new = isnew; T.msave_digits = ('0' + slot / 10) << 8 | ('0' + slot % 10); if(sv) --sv;
		T.clk = 1; T.eval(); T.mb_q = q; T.clk = 0; T.eval(); ++cyc; };
	for(int i = 0; i < 10; ++i) cycle(); T.rst = 0; while(!T.running) cycle();
	std::string l; while(std::getline(std::cin, l))
	{
		printf("> %s\n", l.c_str()); std::istringstream is(l); std::string c; is >> c; int x = 0;
		if(c == "mode") { is >> x; T.multi_mode = x; } else if(c == "step") { is >> x; T.step = x; T.step_valid = 1; cycle(); T.step_valid = 0; } else if(c == "demo") { T.demo_req = 1; cycle(); T.demo_req = 0; }
		else if(c == "edit") { is >> x; T.edit_part = x; is >> x; T.edit_val = x; for(int i = 0; i < 50; ++i) cycle(); } else if(c == "bank") { T.bank_next = 1; cycle(); T.bank_next = 0; } else if(c == "save") { T.save_req = 1; cycle(); T.save_req = 0; } else if(c == "buffer") for(int i = 0; i < 256; ++i) printf("9 %06x\n", mb[i]);
		else if(c == "midi") { while(is >> std::hex >> x) mq.push_back(x); } else if(c == "wait") { is >> x; for(uint64_t e = cyc + uint64_t(x * HZ / 1000); cyc < e;) cycle(); }
		std::string nm; for(int i = 0; i < 10; ++i) { const int b = 72 - 8 * i; nm += char(T.program_name[b / 32] >> (b % 32)); }
		std::string en; for(int i = 0; i < 10; ++i) { const int b = 72 - 8 * i; en += char(T.ed_name[b / 32] >> (b % 32)); }
		printf("= multi %d no %d program %d demo %d name '%s' edited %d part sound %d '%s' value %d\n", T.multi, T.multi_no, T.program_no, T.demo, nm.c_str(), T.medited, T.ed_no, en.c_str(), T.ed_cur);
	}
	return 0;
}
