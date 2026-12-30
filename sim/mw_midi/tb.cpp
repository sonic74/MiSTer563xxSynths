// mw_midi: when the edit buffer is requested, and that the knob modes work with the answer (a small stand-in for the firmware)
#include <cstdio>
#include <string>
#include <vector>
#include "Vmw_midi.h"
#include "verilated.h"
int main()
{
	auto& T = *new Vmw_midi;
	const std::vector<uint8_t> REQ = {0xf0, 0x3e, 0x0e, 0x00, 0x00, 0x20, 0x00, 0xf7};
	std::vector<uint8_t> fw, out, ans; size_t ap = 0; uint64_t cyc = 0, next = 0; int reqs = 0, errs = 0; int value = 100;
	T.rst = 1; T.in_valid = T.fw_tx_valid = T.step_valid = T.bank_next = T.single = T.multi = T.channel = T.knob_mode = 0;
	auto tick = [&] {
		T.fw_tx_valid = 0;
		if(ap < ans.size() && cyc >= next) { T.fw_tx_valid = 1; T.fw_tx_data = ans[ap++]; next = cyc + 2000; }
		T.clk = 1; T.eval(); T.clk = 0; T.eval(); ++cyc;
		if(T.out_valid) out.push_back(T.out_data);
		if(T.fw_valid)
		{
			fw.push_back(T.fw_data);
			if(fw.size() >= 8 && std::vector<uint8_t>(fw.end() - 8, fw.end()) == REQ)
			{
				++reqs; ans = {0xf0, 0x3e, 0x0e, 0x00, 0x10, 0x20, 0x00}; for(int i = 0; i < 256; ++i) ans.push_back(value); ans.push_back(0); ans.push_back(0xf7); ap = 0;
			}
		}
	};
	auto run = [&](double s) { for(uint64_t n = uint64_t(s * 72e6); n; --n) tick(); };
	auto send = [&](std::vector<uint8_t> m) { for(auto b : m) { T.in_valid = 1; T.in_data = b; tick(); T.in_valid = 0; for(int i = 0; i < 23040; ++i) tick(); } };
	auto check = [&](const char* n, int want) { const bool ok = reqs == want && out.empty(); printf("%-52s %d requests, %zu bytes to MIDI out  %s\n", n, reqs, out.size(), ok ? "OK" : "FAILED"); errs += !ok; reqs = 0; out.clear(); fw.clear(); };
	for(int i = 0; i < 10; ++i) tick(); T.rst = 0;
	T.knob_mode = 1; run(0.5); T.knob_mode = 0; run(0.5); T.knob_mode = 1; run(0.5); check("mode switched during the first 5 s", 0);
	T.knob_mode = 0; run(4); check("direct: start", 0);
	send({0xc0, 5}); run(0.2); send({0xb0, 32, 1, 0xc0, 6}); run(0.2); check("direct: program changes, bank select", 0);
	T.knob_mode = 1; run(0.2); check("direct -> no jump", 1);
	send({0xc0, 7}); run(0.2); check("no jump: program change", 1);
	T.knob_mode = 2; run(0.2); check("no jump -> relative", 0);
	fw.clear(); send({0xb0, 74, 1}); run(0.01);
	{ const bool ok = fw.size() == 3 && fw[2] == value + 1; printf("%-52s value %d expected %d  %s\n", "relative: cutoff +1 on the value from the dump", fw.size() == 3 ? fw[2] : -1, value + 1, ok ? "OK" : "FAILED"); errs += !ok; }
	fw.clear(); T.knob_mode = 0; run(0.2); check("relative -> direct", 0);
	send({0xc0, 8}); run(0.02); T.knob_mode = 3; run(0.2); check("direct: program change, then a mode at once", 1);
	send({0xc0, 9}); run(0.02); T.knob_mode = 0; run(0.2); check("relative: program change, then direct at once", 0);
	// restart with a mode already chosen (as from the settings file)
	T.rst = 1; T.knob_mode = 1; tick(); T.rst = 0; run(4.9); check("no jump: before 5 s", 0); run(0.3); check("no jump: 5 s after the start", 1);
	printf("%s\n", errs ? "FAILED" : "all OK"); return errs != 0;
}
