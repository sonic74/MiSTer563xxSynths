// Lockstep test of the CPU32 core (rtl/cpu32) against Musashi running the Microwave II firmware in gearmulator.
// usage: mwcpu lower.bin upper.bin <instructions> [seconds of MIDI schedule]
// The emulator runs in its own threads and streams, per instruction, the registers before it, its memory accesses and the
// interrupts it takes. The RTL core gets instruction words from the ROM image and a copy of the RAM; every data access is compared
// with the emulator's (address, size, direction, written value) and reads return the emulator's value. Interrupts are given to
// the RTL core where the emulator took them. Registers are compared at the start of every instruction.
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
#include <deque>
#include <mutex>
#include <condition_variable>
#include <thread>
#include <atomic>
#include <fstream>
#include <string>
#include <unistd.h>
#include "xtLib/xt.h"
#include "xtLib/xtHardware.h"
#include "synthLib/midiTypes.h"
#include "mc68k/mc68k.h"
#include "mc68k/cpuState.h"
#include "Vcpu32.h"
#include "Vcpu32___024root.h"
#include "verilated.h"
extern "C" unsigned int m68k_disassemble(char* str_buff, unsigned int pc, unsigned int cpu_type);

enum EvType : uint8_t { EV_INSN, EV_ACC, EV_IRQ };
struct Ev
{
	EvType t;
	uint8_t size = 0, write = 0, imm = 0;
	uint32_t addr = 0, val = 0;
	uint32_t r[18] = {};	// D0-7, A0-7, SR, PC
};

static std::deque<Ev> g_q;
static std::mutex g_m;
static std::condition_variable g_cv;
static m68ki_cpu_core* g_core;
static std::atomic<bool> g_stop{false};
static void push(const Ev& e)
{
	std::unique_lock<std::mutex> l(g_m);
	g_cv.wait(l, [] { return g_q.size() < 4000000 || g_stop; });
	if(g_stop) return;
	g_q.push_back(e);
	if(g_q.size() == 1) g_cv.notify_all();
}
static bool pop(Ev& e)
{
	std::unique_lock<std::mutex> l(g_m);
	if(!g_cv.wait_for(l, std::chrono::seconds(30), [] { return !g_q.empty(); })) return false;
	e = g_q.front(); g_q.pop_front();
	if(g_q.size() == 3999999) g_cv.notify_all();
	return true;
}
static bool peek(Ev& e)
{
	std::unique_lock<std::mutex> l(g_m);
	if(!g_cv.wait_for(l, std::chrono::seconds(30), [] { return !g_q.empty(); })) return false;
	e = g_q.front();
	return true;
}
static void onInstr(m68ki_cpu_core* c, unsigned int pc)
{
	Ev e; e.t = EV_INSN;
	for(int i = 0; i < 16; ++i) e.r[i] = m68k_get_reg(c, static_cast<m68k_register_t>(M68K_REG_D0 + i));
	e.r[16] = m68k_get_reg(c, M68K_REG_SR);
	e.r[17] = pc;
	push(e);
}
static void onAccess(uint32_t a, uint32_t size, bool w, uint32_t v, bool imm)
{
	Ev e; e.t = EV_ACC; e.addr = a; e.size = size; e.write = w; e.val = v; e.imm = imm;
	push(e);
}
static void onIrq(uint8_t l, uint8_t v) { Ev e; e.t = EV_IRQ; e.addr = l; e.val = v; push(e); }

int main(int argc, char** argv)
{
	if(argc < 4) { puts("usage: mwcpu lower.bin upper.bin instructions [seconds]"); return 1; }
	const uint64_t maxInsn = strtoull(argv[3], nullptr, 0);
	const double secs = argc > 4 ? atof(argv[4]) : 30;
	auto rd = [](const char* f) { std::ifstream s(f, std::ios::binary); return std::vector<uint8_t>((std::istreambuf_iterator<char>(s)), {}); };
	auto a = rd(argv[1]), b = rd(argv[2]);
	std::vector<uint8_t> rom; for(size_t i = 0; i < a.size(); ++i) { rom.push_back(a[i]); rom.push_back(b[i]); }
	std::vector<uint8_t> ram(0x20000, 0);

	mc68k::g_accessHook = onAccess; mc68k::g_irqAckHook = onIrq;
	auto* xt = new xt::Xt(rom, "mw2");
	auto& uc = xt->getHardware()->getUC();
	g_core = uc.getCpuState();
	m68k_set_instr_hook_callback(g_core, onInstr);
	// the emulator: boot, then notes, controllers, program changes, SysEx, multi mode
	std::thread emu([&]
	{
		auto run = [&](double s) { const int n = std::max(1, int(s * 40000 / 64)); for(int k = 0; k < n && !g_stop; ++k) xt->process(64); };
		auto midi = [&](int x, int y, int z) { xt->sendMidiEvent(synthLib::SMidiEvent(synthLib::MidiEventSource::Host, x, y, z)); };
		auto sysex = [&](std::vector<uint8_t> s) { synthLib::SMidiEvent e(synthLib::MidiEventSource::Host); e.sysex.assign(s.begin(), s.end()); xt->sendMidiEvent(e); run(0.1); };
		while(!xt->isBootCompleted() && !g_stop) xt->process(64);
		run(2);
		for(int p : {0, 5, 40}) { midi(0xc0, p, 0); run(0.3); for(int k : {48, 55, 60, 64}) midi(0x90, k, 100); run(0.3); for(int cc = 1; cc < 128; cc += 3) midi(0xb0, cc, 90); run(0.3); midi(0xe0, 0, 100); run(0.2); for(int k : {48, 55, 60, 64}) midi(0x80, k, 0); run(0.3); }
		sysex({0xf0, 0x3e, 0x0e, 0x00, 0x00, 0x20, 0x00, 0xf7}); run(0.5);
		sysex({0xf0, 0x3e, 0x0e, 0x00, 0x17, 0x01, 0xf7}); run(1);
		for(int i = 0; i < 4; ++i) midi(0x90 | i, 60 + i * 3, 100);
		run(secs);
	});

	Ev e;
	do { if(!pop(e)) { puts("no start"); fflush(stdout); _exit(1); } } while(e.t != EV_INSN);
	Verilated::commandArgs(argc, argv);
	auto& T = *new Vcpu32;
	auto* R = T.rootp;
	auto tick = [&] { T.clk = 1; T.eval(); T.clk = 0; T.eval(); };
	T.rst = 1; T.ce = 1; T.reset_pc = e.r[17]; T.reset_sp = e.r[15]; T.irq_level = 0; T.irq_vector = 0; T.bus_ack = 0; T.dbg_hold = 0;
	tick(); tick(); T.rst = 0;
	Ev cur = e;	// registers expected at the next instruction start
	bool havePending = true;
	uint64_t insn = 0, cyc = 0, acc = 0, irqs = 0;
	std::deque<Ev> hist;
	std::deque<Ev> lastAcc;
	auto fail = [&](const char* what)
	{
		g_stop = true; mc68k::g_accessHook = nullptr; g_cv.notify_all();
		printf("MISMATCH after %llu instructions (%llu accesses, %llu interrupts): %s\n", (unsigned long long)insn, (unsigned long long)acc, (unsigned long long)irqs, what);
		{ std::lock_guard<std::mutex> l(g_m); printf("next emulator events:\n"); int k = 0; for(auto& q : g_q) { if(q.t == EV_ACC && q.imm) continue; if(k++ > 10) break;
			if(q.t == EV_INSN) printf("  instruction %06x\n", q.r[17]); else if(q.t == EV_IRQ) printf("  interrupt level %d vector %02x\n", q.addr, q.val);
			else printf("  %s %d at %06x value %08x\n", q.write ? "write" : "read", q.size, q.addr, q.val); } }
		printf("last compared accesses:\n"); for(auto& q : lastAcc) printf("  %s %d at %06x value %08x\n", q.write ? "write" : "read", q.size, q.addr, q.val);
		printf("recent instructions:\n");
		for(auto& q : hist) { char buf[128]; m68k_disassemble(buf, q.r[17], 5); printf("  %06x  %-36s D0 %08x D1 %08x A4 %08x A7 %08x SR %04x\n", q.r[17], buf, q.r[0], q.r[1], q.r[12], q.r[15], q.r[16]); }
		g_stop = true; g_cv.notify_all(); fflush(stdout); _exit(1);
	};
	auto rtlReg = [&](int i) -> uint32_t { return i < 8 ? R->cpu32__DOT__D[i] : R->cpu32__DOT__A[i - 8]; };
	auto rtlSR = [&]() -> uint32_t {
		return (R->cpu32__DOT__T1 << 15) | (R->cpu32__DOT__T0 << 14) | (R->cpu32__DOT__S << 13) | (R->cpu32__DOT__M << 12) | (R->cpu32__DOT__IM << 8)
			| (R->cpu32__DOT__X << 4) | (R->cpu32__DOT__N << 3) | (R->cpu32__DOT__Z << 2) | (R->cpu32__DOT__V << 1) | R->cpu32__DOT__C; };
	auto fetchMem = [&](uint32_t a, int n) -> uint32_t {
		uint32_t v = 0;
		for(int i = 0; i < n; ++i)
		{
			const uint32_t x = (a + i) & 0x1fffff;
			uint8_t c = 0;
			if(x < 0x20000) c = ram[x];
			else if(x >= 0x100000 && x < 0x140000) c = rom[x - 0x100000];
			else { char m[80]; snprintf(m, 80, "instruction fetch from %06x", x); fail(m); }
			v = (v << 8) | c;
		}
		return v;
	};
	for(;;)
	{
		// next event outside of the instruction stream
		Ev h;
		for(;;)
		{
			if(!peek(h)) fail("emulator stalled");
			if(h.t == EV_ACC && h.imm) { pop(h); continue; }
			break;
		}
		T.irq_level = 0;
		if(h.t == EV_IRQ) { T.irq_level = h.addr; T.irq_vector = h.val; }
		T.bus_ack = 0;
		T.eval();
		if(T.bus_req)
		{
			const int n = 1 << T.bus_sz;
			if(T.bus_prog) { T.bus_rdata = fetchMem(T.bus_addr, n); T.bus_ack = 1; }
			else
			{
				Ev x;
				if(h.t != EV_ACC) { char m[160]; snprintf(m, 160, "RTL %s %d bytes at %06x, emulator has no access left (next %s)", T.bus_we ? "writes" : "reads", n, T.bus_addr, h.t == EV_IRQ ? "interrupt" : "instruction"); fail(m); }
				pop(x); lastAcc.push_back(x); if(lastAcc.size() > 8) lastAcc.pop_front();
				if((x.addr & 0xffffff) != (T.bus_addr & 0xffffff) || x.size != n || x.write != T.bus_we || (x.write && x.val != (T.bus_wdata & (n == 4 ? 0xffffffffu : (1u << (8 * n)) - 1))))
				{
					char m[200]; snprintf(m, 200, "access: RTL %s %d bytes at %06x value %08x, emulator %s %d at %06x value %08x", T.bus_we ? "write" : "read", n, T.bus_addr, T.bus_wdata,
						x.write ? "write" : "read", x.size, x.addr, x.val);
					fail(m);
				}
				if(x.write) { const uint32_t ad = x.addr & 0x1fffff; for(int i = 0; i < n; ++i) if(ad + i < 0x20000) ram[ad + i] = x.val >> (8 * (n - 1 - i)); }
				T.bus_rdata = x.val; T.bus_ack = 1; ++acc;
			}
			T.eval();
		}
		if(T.irq_ack)
		{
			Ev x; pop(x); ++irqs;
			if(x.t != EV_IRQ || T.irq_ack_level != x.addr) fail("interrupt");
		}
		if(T.dbg_bad) fail("instruction not implemented");
		if(T.dbg_insn)
		{
			// the emulator's next event has to be this instruction
			Ev x;
			if(havePending) { x = cur; havePending = false; }
			else if(!pop(x)) fail("emulator stalled");
			if(x.t != EV_INSN) { char m[160]; snprintf(m, 160, "RTL starts an instruction at %06x, emulator has %s pending", T.dbg_pc, x.t == EV_IRQ ? "an interrupt" : "an access"); fail(m); }
			char m[400]; int p = 0;
			if((x.r[17] & 0xffffff) != (T.dbg_pc & 0xffffff)) p += snprintf(m + p, 400 - p, "pc RTL %06x emulator %06x ", T.dbg_pc, x.r[17]);
			for(int i = 0; i < 16; ++i) if(rtlReg(i) != x.r[i]) p += snprintf(m + p, 400 - p, "%c%d RTL %08x emulator %08x ", i < 8 ? 'D' : 'A', i & 7, rtlReg(i), x.r[i]);
			if(rtlSR() != (x.r[16] & 0xffff)) p += snprintf(m + p, 400 - p, "SR RTL %04x emulator %04x", rtlSR(), x.r[16]);
			hist.push_back(x); if(hist.size() > 24) hist.pop_front();
			if(p) { snprintf(m + p, 400 - p, " (at the start of the instruction at %06x)", x.r[17]); fail(m); }
			if(++insn >= maxInsn) break;
			if(insn % 1000000 == 0) { printf("%llu instructions, %llu accesses, %llu interrupts, %llu cycles\n", (unsigned long long)insn, (unsigned long long)acc, (unsigned long long)irqs, (unsigned long long)cyc); fflush(stdout); }
		}
		static uint64_t lastInsnCyc = 0;
		if(T.dbg_insn) lastInsnCyc = cyc;
		if(cyc - lastInsnCyc > 100000) { char m[160]; snprintf(m, 160, "no instruction for 100000 clocks: state %d step %d pc %06x ir %04x, emulator head %d", R->cpu32__DOT__st, R->cpu32__DOT__ph, R->cpu32__DOT__PC, R->cpu32__DOT__IR, h.t); fail(m); }
		if(cyc % 2000000 == 0) { std::lock_guard<std::mutex> l(g_m); fprintf(stderr, "HB cyc %llu insn %llu q %zu head %d st %d pc %06x\n", (unsigned long long)cyc, (unsigned long long)insn, g_q.size(), h.t, R->cpu32__DOT__st, R->cpu32__DOT__PPC); }
		T.clk = 1; T.eval(); T.clk = 0; T.eval(); ++cyc;
	}
	printf("OK: %llu instructions identical (%llu data accesses, %llu interrupts), %.2f clocks per instruction\n", (unsigned long long)insn, (unsigned long long)acc, (unsigned long long)irqs, double(cyc) / insn);
	fflush(stdout); _exit(0);
}
