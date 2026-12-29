// What does the Microwave II / XT firmware use of the MC68331? usage: xt68k lower.bin upper.bin out_prefix
// Runs boot, notes, controllers, program changes, SysEx requests and multi mode; writes <prefix>_68k.txt: executed instructions (disassembled),
// mnemonic counts (68000 or CPU32/68020 only), peripheral registers with access sizes, interrupts, address ranges.
#include <cstdio>
#include <cstring>
#include <vector>
#include <map>
#include <set>
#include <string>
#include <fstream>
#include <algorithm>
#include <unistd.h>
#include "xtLib/xt.h"
#include "xtLib/xtHardware.h"
#include "synthLib/midiTypes.h"
#include "mc68k/mc68k.h"
#include "mc68k/cpuState.h"
extern "C" unsigned int m68k_disassemble(char* str_buff, unsigned int pc, unsigned int cpu_type);

static std::vector<uint64_t> pcCount(0x200000);
static std::map<std::tuple<uint32_t, uint32_t, bool>, uint64_t> periph;	// (addr, size, write)
static std::map<std::pair<int, int>, uint64_t> irqs;
static std::map<std::string, uint64_t> regions;
static bool g_dis = false; static m68ki_cpu_core* g_core;
static std::vector<uint8_t> g_ramUse(0x200);
static uint64_t nInstr;
static void onInstr(m68ki_cpu_core*, unsigned int pc) { ++pcCount[pc & 0x1fffff]; ++nInstr; }
static void onAccess(uint32_t a, uint32_t size, bool w, uint32_t v, bool imm)
{
	if(g_dis) return;
	a &= 0xffffff;
	const char* r;
	if(a < 0x20000) { r = imm ? "RAM fetch" : w ? "RAM write" : "RAM read"; g_ramUse[a >> 8] = 1;
		static int nhi = 0; if(a >= 0x10000 && !imm && nhi++ < 30) printf("RAM %05x %c %d %08x pc %06x\n", a, w ? 'w' : 'r', size, v, g_core ? m68k_get_reg(g_core, M68K_REG_PPC) : 0); }
	else if(a >= 0x100000 && a < 0x140000) r = imm ? "ROM fetch" : w ? "ROM/flash write" : "ROM read";
	else if((a & 0xfffff) >= 0xff000) { periph[{a & 0xfffff, size, w}]++; r = "peripheral"; }
	else if((a & 0xfffff) >= 0xfc000) { periph[{a & 0xfffff, size, w}]++; r = "HDI08 (fc000-fe007)"; }
	else { char b[64]; snprintf(b, 64, "other %06x", a & 0xfff000); r = b; regions[r]++; return; }
	regions[r]++;
}
static void onIrq(uint8_t l, uint8_t v) { irqs[{l, v}]++; }

int main(int n, char** v)
{
	if(n < 4) { puts("usage: xt68k lower.bin upper.bin out_prefix"); return 1; }
	auto rd = [](const char* f) { std::ifstream s(f, std::ios::binary); return std::vector<uint8_t>((std::istreambuf_iterator<char>(s)), {}); };
	auto a = rd(v[1]), b = rd(v[2]); std::vector<uint8_t> rom; for(size_t i = 0; i < a.size(); ++i) { rom.push_back(a[i]); rom.push_back(b[i]); }
	mc68k::g_accessHook = onAccess; mc68k::g_irqAckHook = onIrq;
	auto* xt = new xt::Xt(rom, "mw2");
	auto& uc = xt->getHardware()->getUC();
	m68k_set_instr_hook_callback(uc.getCpuState(), onInstr); g_core = uc.getCpuState();
	while(!xt->isBootCompleted()) xt->process(64);
	std::vector<uint8_t> rx;
	auto run = [&](double sec) { const int N = std::max(1, int(sec * 40000 / 64)); for(int k = 0; k < N; ++k) { xt->process(64); std::vector<uint8_t> m; xt->receiveMidi(m); rx.insert(rx.end(), m.begin(), m.end()); } };
	auto midi = [&](int x, int y, int z) { xt->sendMidiEvent(synthLib::SMidiEvent(synthLib::MidiEventSource::Host, x, y, z)); };
	auto sysex = [&](std::vector<uint8_t> s) { synthLib::SMidiEvent e(synthLib::MidiEventSource::Host); e.sysex.assign(s.begin(), s.end()); xt->sendMidiEvent(e); run(0.1); };
	run(2);
	for(int p : {0, 5, 40}) { midi(0xc0, p, 0); run(0.3); for(int k : {48, 55, 60, 64}) midi(0x90, k, 100); run(0.3); for(int cc = 1; cc < 128; cc += 3) midi(0xb0, cc, 90); run(0.3); midi(0xe0, 0, 100); run(0.2); for(int k : {48, 55, 60, 64}) midi(0x80, k, 0); run(0.3); }
	sysex({0xf0, 0x3e, 0x0e, 0x00, 0x00, 0x20, 0x00, 0xf7}); run(0.5);	// single request (edit buffer)
	sysex({0xf0, 0x3e, 0x0e, 0x00, 0x04, 0xf7}); run(0.3);	// global request
	sysex({0xf0, 0x3e, 0x0e, 0x00, 0x17, 0x01, 0xf7}); run(1);	// multi mode
	for(int i = 0; i < 4; ++i) { sysex({0xf0, 0x3e, 0x0e, 0x00, 0x21, (uint8_t)i, 7, 1, 0xf7}); sysex({0xf0, 0x3e, 0x0e, 0x00, 0x21, (uint8_t)i, 2, (uint8_t)(i + 1), 0xf7}); }
	for(int i = 0; i < 4; ++i) midi(0x90 | i, 60 + i * 3, 100); run(0.5); for(int i = 0; i < 4; ++i) midi(0x80 | i, 60 + i * 3, 0); run(0.3);
	sysex({0xf0, 0x3e, 0x0e, 0x00, 0x17, 0x00, 0xf7}); run(1);	// back to single mode
	printf("%llu instructions, %zu bytes MIDI out\n", (unsigned long long)nInstr, rx.size());

	std::string fn = std::string(v[3]) + "_68k.txt"; FILE* q = fopen(fn.c_str(), "w");
	g_dis = true;
	std::map<std::string, uint64_t> mn, mnFull; std::map<std::string, std::string> example;
	std::string dis; uint32_t lo = ~0u, hi = 0, ninstr = 0;
	for(uint32_t pc = 0; pc < 0x200000; ++pc) if(pcCount[pc]) {
		char buf[256]; m68k_disassemble(buf, pc, 5 /* M68K_CPU_TYPE_68020 */); std::string s = buf; std::string m = s.substr(0, s.find(' '));
		mn[m] += pcCount[pc]; ++ninstr; if(pc >= 0x100000) { lo = std::min(lo, pc); hi = std::max(hi, pc); }
		std::string ops = s.find(' ') == std::string::npos ? "" : s.substr(s.find(' ') + 1);
		// addressing mode classes
		std::string cls; for(size_t i = 0; i < ops.size(); ++i) { char c = ops[i]; if(c == '$') { cls += '#'; while(i + 1 < ops.size() && isxdigit(ops[i + 1])) ++i; } else if(isdigit(c) && i && (ops[i - 1] == 'D' || ops[i - 1] == 'A')) cls += 'n'; else cls += c; }
		const std::string key = m + " " + cls; if(!mnFull[key]) example[key] = s; mnFull[key] += pcCount[pc];
		char l[300]; snprintf(l, 300, "%06x %10llu  %s\n", pc, (unsigned long long)pcCount[pc], buf); dis += l;
	}
	fprintf(q, "== %u different instructions executed, ROM code %06x-%06x\n== mnemonics (executions)\n", ninstr, lo, hi);
	for(auto& [k, c] : mn) fprintf(q, "%-10s %llu\n", k.c_str(), (unsigned long long)c);
	fprintf(q, "== mnemonic + operand classes (# = number, n = register number), example\n");
	for(auto& [k, c] : mnFull) fprintf(q, "%-40s %10llu  %s\n", k.c_str(), (unsigned long long)c, example[k].c_str());
	fprintf(q, "== RAM pages of 256 bytes used:"); { int lo = -1; for(int i = 0; i <= 0x200; ++i) { const bool u = i < 0x200 && g_ramUse[i]; if(u && lo < 0) lo = i; if(!u && lo >= 0) { fprintf(q, " %05x-%05x", lo << 8, (i << 8) - 1); lo = -1; } } } fprintf(q, "\n");
	fprintf(q, "== regions\n"); for(auto& [k, c] : regions) fprintf(q, "%-24s %llu\n", k.c_str(), (unsigned long long)c);
	fprintf(q, "== peripheral accesses (address, size, r/w, count)\n"); for(auto& [k, c] : periph) fprintf(q, "%05x %u %c %llu\n", std::get<0>(k), std::get<1>(k), std::get<2>(k) ? 'w' : 'r', (unsigned long long)c);
	fprintf(q, "== interrupts (level, vector, count)\n"); for(auto& [k, c] : irqs) fprintf(q, "%d %02x %llu\n", k.first, k.second, (unsigned long long)c);
	fprintf(q, "== executed code\n%s", dis.c_str());
	fclose(q); printf("written %s\n", fn.c_str()); fflush(stdout); _exit(0);
}
