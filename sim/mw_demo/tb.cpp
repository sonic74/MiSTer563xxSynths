// mw_demo against a simple model of the front panel (display 0.3 s late, dial steps, song starts when 003 is reached by turning)
#include <cstdio>
#include <cstring>
#include <cstdlib>
#include <algorithm>
#include <string>
#include "Vmw_demo.h"
#include "verilated.h"
static Vmw_demo T; static long cyc = 0; static bool demo, song; static int multi, shown, lag, songLeft, prevb, modes, progs, singles, multis; static bool inMulti;
static void lcd() { std::string s = song && lag == 0 ? "aeXT" : !demo ? "PA00" : !inMulti ? "D A0" : "D"; if(s == "D") { char b[8]; snprintf(b, 8, "D%03d", shown); s = b; } T.lcd = uint32_t(uint8_t(s[0])) << 24 | uint8_t(s[1]) << 16 | uint8_t(s[2]) << 8 | uint8_t(s[3]); }
static void tick(bool tg = false, bool other = false)
{
	T.toggle = tg; T.other = other; T.dial_taken = 0;
	if(cyc % 200 == 0) { if(T.dial && !song && demo && inMulti) { multi += int8_t(T.dial); if(multi < 1) multi = 1; lag = 3000; if(multi == 3) { song = true; } } T.dial_taken = 1; }
	const int b = T.buttons; if((b & 64) && !(prevb & 64) && (b & 1)) { demo = !demo; song = false; if(!demo) inMulti = false; lag = 0; } prevb = b;
	if(lag && !--lag) shown = multi;
	if(song && lag == 0 && songLeft && !--songLeft) song = false;
	if(T.multi) { inMulti = true; ++multis; shown = multi; } if(T.single) { inMulti = false; ++singles; } progs += T.prog;
	lcd(); T.clk = 1; T.eval(); T.clk = 0; T.eval(); ++cyc;
}
static int bad = 0;
static void go(const char* n, int start, bool mm, int stopAt, int kind, int length, bool expectSong)
{
	T.rst = 1; demo = song = inMulti = false; multi = shown = start; lag = 0; songLeft = length; singles = multis = progs = 0; T.multi_mode = mm; T.ready = 1; for(int i = 0; i < 5; ++i) tick(); T.rst = 0;
	tick(true); bool played = false; long c = 0; for(; c < 10000L * 200 && T.on; ++c) { tick(c == stopAt && kind == 0, c == stopAt && kind == 1); played |= song; }
	const bool ok = !T.on && !demo && !T.buttons && played == expectSong && singles == !mm && multis == 1 + mm && progs == !mm;
	printf("%-44s %6.1f s, song %-3s single %d multi %d program %d  %s\n", n, c / 1e4, played ? "yes" : "no", singles, multis, progs, ok ? "OK" : "WRONG"); bad += !ok;
}
int main()
{
	go("multi 002, stopped after 10 s", 2, false, 100000, 0, 0, true); go("multi 001, program change", 1, false, 100000, 1, 0, true); go("already at 003", 3, false, 100000, 0, 0, true);
	go("multi 020", 20, false, 300000, 0, 0, true); go("multi 128", 128, false, 1200000, 0, 0, true); go("song ends", 2, false, -1, 0, 150000, true); go("back to multi mode", 2, true, 100000, 0, 0, true);
	go("stopped during the start (0.1 s)", 2, false, 1000, 0, 0, false); go("stopped in the mode change", 2, false, 12000, 1, 0, false);
	// program keys in multi mode: random steps at random times, also while the dial is being read; the multi number must follow exactly
	T.rst = 1; for(int i = 0; i < 5; ++i) tick(); T.rst = 0; T.multi_mode = 1; T.ready = 1; long want = 0, got = 0, maxd = 0; srand(1);
	for(int i = 0; i < 2000000; ++i)
	{
		T.turn_valid = rand() % 300 == 0; const int d[] = {1, -1, 10, -10}; const int s = d[rand() & 3]; T.turn = uint8_t(s); if(T.turn_valid) want += s;
		T.dial_taken = i % 200 == 0; if(T.dial_taken) got += int8_t(T.dial); maxd = std::max(maxd, labs(want - got)); T.clk = 1; T.eval(); T.clk = 0; T.eval();
	}
	T.turn_valid = 0; for(int i = 0; i < 1000; ++i) { T.dial_taken = i % 200 == 0; if(T.dial_taken) got += int8_t(T.dial); T.clk = 1; T.eval(); T.clk = 0; T.eval(); }
	printf("dial by keys: wanted %ld, turned %ld  %s\n", want, got, want == got && !T.on ? "OK" : "WRONG"); bad += want != got || T.on;
	T.ready = 0; for(int i = 0; i < 5; ++i) tick(); tick(true); for(int i = 0; i < 5000; ++i) tick(); printf("firmware not started: %s\n", T.on ? "WRONG" : "OK"); bad += T.on;
	puts(bad ? "FAILED" : "all OK"); return bad != 0;
}
