// prog_buttons with CLK_HZ = 8000 (1 ms = 8 clocks)
#include <cstdio>
#include <vector>
#include "Vprog_buttons.h"
#include "verilated.h"
int main()
{
	auto& T = *new Vprog_buttons; int sum = 0, n = 0, bad = 0, banks = 0;
	auto run = [&](int ms) { for(int i = 0; i < ms * 8; ++i) { T.clk = 1; T.eval(); T.clk = 0; T.eval(); if(T.step_valid) { sum += int8_t(T.step); ++n; } banks += T.bank_next; T.osd_next = T.osd_prev = 0; } };
	auto key = [&](int code, bool p) { T.ps2_key = ((T.ps2_key ^ 0x400) & 0x400) | (p ? 0x200 : 0) | 0x100 | code; };
	auto check = [&](const char* t, int es, int en) { const bool ok = sum == es && n == en; bad += !ok; printf("%-52s sum %4d in %2d steps %s\n", t, sum, n, ok ? "ok" : "WRONG"); sum = n = 0; };
	T.rst = 1; run(2); T.rst = 0; run(5);
	key(0x74, 1); run(100); key(0x74, 0); run(50); check("key right, short", 1, 1);
	key(0x74, 1); T.joy = 1 << 4; run(100); key(0x74, 0); run(3); T.joy = 0; run(50); check("same key also mapped as joystick button", 1, 1);
	T.joy = 2; run(100); T.joy = 0; run(20); check("dpad left", -1, 1);
	T.joy = 1 << 6; run(60); T.joy = 0; run(20); T.joy = 1 << 7; run(60); T.joy = 0; run(20); check("+10 then -10", 0, 2);
	key(0x74, 1); run(40); key(0x74, 1); run(40); key(0x74, 0); run(20); check("keyboard repeats while held (no double count)", 1, 1);
	key(0x74, 1); run(1100); key(0x74, 0); run(300); check("held 1.1 s: first + repeats every 1/8 s after 0.5 s", 6, 6);
	key(0x32, 1); run(1500); key(0x32, 0); run(20); sum = banks; n = banks; check("bank key held: no repeat", 1, 1);
	T.osd_next = 1; run(10); T.osd_prev = 1; run(10); T.osd_prev = 1; run(10); check("OSD next, previous, previous", -1, 3);
	return bad;
}
