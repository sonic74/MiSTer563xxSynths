// Lockstep co-simulation: gearmulator (reference) vs. Verilator model of rtl/dsp/dsp56k_core.sv
// usage: cosim <rom.mid> [maxInstructions] [traceFromInstruction]
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cstdint>
#include <vector>
#include <deque>
#include <mutex>
#include <condition_variable>
#include <thread>
#include <atomic>
#include <string>
#include <map>
#include <algorithm>

#include "virusLib/device.h"
#include "virusLib/romloader.h"
#include "dsp56kEmu/dsp.h"
#include "dsp56kEmu/memory.h"
#include "dsp56kEmu/disasm.h"
#include "dsp56kEmu/opcodes.h"

#include "Vcosim_top.h"
#include "Vcosim_top___024root.h"
#include "verilated.h"

using namespace virusLib;

//======================================================================================================================
// events from the reference
//======================================================================================================================
struct Regs
{
	uint32_t x0, x1, y0, y1;
	uint64_t a, b;
	uint32_t r[8], n[8], m[8];
	uint32_t sr, omr, sp, sc, la, lc, vba, ep;
	uint32_t ssh[16], ssl[16];
};

enum EvType : uint8_t { EV_EXEC, EV_INT, EV_PREAD };

struct Ev
{
	EvType type;
	uint32_t pc;        // EXEC: pc, INT: vector, PREAD: address
	uint32_t area;
	uint32_t val;
	uint64_t idx;       // EXEC instruction index
	uint32_t cost;      // clock cycles by the chip's instruction timing table
	Regs regs;
};

static std::mutex g_mtx;
static std::condition_variable g_cvNotFull, g_cvNotEmpty;
static std::deque<Ev> g_queue;
static constexpr size_t g_queueMax = 200000;
static std::atomic<bool> g_stop{false};
static uint64_t g_execCount = 0;

static std::vector<uint32_t> g_initP, g_initX, g_initY;
static std::atomic<bool> g_memReady{false};

static void push(Ev&& _ev)
{
	std::unique_lock lock(g_mtx);
	g_cvNotFull.wait(lock, [] { return g_queue.size() < g_queueMax || g_stop; });
	if(g_stop) return;
	g_queue.emplace_back(std::move(_ev));
	if(g_queue.size() == 1)
		g_cvNotEmpty.notify_one();
}

static bool peekEv(Ev& _ev, size_t _offset = 0)
{
	std::unique_lock lock(g_mtx);
	g_cvNotEmpty.wait_for(lock, std::chrono::seconds(30), [&] { return g_queue.size() > _offset || g_stop; });
	if(g_queue.size() <= _offset) return false;
	_ev = g_queue[_offset];
	return true;
}

static void popEv()
{
	std::unique_lock lock(g_mtx);
	g_queue.pop_front();
	if(g_queue.size() == g_queueMax - 1)
		g_cvNotFull.notify_one();
}

static void snapshot(dsp56k::DSP* _dsp, Regs& _r)
{
	using namespace dsp56k;
	auto rd = [&](EReg _reg) -> int64_t { int64_t v = 0; _dsp->readRegToInt(_reg, v); return v; };
	_r.x0 = rd(Reg_X0); _r.x1 = rd(Reg_X1); _r.y0 = rd(Reg_Y0); _r.y1 = rd(Reg_Y1);
	_r.a = rd(Reg_A) & 0xffffffffffffffull; _r.b = rd(Reg_B) & 0xffffffffffffffull;
	for(int i = 0; i < 8; ++i)
	{
		_r.r[i] = rd(static_cast<EReg>(Reg_R0 + i));
		_r.n[i] = rd(static_cast<EReg>(Reg_N0 + i));
		_r.m[i] = rd(static_cast<EReg>(Reg_M0 + i));
	}
	_r.sr = rd(Reg_SR); _r.omr = rd(Reg_OMR); _r.sp = rd(Reg_SP); _r.sc = rd(Reg_SC);
	_r.la = rd(Reg_LA); _r.lc = rd(Reg_LC); _r.vba = rd(Reg_VBA); _r.ep = rd(Reg_EP);
	const auto& regs = _dsp->regs();
	for(int i = 0; i < 16; ++i)
	{
		_r.ssh[i] = static_cast<uint32_t>((regs.ss[i].var >> 24) & 0xffffff);
		_r.ssl[i] = static_cast<uint32_t>(regs.ss[i].var & 0xffffff);
	}
}

static void hookExec(dsp56k::DSP* _dsp, dsp56k::TWord _pc)
{
	if(g_stop) return;
	if(!g_memReady)
	{
		const auto& mem = _dsp->memory();
		g_initP.resize(0x40000); g_initX.resize(0x20000); g_initY.resize(0x20000);
		for(uint32_t i = 0; i < 0x40000; ++i) g_initP[i] = mem.get(dsp56k::MemArea_P, i);
		for(uint32_t i = 0; i < 0x20000; ++i) { g_initX[i] = mem.get(dsp56k::MemArea_X, i); g_initY[i] = mem.get(dsp56k::MemArea_Y, i); }
		g_memReady = true;
	}
	Ev ev{};
	ev.type = EV_EXEC;
	ev.pc = _pc;
	ev.idx = g_execCount++;
	ev.cost = _dsp->getOpcodeCycles(_pc);
	snapshot(_dsp, ev.regs);
	push(std::move(ev));
}

static void hookInt(dsp56k::DSP*, dsp56k::TWord _vector)
{
	if(g_stop) return;
	Ev ev{};
	ev.type = EV_INT;
	ev.pc = _vector;
	push(std::move(ev));
}

static void hookPRead(dsp56k::EMemArea _area, dsp56k::TWord _addr, dsp56k::TWord _val)
{
	if(g_stop) return;
	Ev ev{};
	ev.type = EV_PREAD;
	ev.area = _area;
	ev.pc = _addr;
	ev.val = _val;
	push(std::move(ev));
}

//======================================================================================================================
// RTL side
//======================================================================================================================
static Vcosim_top* g_top = nullptr;
static Vcosim_top___024root* R = nullptr;

static uint32_t memRef(int, uint32_t _addr)
{
	return _addr >= 0x20000 ? R->cosim_top__DOT__mem__DOT__ext__DOT__mem[_addr & 0x1ffff] : R->cosim_top__DOT__mem__DOT__pint__DOT__mem[_addr & 0xfff];
}

static void readRtlRegs(Regs& _r)
{
	_r.x0 = R->cosim_top__DOT__core__DOT__x0; _r.x1 = R->cosim_top__DOT__core__DOT__x1;
	_r.y0 = R->cosim_top__DOT__core__DOT__y0; _r.y1 = R->cosim_top__DOT__core__DOT__y1;
	_r.a = R->cosim_top__DOT__core__DOT__ra; _r.b = R->cosim_top__DOT__core__DOT__rb;
	for(int i = 0; i < 8; ++i)
	{
		_r.r[i] = R->cosim_top__DOT__core__DOT__rr[i];
		_r.n[i] = R->cosim_top__DOT__core__DOT__rn[i];
		_r.m[i] = R->cosim_top__DOT__core__DOT__rm[i];
	}
	_r.sr = R->cosim_top__DOT__core__DOT__sr; _r.omr = R->cosim_top__DOT__core__DOT__omr; _r.sp = R->cosim_top__DOT__core__DOT__sp;
	_r.sc = R->cosim_top__DOT__core__DOT__sc; _r.la = R->cosim_top__DOT__core__DOT__la; _r.lc = R->cosim_top__DOT__core__DOT__lc;
	_r.vba = R->cosim_top__DOT__core__DOT__vba; _r.ep = R->cosim_top__DOT__core__DOT__ep;
	for(int i = 0; i < 16; ++i)
	{
		_r.ssh[i] = R->cosim_top__DOT__core__DOT__ssh[i];
		_r.ssl[i] = R->cosim_top__DOT__core__DOT__ssl[i];
	}
}

static int compareRegs(const Regs& _ref, const Regs& _rtl, bool _print)
{
	int diffs = 0;
	auto cmp = [&](const char* _name, uint64_t _a, uint64_t _b)
	{
		if(_a != _b)
		{
			++diffs;
			if(_print) printf("   %-4s ref=%014llx rtl=%014llx\n", _name, (unsigned long long)_a, (unsigned long long)_b);
		}
	};
	cmp("x0", _ref.x0, _rtl.x0); cmp("x1", _ref.x1, _rtl.x1); cmp("y0", _ref.y0, _rtl.y0); cmp("y1", _ref.y1, _rtl.y1);
	cmp("a", _ref.a, _rtl.a); cmp("b", _ref.b, _rtl.b);
	char n[8];
	for(int i = 0; i < 8; ++i)
	{
		snprintf(n, sizeof(n), "r%d", i); cmp(n, _ref.r[i], _rtl.r[i]);
		snprintf(n, sizeof(n), "n%d", i); cmp(n, _ref.n[i], _rtl.n[i]);
		snprintf(n, sizeof(n), "m%d", i); cmp(n, _ref.m[i], _rtl.m[i]);
	}
	cmp("sr", _ref.sr, _rtl.sr); cmp("omr", _ref.omr, _rtl.omr); cmp("sp", _ref.sp, _rtl.sp);
	cmp("sc", _ref.sc & 0x1f, _rtl.sc); cmp("la", _ref.la, _rtl.la); cmp("lc", _ref.lc, _rtl.lc);
	cmp("vba", _ref.vba, _rtl.vba); cmp("ep", _ref.ep, _rtl.ep);
	const int depth = _ref.sp & 0xf;
	for(int i = 1; i <= depth; ++i)
	{
		snprintf(n, sizeof(n), "ssh%d", i); cmp(n, _ref.ssh[i], _rtl.ssh[i]);
		snprintf(n, sizeof(n), "ssl%d", i); cmp(n, _ref.ssl[i], _rtl.ssl[i]);
	}
	return diffs;
}

static bool isRep(uint32_t _ir)
{
	return ((_ir & 0xffc0bf) == 0x064020) ||   // Rep_ea  0000011001MMMRRR0S100000
		((_ir & 0xffc0bf) == 0x060020) ||       // Rep_aa  0000011000aaaaaa0S100000
		((_ir & 0xff00a0) == 0x0600a0) ||       // Rep_xxx 00000110iiiiiiii1o1ohhhh
		((_ir & 0xffc0ff) == 0x06c020);         // Rep_S   0000011011dddddd00100000
}

static dsp56k::Opcodes* g_opcodes = nullptr;
static dsp56k::Disassembler* g_disasm = nullptr;
static std::string disasm(uint32_t _pc)
{
	std::string s;
	g_disasm->disassemble(s, memRef(0, _pc), memRef(0, _pc + 1), 0, 0, _pc);
	char buf[64]; snprintf(buf, sizeof(buf), "%06x: %06x  ", _pc, memRef(0, _pc));
	return buf + s;
}

static std::vector<Ev> g_curReads;   // peripheral reads of the current event context
static uint64_t g_cycle = 0;

int main(int _argc, char* _argv[])
{
	if(_argc < 2) { printf("usage: cosim rom.mid [maxInstr] [traceFrom]\n"); return 1; }
	const uint64_t maxInstr = _argc > 2 ? strtoull(_argv[2], nullptr, 0) : 1000000;
	const uint64_t traceFrom = _argc > 3 ? strtoull(_argv[3], nullptr, 0) : ~0ull;

	dsp56k::g_traceHooks.onExec = hookExec;
	dsp56k::g_traceHooks.onInterrupt = hookInt;
	dsp56k::g_traceHooks.onPeriphRead = hookPRead;

	const auto rom = ROMLoader::findROM(_argv[1], DeviceModel::A);
	if(!rom.isValid()) { printf("invalid rom\n"); return 1; }

	// reference runs in its own threads, the audio pump keeps it going
	std::atomic<bool> pumpRun{true};
	std::thread refThread([&]
	{
		synthLib::DeviceCreateParams params;
		params.romData = rom.getRomFileData();
		params.romName = rom.getFilename();
		params.customData = static_cast<uint32_t>(rom.getModel());
		params.preferredSamplerate = 46875.0f;
		params.hostSamplerate = 46875.0f;
		Device dev(params);
		std::vector<float> outL(64), outR(64), dummy(64 * 10), in(64, 0.0f);
		synthLib::TAudioInputs inputs{};
		synthLib::TAudioOutputs outputs{};
		inputs[0] = in.data(); inputs[1] = in.data();
		outputs[0] = outL.data(); outputs[1] = outR.data();
		for(int i = 2; i < 12; ++i) outputs[i] = dummy.data();
		std::vector<synthLib::SMidiEvent> midiIn, midiOut;
		uint32_t block = 0;
		while(pumpRun && !g_stop)
		{
			midiIn.clear(); midiOut.clear();
			static const bool voices = getenv("VOICES") != nullptr;
			// MULTI=file: SysEx messages (play mode, a multi and the sounds of its parts, see sim/multi/dumps.py), one per block, then notes and controllers on several channels
			static const std::vector<std::vector<uint8_t>> dumps = [] { std::vector<std::vector<uint8_t>> d; if(const char* n = getenv("MULTI")) { FILE* f = fopen(n, "rb"); int c; while(f && (c = fgetc(f)) != EOF) { if(c == 0xf0) d.emplace_back(); d.back().push_back(uint8_t(c)); } if(f) fclose(f); printf("%zu messages\n", d.size()); } return d; }();
			if(!dumps.empty())
			{
				if(block >= 40 && block - 40 < dumps.size()) { synthLib::SMidiEvent e(synthLib::MidiEventSource::Host); e.sysex.assign(dumps[block - 40].begin(), dumps[block - 40].end()); midiIn.push_back(e); }
				static const uint8_t chs[] = {0, 1, 2, 9, 15, 3, 5};
				if(block >= 64 && block % 2 == 0) { const uint32_t k = (block - 64) / 2; const uint8_t ch = chs[k % 7]; if(k % 28 < 14) midiIn.emplace_back(synthLib::MidiEventSource::Host, 0x90 | ch, 36 + (k * 5) % 40, 100); else if(k % 28 < 21) midiIn.emplace_back(synthLib::MidiEventSource::Host, 0xb0 | ch, 40, (k * 11) & 127); else midiIn.emplace_back(synthLib::MidiEventSource::Host, 0xb0 | ch, 123, 0); }
			}
			else if(voices)
			{
				if(block == 40) midiIn.emplace_back(synthLib::MidiEventSource::Host, 0xc0, 8, 0);
				for(int i = 0; i < 16; ++i) if(block == 100u + i * 4) midiIn.emplace_back(synthLib::MidiEventSource::Host, 0x90, static_cast<uint8_t>(36 + i * 3), 110);
			}
			else if(dumps.empty() && block == 100) midiIn.emplace_back(synthLib::MidiEventSource::Host, 0x90, 60, 100);
			if(dumps.empty() && !voices && block > 100 && block < 400 && (block % 8) == 0) midiIn.emplace_back(synthLib::MidiEventSource::Host, 0xb0, 40, static_cast<uint8_t>(block & 127));
			if(dumps.empty() && block == 400) midiIn.emplace_back(synthLib::MidiEventSource::Host, 0x80, 60, 0);
			dev.process(inputs, outputs, 64, midiIn, midiOut);
			++block;
		}
	});

	while(!g_memReady) std::this_thread::sleep_for(std::chrono::milliseconds(1));

	Ev first;
	if(!peekEv(first) || first.type != EV_EXEC) { printf("no first event\n"); return 1; }
	printf("first pc %06x\n", first.pc);

	g_opcodes = new dsp56k::Opcodes();
	g_disasm = new dsp56k::Disassembler(*g_opcodes);
	Verilated::commandArgs(_argc, _argv);
	g_top = new Vcosim_top;
	R = g_top->rootp;

	auto& T = *g_top;
	T.clk = 0; T.rst = 1; T.reset_pc = first.pc;
	T.irq_pending = 0; T.irq_level = 3; T.irq_vector = 0; T.dbg_hold = 0; T.io_rdata = 0; T.h_we = 0;
	for(int i = 0; i < 4; ++i) { T.clk = 1; T.eval(); T.clk = 0; T.eval(); }
	for(uint32_t i = 0; i < 0x1000; ++i)
	{
		R->cosim_top__DOT__mem__DOT__pint__DOT__mem[i] = g_initP[i];
		R->cosim_top__DOT__mem__DOT__xint__DOT__mem[i] = g_initX[i];
		R->cosim_top__DOT__mem__DOT__yint__DOT__mem[i] = g_initY[i];
	}
	for(uint32_t i = 0; i < 0x20000; ++i) R->cosim_top__DOT__mem__DOT__ext__DOT__mem[i] = g_initP[0x20000 + i];
	T.rst = 0;

	uint64_t retired = 0;
	uint64_t lastRetireCycle = 0;
	bool skipNext = false;
	std::string repLog, supLog;
	bool intPending = false;
	int errors = 0;
	uint32_t lastPc = 0;
	uint64_t perf[16] = {}, cause[8] = {};
	uint64_t flushBy[32] = {};
	const uint64_t perfFrom = maxInstr / 2;
	uint64_t perfCyc = 0, perfIns = 0, refCyc = 0, lastExec = 0;
	struct Hot { uint64_t n = 0, ref = 0, rtl = 0; };
	std::map<uint32_t, Hot> hot;

	while(retired < maxInstr && errors == 0)
	{
		T.irq_pending = intPending; T.dbg_hold = intPending;
		T.eval();

		// supply peripheral read data for the instruction in X1 (looked up in the reference log)
		if(T.dbg_x1_io)
		{
			const uint32_t addr = 0xffff80 | T.io_raddr;
			T.io_rdata = 0;
			// While an instruction is being repeated by REP (skipNext), X1 holds either another repetition, whose reads are
			// logged with the REP itself (the last value counts), or already the instruction behind it
			Ev front;
			const bool behindRep = skipNext && peekEv(front) && front.type == EV_EXEC && front.pc == T.dbg_x1_pc;
			if(T.dbg_x1_tag || (skipNext && !behindRep))
			{
				for(auto& r : g_curReads) if(r.pc == addr) T.io_rdata = r.val;
				supLog = "last supply: x1 pc " + std::to_string(T.dbg_x1_pc) + " tag " + std::to_string(T.dbg_x1_tag) + " value " + std::to_string(T.io_rdata) + " from " + std::to_string(g_curReads.size()) + " reads, cycle " + std::to_string(g_cycle);
			}
			else
			{
				int k = (T.dbg_x2_exec && !skipNext) ? 1 : 0;
				Ev e;
				for(size_t o = 0; o < 16 && peekEv(e, o) && e.type != EV_INT; ++o)
				{
					if(e.type == EV_EXEC && k-- == 0)
					{
						if(e.pc == T.dbg_x1_pc)
							for(++o; peekEv(e, o) && e.type == EV_PREAD; ++o) if(e.pc == addr) T.io_rdata = e.val;
						break;
					}
				}
			}
			T.eval();
		}

		// retire
		if(T.dbg_retire)
		{
			lastRetireCycle = g_cycle;
			const uint32_t pc = T.dbg_retire_pc;
			const uint32_t ir = T.dbg_retire_ir;
			if(T.dbg_retire_int)
			{
				// vector instruction: context is the interrupt event's reads (already collected)
			}
			else if(skipNext)
			{
				skipNext = false;
				Ev nx2;
				if(peekEv(nx2) && nx2.type == EV_INT)
				{
					intPending = true;
					T.irq_vector = nx2.pc;
					T.irq_pending = 1; T.dbg_hold = 1;
				}
			}
			else
			{
				// discard leftovers, take next EXEC event
				Ev ev;
				for(;;)
				{
					if(!peekEv(ev)) { printf("event stream ended\n"); errors++; break; }
					if(ev.type == EV_EXEC) break;
					if(ev.type == EV_INT) { printf("unexpected INT event %02x at retire of pc %06x\n", ev.pc, pc); errors++; break; }
					popEv();
				}
				if(errors) break;
				popEv();
				g_curReads.clear();
				// collect reads belonging to this instruction
				Ev nx;
				for(size_t o = 0; peekEv(nx, o) && nx.type == EV_PREAD; ++o) g_curReads.push_back(nx);

				Regs rtl;
				readRtlRegs(rtl);
				if(ev.pc != pc || compareRegs(ev.regs, rtl, false))
				{
					printf("MISMATCH at instruction #%llu cycle %llu: ref pc %06x rtl pc %06x ir %06x (prev pc %06x)\n",
						(unsigned long long)ev.idx, (unsigned long long)g_cycle, ev.pc, pc, ir, lastPc);
					printf("   prev: %s\n   this: %s\n", disasm(lastPc).c_str(), disasm(pc).c_str());
					compareRegs(ev.regs, rtl, true);
					printf("   %s\n   %s\n", repLog.c_str(), supLog.c_str());
					errors++;
				}
				if(ev.idx >= traceFrom)
					printf("#%llu %-40s a=%014llx b=%014llx sr=%06x\n", (unsigned long long)ev.idx, disasm(pc).c_str(),
						(unsigned long long)rtl.a, (unsigned long long)rtl.b, rtl.sr);
				if(retired >= perfFrom) { refCyc += ev.cost; auto& h = hot[pc]; ++h.n; h.ref += ev.cost; h.rtl += g_cycle - lastExec; }
				lastExec = g_cycle;
				lastPc = pc;
				++retired;
				if(isRep(ir)) skipNext = true;
				if(isRep(ir))
				{
					repLog = "rep reads " + std::to_string(g_curReads.size()) + " cycle " + std::to_string(g_cycle);
					Ev q; if(!peekEv(q, g_curReads.size())) repLog += " PEEK FAILED"; else repLog += " next event type " + std::to_string(q.type) + " pc " + std::to_string(q.pc) + " area " + std::to_string(q.area) + " val " + std::to_string(q.val);
				}
				if((retired % 1000000) == 0) { printf("%llu instructions, %llu cycles\n", (unsigned long long)retired, (unsigned long long)g_cycle); fflush(stdout); }

				// pop own reads now that they are consumed into g_curReads
				for(size_t i = 0; i < g_curReads.size(); ++i) popEv();

				// interrupt next?
				Ev nx2;
				if(!skipNext && peekEv(nx2) && nx2.type == EV_INT)
				{
					intPending = true;
					T.irq_vector = nx2.pc;
					T.irq_pending = 1; T.dbg_hold = 1;
				}
			}
			if(errors) break;
		}

		T.eval();

		if(T.dbg_unimpl)
		{
			printf("unimplemented instruction ir %06x at pc %06x\n", (unsigned)T.dbg_retire_ir, (unsigned)T.dbg_retire_pc);
			errors++;
		}

		// interrupt acknowledge
		if(T.irq_ack)
		{
			Ev ev;
			peekEv(ev);
			if(ev.type != EV_INT) { printf("irq ack without INT event\n"); errors++; }
			popEv();
			intPending = false;
			// vector instruction reads
			g_curReads.clear();
			Ev nx;
			size_t o = 0;
			for(; peekEv(nx, o) && nx.type == EV_PREAD; ++o) g_curReads.push_back(nx);
			for(size_t i = 0; i < o; ++i) popEv();
		}

#define C(x) R->cosim_top__DOT__core__DOT__##x
		if(retired >= perfFrom)
		{
			++perfCyc;
			if(C(commit)) ++perfIns;
			else if(C(v2v)) { if(C(is_slow)) ++perf[0]; else if(C(stk_wait)) ++perf[1]; else if(!R->cosim_top__DOT__s_ready) ++perf[2]; else ++perf[3]; }
			else if(C(v1v)) ++perf[4];
			else if(C(vm)) { if(C(m_haz)) ++perf[5]; else ++perf[6]; }
			else if(C(va)) { if(C(a_haz)) ++perf[7]; else ++perf[8]; }
			else ++perf[9];
			if(C(early)) ++perf[10];
			// true causes: a stage could advance but is held
			const bool x2free = !C(v2v) || C(commit), x1free = !C(v1v) || C(x1_go), mfree = !C(vm) || C(m_go);
			if(C(v1v) && C(x1_haz) && x2free) ++cause[0];
			if(C(vm) && x1free && C(m_haz)) ++cause[1];
			if(C(vm) && x1free && !C(m_haz) && !C(m_go)) ++cause[2];
			if(C(va) && C(a_haz) && mfree) ++cause[3];
			if(mfree && !C(va) ) ++cause[4];
			if(C(flush)) { ++perf[11]; ++flushBy[C(int_take) ? 31 : C(loop_back) ? 30 : (unsigned)C(dbg_cls)]; }
		}
		T.clk = 1; T.eval();
		T.clk = 0; T.eval();
		++g_cycle;

		if(g_cycle - lastRetireCycle > 2000)
		{
			printf("DEADLOCK: no retire for 2000 cycles at cycle %llu, last pc %06x, intPending %d e_valid %d iq_cnt %d\n",
				(unsigned long long)g_cycle, lastPc, intPending ? 1 : 0, R->cosim_top__DOT__core__DOT__v2v, R->cosim_top__DOT__core__DOT__iq_cnt);
			printf("  int_block %d rep_active %d wait %d int_left %d sr %06x\n",
				R->cosim_top__DOT__core__DOT__int_block, R->cosim_top__DOT__core__DOT__rep_active, R->cosim_top__DOT__core__DOT__wait_state,
				R->cosim_top__DOT__core__DOT__int_left, R->cosim_top__DOT__core__DOT__sr);
			printf("   last: %s\n", disasm(lastPc).c_str());
			errors++;
		}
	}

	{
		const char* n[] = {"slow alu", "stack wait", "store conflict", "slow src", "x1 stall", "mem hazard", "mem port", "agu hazard", "a flow", "empty (fetch)", "[early redirects]", "[flushes]"};
		const double f = 752.0 / double(perfIns);   // per audio frame
		printf("CHIP TABLE cpi %.3f, RTL cpi %.3f: RTL needs %.1f%% of the chip's cycles\n", double(refCyc) / double(perfIns), double(perfCyc) / double(perfIns), 100.0 * double(perfCyc) / double(refCyc));
		printf("second half: cpi %.3f -> %.0f cycles/frame\n", double(perfCyc) / double(perfIns), double(perfCyc) * f);
		for(int i = 0; i < 12; ++i) printf("  %-18s %.1f\n", n[i], double(perf[i]) * f);
		const char* cn[] = {"operand not ready (X1)", "load after store", "external RAM port", "address register", "no instruction (jumps)"};
		for(int i = 0; i < 5; ++i) printf("  cause %-24s %.1f\n", cn[i], double(cause[i]) * f);
		const char* c[] = {"none", "jmp", "jcc", "bittest", "rts", "rti", "do", "dof", "enddo", "brk", "rep", "wait", "andi", "ori", "bad"};
		for(int i = 0; i < 32; ++i) if(flushBy[i]) printf("  flush %-10s %.1f\n", i == 31 ? "interrupt" : i == 30 ? "loop" : i < 15 ? c[i] : "?", double(flushBy[i]) * f);
	}
	if(getenv("HOT"))
	{
		std::map<std::string, Hot> kind; for(auto& [pc, h] : hot) { auto d = disasm(pc).substr(16); d = d.substr(0, d.find(' ')); auto& k = kind[d]; k.n += h.n; k.ref += h.ref; k.rtl += h.rtl; }
		std::vector<std::pair<int64_t, std::string>> v; for(auto& [k, h] : kind) v.emplace_back(int64_t(h.rtl) - int64_t(h.ref), k); std::sort(v.rbegin(), v.rend());
		puts("instructions losing most against the chip (per 1000 instructions: count, chip cycles, rtl cycles)");
		for(size_t i = 0; i < v.size() && i < 22; ++i) { auto& h = kind[v[i].second]; const double f = 1000.0 / double(perfIns); printf("  %-8s %7.2f %7.2f %7.2f\n", v[i].second.c_str(), h.n * f, h.ref * f, h.rtl * f); }
	}
	printf("done: %llu instructions retired, %llu cycles (%.3f cpi), errors %d\n", (unsigned long long)retired,
		(unsigned long long)g_cycle, retired ? double(g_cycle) / double(retired) : 0.0, errors);
	fflush(stdout);
	g_stop = true;
	pumpRun = false;
	g_cvNotFull.notify_all();
	g_cvNotEmpty.notify_all();
	refThread.detach();
	_exit(errors ? 1 : 0);
}
