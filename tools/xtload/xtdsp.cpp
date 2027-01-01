// Records what the Microwave II DSP gets from the 68331 and what it sends back, so that the RTL DSP can be run alone (sim/mw_dsp).
// usage: xtdsp lower.bin upper.bin out_prefix [seconds]
// Key of every event: <sample> = number of calls of the sample routine ($0100) so far, <n> = instructions since that call (including it)
// outside of interrupts and outside of the wait loop ($0755-$075b, $06ab-$06b3), <w> = in the wait loop: its instructions so far (this one included), else 0. For words read and host
// commands taken in an interrupt the position is the one at which the interrupt was taken. Files:
//   <prefix>_boot.bin   P 0-$fff, X 0-$7ff, Y 0-$7ff (24 bit in 32 bit words) when the DSP starts, then the start address
//   <prefix>_host.txt   R <sample> <n> <w> <word>   word that the DSP read from HRX
//                       F <sample> <n> <w> <hf> host flags HF1:HF0 as the DSP saw them on its first HSR read after a change
//                       C <sample> <n> <w> <vec> host command interrupt taken
//                       N <sample> <n> <wc> <iters> check point: instructions of that sample, in the wait loop, times through the wait loop ($0755)
//                       T <sample> <n> <w> <word> word the DSP wrote to HTX
//   <prefix>_audio.bin  4 words per ESSI frame (the emulator's outputs 0-3)
//   <prefix>_mem.txt    address ranges the DSP touched, peripheral registers, interrupts
#include <cstdio>
#include <cstring>
#include <cmath>
#include <vector>
#include <map>
#include <set>
#include <atomic>
#include <algorithm>
#include <fstream>
#include <string>
#include <unistd.h>
#include "xtLib/xt.h"
#include "xtLib/xtHardware.h"
#include "synthLib/midiTypes.h"
#include "dsp56kEmu/dsp.h"

static dsp56k::DSP* D;
static FILE* g_host;
static uint64_t g_sample, g_instr;
static bool g_started; static uint32_t g_iters, g_wc; static int64_t g_n, g_intN; static bool g_w; static uint32_t g_intW; static uint64_t g_intK; static bool g_inInt;
static std::string g_prefix;
static uint32_t g_hf = 0xff;
static std::vector<uint8_t> g_acc[3];          // 1 read, 2 write, 4 low 16 bits written not zero
static std::vector<uint32_t> g_or(0x800000);
static std::vector<uint8_t> g_late(0x800000); static std::vector<uint32_t> g_orLate(0x800000);   // X/Y accessed after sample 200 (1 read, 2 write)
static std::map<uint32_t, std::pair<uint64_t, uint64_t>> g_periph;	// reads, writes
static std::map<uint32_t, std::set<uint32_t>> g_periphVals;
static std::map<uint32_t, uint64_t> g_irq;
static uint64_t g_outside; static uint32_t g_pc; static std::map<uint32_t, uint64_t> g_bootExtPc;

static void dumpBoot(dsp56k::DSP* d, uint32_t pc)
{
	FILE* f = fopen((g_prefix + "_boot.bin").c_str(), "wb");
	auto& m = d->memory();
	for(int a = 0; a < 3; ++a) for(uint32_t i = 0; i < (a ? 0x800u : 0x1000u); ++i) { const uint32_t v = m.get(static_cast<dsp56k::EMemArea>(a == 0 ? dsp56k::MemArea_P : a == 1 ? dsp56k::MemArea_X : dsp56k::MemArea_Y), i); fwrite(&v, 4, 1, f); }
	fwrite(&pc, 4, 1, f); fclose(f);
	printf("DSP starts at %06x\n", pc);
}
// position of the current access: inside an interrupt the one at which it was taken
static void pos(uint64_t& k, int64_t& n, uint32_t& w) { if(g_inInt) { k = g_intK; n = g_intN; w = g_intW; } else { k = g_sample; n = g_n; w = g_w ? g_wc : 0; } }
static void onExec(dsp56k::DSP* d, dsp56k::TWord pc)
{
	if(!g_started) { g_started = true; dumpBoot(d, pc); }
	++g_instr; g_pc = pc;
	const auto mode = d->getProcessingMode();
	g_inInt = mode == dsp56k::DSP::FastInterrupt || mode == dsp56k::DSP::LongInterrupt;
	if(g_inInt) return;
	if(pc == 0x100) { if(g_sample) fprintf(g_host, "N %llu %lld %u %x\n", (unsigned long long)g_sample, (long long)g_n, g_wc, g_iters); ++g_sample; g_n = 0; g_iters = 0; g_wc = 0; }
	if(pc == 0x755) ++g_iters;
	g_w = (pc >= 0x755 && pc <= 0x75b) || (pc >= 0x6ab && pc <= 0x6b3);
	if(!g_w) ++g_n;	// n counts this instruction
	else ++g_wc;
}
static int g_watchN = 0; static int64_t g_watch = getenv("WATCH") ? strtol(getenv("WATCH"), nullptr, 16) : -1;	// X address to log
static void onMem(dsp56k::EMemArea a, dsp56k::TWord ad, bool w, dsp56k::TWord v)
{
	if(a > 2) return;
	static const uint64_t fxFrom = getenv("FXLOG") ? strtoull(getenv("FXLOG"), nullptr, 10) : ~0ull;	// effects memory accesses from this sample on, for 19000 samples: <prefix>_fx.bin (sim/run_mw_fx.sh)
	if(a && ad >= 0x80000 && ad < 0x98000 && g_sample >= fxFrom && g_sample < fxFrom + 19000) { static FILE* lf = fopen((g_prefix + "_fx.bin").c_str(), "wb"); const uint32_t q[4] = {(uint32_t)g_sample, (uint32_t)g_n, ad - 0x80000, w ? 1u : 0u}; fwrite(q, 4, 4, lf); fflush(lf); }
	if(a == dsp56k::MemArea_X && (int64_t)ad == g_watch && g_watchN++ < 40) printf("WATCH x:%06x %c %06x pc %04x sample %llu\n", ad, w ? 'w' : 'r', w ? v : D->memory().get(dsp56k::MemArea_X, ad), g_pc, (unsigned long long)g_sample);
	if(ad >= 0xffff80) { auto& p = g_periph[(a << 24) | ad]; (w ? p.second : p.first)++; if(w && g_periphVals[(a << 24) | ad].size() < 16) g_periphVals[(a << 24) | ad].insert(v);
		if(w && a == dsp56k::MemArea_X && ad == 0xffffc7) { uint64_t k; int64_t nn; uint32_t ww; pos(k, nn, ww); fprintf(g_host, "T %llu %lld %d %06x\n", (unsigned long long)k, (long long)nn, ww, v); }
		return; }
	if(ad < g_acc[a].size()) { g_acc[a][ad] |= w ? 2 : 1; if(w && (v & 0xffff)) g_acc[a][ad] |= 4; if(w && a) g_or[ad] |= v; if(a && g_sample > 200) { g_late[ad] |= w ? 2 : 1; if(w) g_orLate[ad] |= v; } if(a && g_sample <= 200 && ad >= 0x20000) g_bootExtPc[(g_pc << 1) | w]++; } else ++g_outside;
}
static void onPeriphRead(dsp56k::EMemArea a, dsp56k::TWord ad, dsp56k::TWord v)
{
	if(a != dsp56k::MemArea_X) return;
	if(g_periphVals[(a << 24) | ad].size() < 16) g_periphVals[(a << 24) | ad].insert(v);
	uint64_t k; int64_t nn; uint32_t ww; pos(k, nn, ww);
	if(ad == 0xffffc6) fprintf(g_host, "R %llu %lld %d %06x\n", (unsigned long long)k, (long long)nn, ww, v);
	if(ad == 0xffffc3) { const uint32_t hf = (v >> 3) & 3; if(hf != g_hf) { g_hf = hf; fprintf(g_host, "F %llu %lld %d %x\n", (unsigned long long)k, (long long)nn, ww, hf); } }
}
static void onInterrupt(dsp56k::DSP*, dsp56k::TWord vec)
{
	++g_irq[vec];
	// taken between two instructions outside of interrupts (nested ones are not expected)
	if(!g_inInt) { g_intK = g_sample; g_intN = g_n; g_intW = g_w ? g_wc : 0; }
	if(vec >= 0x64) fprintf(g_host, "C %llu %lld %d %02x\n", (unsigned long long)g_intK, (long long)g_intN, g_intW, vec);
}

int main(int n, char** v)
{
	if(n < 4) { puts("usage: xtdsp lower.bin upper.bin out_prefix [seconds]"); return 1; }
	const double secs = n > 4 ? atof(v[4]) : 6;
	g_prefix = v[3];
	auto rd = [](const char* f) { std::ifstream s(f, std::ios::binary); return std::vector<uint8_t>((std::istreambuf_iterator<char>(s)), {}); };
	auto a = rd(v[1]), b = rd(v[2]); std::vector<uint8_t> rom; for(size_t i = 0; i < a.size(); ++i) { rom.push_back(a[i]); rom.push_back(b[i]); }
	for(auto& x : g_acc) x.resize(0x800000);
	g_host = fopen((g_prefix + "_host.txt").c_str(), "w");
	dsp56k::g_traceHooks.onExec = onExec; dsp56k::g_traceHooks.onMem = onMem; dsp56k::g_traceHooks.onPeriphRead = onPeriphRead; dsp56k::g_traceHooks.onInterrupt = onInterrupt;
	auto* xt = new xt::Xt(rom, "mw2"); D = &xt->getHardware()->getDSP().dsp();
	FILE* au = fopen((g_prefix + "_audio.bin").c_str(), "wb");
	double t = 0;
	auto run = [&](double sec) { const int N = std::max(1, int(sec * 40000 / 64)); for(int k = 0; k < N; ++k) { xt->process(64); t += 64 / 40000.0; auto& o = xt->getAudioOutputs(); for(int i = 0; i < 64; ++i) for(int c = 0; c < 4; ++c) { const uint32_t w = o[c][i] & 0xffffff; fwrite(&w, 4, 1, au); } } };
	auto midi = [&](int x, int y, int z) { xt->sendMidiEvent(synthLib::SMidiEvent(synthLib::MidiEventSource::Host, x, y, z)); };
	while(!xt->isBootCompleted()) xt->process(64);
	auto sysex = [&](std::vector<uint8_t> x) { synthLib::SMidiEvent e(synthLib::MidiEventSource::Host); e.sysex.assign(x.begin(), x.end()); xt->sendMidiEvent(e); run(0.05); };
	if(getenv("ONENOTE")) { run(4.2); midi(0x90, 60, 100); run(1.0); midi(0x80, 60, 0); run(0.5); fclose(au); fclose(g_host); printf("done\n"); fflush(stdout); _exit(0); }
	if(getenv("PROGS"))	// several program changes in a row: the firmware puts each sound's wavetable into the next of 8 banks ($20000 + n * $4000)
	{
		run(2.1); sysex({0xf0, 0x3e, 0x0e, 0x00, 0x17, 0x00, 0xf7}); run(0.1);	// without the mode dump (rtl/mw/mw_prog.sv sends it too) only bank 0 is used
		for(int p : {41, 5, 20, 12}) { midi(0xc0, p, 0); run(0.12); midi(0x90, 48, 110); midi(0x90, 67, 110); run(0.06); midi(0x80, 48, 0); midi(0x80, 67, 0); }
		run(0.1); fclose(au); fclose(g_host); printf("done\n"); fflush(stdout); _exit(0);
	}
	if(getenv("FX"))	// the effects that use the external memory, one after the other, with notes
	{
		run(2.1); sysex({0xf0, 0x3e, 0x0e, 0x00, 0x17, 0x00, 0xf7}); run(0.1); midi(0xc0, 5, 0); run(0.1);
		for(int f : {32, 33, 34, 6}) { midi(0x90, 48 + f % 7, 110); for(int q : {76, 81, 83}) sysex({0xf0, 0x3e, 0x0e, 0x00, 0x20, 0, 0, (uint8_t)q, uint8_t(q == 76 ? f : 90), 0xf7}); run(0.08); }
		fclose(au); fclose(g_host); printf("done\n"); fflush(stdout); _exit(0);
	}
	// schedule: boot, a chord, controller sweeps, program changes, more notes
	run(2.5);
	if(getenv("MULTI"))
	{
		// multi mode, 8 instruments with different sounds and all effect types, notes on all of them
		sysex({0xf0, 0x3e, 0x0e, 0x00, 0x17, 0x01, 0xf7}); run(1);
		const int progs[8] = {0, 5, 20, 40, 77, 100, 12, 60}, fx[8] = {1, 2, 4, 6, 7, 32, 33, 34};
		for(int i = 0; i < 8; ++i) { auto mp = [&](int idx, int val) { sysex({0xf0, 0x3e, 0x0e, 0x00, 0x21, (uint8_t)i, (uint8_t)idx, (uint8_t)val, 0xf7}); }; mp(0, 0); mp(1, progs[i]); mp(2, i + 1); mp(7, 1); }
		run(1);
		for(int i = 0; i < 8; ++i) sysex({0xf0, 0x3e, 0x0e, 0x00, 0x20, (uint8_t)i, 0, 76, (uint8_t)fx[i], 0xf7});
		for(int i = 0; i < 8; ++i) { midi(0x90 | i, 48 + i * 4, 100); midi(0x90 | i, 60 + i * 2, 100); }
		run(2);
		for(int i = 0; i < 8; ++i) sysex({0xf0, 0x3e, 0x0e, 0x00, 0x20, (uint8_t)i, 0, 81, 127, 0xf7});	// longest delay time
		run(2);
	}
	for(int k : {48, 55, 60, 64}) midi(0x90, k, 100);
	run(0.5);
	for(int i = 0; i < 40 && t < secs; ++i) { midi(0xb0, 74, (i * 3) & 127); run(0.02); }	// filter cutoff
	for(int k : {48, 55, 60, 64}) midi(0x80, k, 0);
	run(0.3);
	for(int p : {5, 40}) { if(t >= secs) break; midi(0xc0, p, 0); run(0.3); for(int k : {36, 60, 67, 72, 76}) midi(0x90, k, 110); run(0.6); for(int k : {36, 60, 67, 72, 76}) midi(0x80, k, 0); run(0.2); }
	if(t < secs) run(secs - t);
	fclose(au); fclose(g_host);
	{	// memory at the end, layout of tools/vatrace/dis: P, X, Y 0-$fff, then $20000-$3ffff
		FILE* f = fopen((g_prefix + "_end.bin").c_str(), "wb"); auto& m = D->memory();
		for(int ar = 0; ar < 3; ++ar) for(uint32_t i = 0; i < 0x1000; ++i) { const uint32_t w = m.get(ar == 0 ? dsp56k::MemArea_P : ar == 1 ? dsp56k::MemArea_X : dsp56k::MemArea_Y, i); fwrite(&w, 4, 1, f); }
		for(uint32_t i = 0x20000; i < 0x40000; ++i) { const uint32_t w = m.get(dsp56k::MemArea_Y, i); fwrite(&w, 4, 1, f); }
		fclose(f);
	}
	FILE* q = fopen((g_prefix + "_mem.txt").c_str(), "w");
	fprintf(q, "%llu instructions, %llu calls of $0100, %llu accesses outside of the memory\n", (unsigned long long)g_instr, (unsigned long long)g_sample, (unsigned long long)g_outside);
	for(int ar = 0; ar < 3; ++ar) { fprintf(q, "%c:", "PXY"[ar]); int st = -1, lu = -1; for(int i = 0; i < 0x800000; ++i) if(g_acc[ar][i] & 3) { if(st < 0) st = i; else if(i - lu > 0x100) { fprintf(q, " %x-%x", st, lu); st = i; } lu = i; } if(st >= 0) fprintf(q, " %x-%x", st, lu); fprintf(q, "\n");
		int low = 0; for(int i = 0x20000; i < 0x800000; ++i) if(g_acc[ar][i] & 4) { if(low++ < 8) fprintf(q, "  written with low 16 bits: %x\n", i); } fprintf(q, "  %d external words written with low 16 bits not 0\n", low); }
	fprintf(q, "X/Y pages of 4K words: words read, words written, OR of the written values, OR over the first 1K words\n");
	for(uint32_t pg = 0; pg < 0x800000; pg += 0x1000) { int r = 0, w = 0; uint32_t o = 0, o1 = 0; for(uint32_t i = pg; i < pg + 0x1000; ++i) { const int f = (g_acc[1][i] | g_acc[2][i]); r += (f & 1) != 0; w += (f & 2) != 0; o |= g_or[i]; if(i < pg + 0x400) o1 |= g_or[i]; } int lr = 0, lw = 0; uint32_t ol = 0; for(uint32_t i = pg; i < pg + 0x1000; ++i) { lr += (g_late[i] & 1) != 0; lw += (g_late[i] & 2) != 0; ol |= g_orLate[i]; }
		if(r || w) fprintf(q, "  %06x: %4d %4d %06x %06x, after sample 200: read %4d written %4d or %06x\n", pg, r, w, o, o1, lr, lw, ol); }
	fprintf(q, "external X/Y accesses up to sample 200 by pc\n"); for(auto& [k, c] : g_bootExtPc) fprintf(q, "  %04x %c %llu\n", k >> 1, (k & 1) ? 'w' : 'r', (unsigned long long)c);
	fprintf(q, "peripherals (space:address reads writes values)\n"); for(auto& [k, c] : g_periph) { fprintf(q, "%c:%06x %llu %llu", "PXY"[k >> 24], k & 0xffffff, (unsigned long long)c.first, (unsigned long long)c.second); for(auto x : g_periphVals[k]) fprintf(q, " %06x", x); fprintf(q, "\n"); }
	fprintf(q, "interrupts\n"); for(auto& [k, c] : g_irq) fprintf(q, "%02x %llu\n", k, (unsigned long long)c);
	fclose(q);
	printf("done, %.2f s, %llu samples\n", t, (unsigned long long)g_sample); fflush(stdout); _exit(0);
}
