// mw_panel at 10 kHz: keys, dials with the firmware's readings, menu detection
#include <cstdio>
#include <cstring>
#include "Vmw_panel.h"
#include "verilated.h"
static Vmw_panel& T = *new Vmw_panel; static int sum[4], turns, progs, bad, n;
static void tick() { T.enc_taken = 0; const bool rd = ++n % 97 == 0; T.eval(); if(rd) { for(int i = 0; i < 4; ++i) sum[i] += int8_t(T.enc[i]); T.enc_taken = 15; } T.clk = 1; T.eval(); T.clk = 0; T.eval(); if(T.turn_valid) turns += int8_t(T.turn); }
static void run(int k) { while(k--) tick(); }
static void key(int c, bool d) { T.ps2_key = ((T.ps2_key & 1024) ^ 1024) | (d ? 512 : 0) | c; run(3); }
static void clr() { run(400); memset(sum, 0, sizeof sum); turns = progs = 0; }
static void chk(const char* t, bool ok) { bad += !ok; printf("%-56s %s\n", t, ok ? "ok" : "WRONG"); }
static void title(const char* s) { uint64_t v = 0; for(int i = 0; i < 5; ++i) v = v << 8 | uint8_t(s[i]); T.title = v; run(3); }
static void step(int s) { T.step = s; T.step_valid = 1; T.eval(); progs += T.prog_valid; tick(); T.step_valid = 0; tick(); }
int main()
{
	T.off = 1; run(5); T.off = 0; title("  Play");
	const int c[][2] = {{0x12, 1}, {0x59, 1}, {0x05, 2}, {0x06, 4}, {0x04, 8}, {0x0c, 16}, {0x03, 32}, {0x3c, 32}, {0x34, 128}, {0x2b, 256}, {0x44, 512}}; bool ok = true;
	for(auto& x : c) { key(x[0], true); ok &= T.buttons == x[1]; key(x[0], false); ok &= !T.buttons; } chk("every button key", ok);
	key(0x12, true); key(0x3c, true); chk("Shift + U together", T.buttons == 33); key(0x112, false); chk("extended code ignored", T.buttons == 33); T.off = 1; run(3); T.off = 0; run(3); chk("OSD opened: all released", !T.buttons); key(0x3c, false); key(0x12, false);
	const int up[] = {0x16, 0x1e, 0x26, 0x25}, dn[] = {0x15, 0x1d, 0x24, 0x2d}; ok = true;
	for(int i = 0; i < 4; ++i) for(int d = 0; d < 2; ++d) { clr(); key(d ? dn[i] : up[i], true); run(1000); key(d ? dn[i] : up[i], false); run(400); for(int k = 0; k < 4; ++k) ok &= sum[k] == (k == i ? d ? -1 : 1 : 0); ok &= !turns; } chk("dial keys: one step each, only the right dial", ok);
	clr(); key(0x16, true); run(14000); key(0x16, false); run(400); printf("   held for 1.4 s: %d steps\n", sum[0]); chk("held: repeats", sum[0] >= 29 && sum[0] <= 33);
	clr(); key(0x16, true); key(0x15, true); run(9000); chk("up and down together: stands still", sum[0] == 1); key(0x16, false); key(0x15, false);
	clr(); key(0x2e, true); run(100); key(0x2e, false); key(0x2c, true); key(0x2c, false); key(0x2c, true); key(0x2c, false); chk("big dial: 1 up, 2 down", turns == -1);
	clr(); step(1); step(10); chk("play page: program changes", progs == 2 && !turns); T.multi_mode = 1; clr(); step(10); step(-1); chk("multi mode: dial, whole steps", !progs && turns == 9); T.multi_mode = 0;
	for(auto t : {"  Dump", "  Rand", "  Reor", "  Init", " Store"}) { title(t); clr(); step(10); step(-1); step(-1); char b[80]; snprintf(b, 80, "\"%s\": dial, single steps", t); chk(b, !progs && turns == -1); }
	for(auto t : {" Cutoff", "Startw", " Octave", "F1 Cut", "[Dumpi", " Waldo"}) { title(t); clr(); step(1); ok &= progs == 1 && !turns; } chk("other pages: program changes", ok);
	puts(bad ? "FAILED" : "all OK"); return bad;
}
