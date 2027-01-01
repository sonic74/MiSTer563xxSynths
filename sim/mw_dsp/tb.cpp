// Microwave II DSP alone: the RTL (rtl/mw/mw_dsp.sv) replays the host traffic that tools/xtload/xtdsp recorded in gearmulator.
// usage: tb <prefix> <seconds> [out.bin]      (reads <prefix>_boot.bin, <prefix>_host.txt, <prefix>_audio.bin)
// Words and host commands are given to the DSP at the instruction where the emulator's DSP took them: the test bench holds the core
// (dbg_hold) after the n-th instruction of the sample routine call k until the interrupt was taken. Words before the first call (boot)
// are streamed. Writes: <out.bin> = the four words of every ESSI frame, then compares them and the words sent back with the emulator.
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cstdint>
#include <vector>
#include <string>
#include <deque>
#include <algorithm>
#include "Vmw_dsp.h"
#include "verilated.h"
#include "Vmw_dsp___024root.h"

struct Ev { char t; uint64_t k; int64_t n; int w; uint32_t v; };
static bool isRep(uint32_t ir)
{
	return ((ir & 0xffc0bf) == 0x064020) || ((ir & 0xffc0bf) == 0x060020) || ((ir & 0xff00a0) == 0x0600a0) || ((ir & 0xffc0ff) == 0x06c020);
}
static bool inWait(uint32_t pc) { return (pc >= 0x755 && pc <= 0x75b) || (pc >= 0x6ab && pc <= 0x6b3); }

int main(int argc, char** argv)
{
	if(argc < 3) { puts("usage: tb <prefix> <seconds> [out.bin]"); return 1; }
	const std::string pre = argv[1];
	const double secs = atof(argv[2]);
	const std::string outFn = argc > 3 ? argv[3] : pre + "_rtl.bin";
	std::vector<uint32_t> boot(0x2001);
	{ FILE* f = fopen((pre + "_boot.bin").c_str(), "rb"); if(!f || fread(boot.data(), 4, boot.size(), f) != boot.size()) { puts("no boot file"); return 1; } fclose(f); }
	std::vector<Ev> ev, tx, nck;
	{ FILE* f = fopen((pre + "_host.txt").c_str(), "r"); char t; unsigned long long k; long long n; int w; unsigned v;
		while(fscanf(f, " %c %llu %lld %d %x", &t, &k, &n, &w, &v) == 5) (t == 'T' ? tx : t == 'N' ? nck : ev).push_back({t, k, n, w, v}); fclose(f); }
	// emulator: times through the wait loop after the routine of sample k, and the last of them in which something arrived
	std::vector<uint32_t> iters;
	std::vector<int32_t> lastIt;
	std::vector<uint32_t> wcs;	// emulator: instructions in the wait loop
	for(auto& c : nck) { if(iters.size() <= c.k) { iters.resize(c.k + 1, 1); wcs.resize(c.k + 1, 1); } iters[c.k] = c.v; wcs[c.k] = c.w; }
	lastIt.resize(iters.size() + 1, -1);
	for(auto& e : ev) if(e.w && e.k < lastIt.size()) lastIt[e.k] = std::max<int32_t>(lastIt[e.k], e.w);
	printf("%zu events to the DSP, %zu words back, start %06x\n", ev.size(), tx.size(), boot[0x2000]);

	Verilated::commandArgs(argc, argv);
	auto& T = *new Vmw_dsp;
	// DDR3 with the effects memory: busy now and then, a burst starts 25 to 60 clocks after the request, sometimes much later
	std::vector<uint32_t> ddr(0x18000); std::deque<std::pair<int, uint32_t>> rq; uint32_t rs = 1; uint64_t fxr = 0, fxw = 0;
	auto rnd = [&] { rs = rs * 1664525u + 1013904223u; return rs >> 8; };
	auto tick = [&] {
		T.fx_busy = rnd() % 8 == 0; T.fx_valid = 0;
		if(!rq.empty() && --rq.front().first <= 0) { const uint32_t a = rq.front().second; T.fx_valid = 1; T.fx_dout = (uint64_t(ddr[a + 1]) << 32) | ddr[a]; rq.pop_front(); }
		T.eval();
		if(!T.fx_busy && T.fx_we) { const uint32_t a = T.fx_addr * 2u; ++fxw; if(T.fx_be & 1) ddr[a] = T.fx_din & 0xffffff; else ddr[a + 1] = (T.fx_din >> 32) & 0xffffff; }
		if(!T.fx_busy && T.fx_rd) { ++fxr; for(int i = 0; i < 4; ++i) rq.push_back({i ? 1 : 25 + int(rnd() % 35) + (rnd() % 200 == 0 ? 400 : 0), T.fx_addr * 2u + 2 * i}); }
		T.clk = 1; T.eval(); T.clk = 0; T.eval(); };
	T.rst = 1; T.reset_pc = boot[0x2000]; T.h_we = 0; T.host_rx_wr = 0; T.host_tx_rd = 0; T.dbg_hold = 0;
	tick();
	for(int a = 0; a < 3; ++a) for(uint32_t i = 0; i < (a ? 0x800u : 0x1000u); ++i)
	{
		T.h_we = 1; T.h_space = a; T.h_addr = i; T.h_wdata = boot[(a == 0 ? 0 : a == 1 ? 0x1000 : 0x1800) + i]; tick();
	}
	T.h_we = 0; for(int i = 0; i < 4; ++i) tick(); T.rst = 0;

	const uint64_t maxCyc = static_cast<uint64_t>(secs * 72e6);
	uint64_t k = 0, cyc = 0, retired = 0, holdCyc = 0, maxHold = 0, late = 0;
	int64_t n = 0;
	bool skipNext = false;
	size_t ei = 0;              // next event
	bool pushed = false;        // its entry is in the FIFO
	uint64_t cntAtPush = 0;
	std::vector<uint32_t> rtlTx;
	FILE* out = fopen(outFn.c_str(), "wb");
	uint64_t frames = 0;
	auto entry = [](const Ev& e) -> uint32_t { return e.t == 'R' ? (e.v & 0xffffff) : e.t == 'F' ? (0x1000000 | e.v) : (0x2000000 | e.v); };
	uint32_t waitIters = 0, wc = 0; bool entered = false; bool holdDma = false;
	for(; cyc < maxCyc; ++cyc)
	{
		T.host_rx_wr = 0; T.host_tx_rd = 0; T.dbg_hold = 0; holdDma = false;
		// The wait loop handles a complete message ($06ab), so it has to run in the same samples as the emulator's: at least once if that
		// waited, not at all if it did not, up to the time through it in which the last word of the sample arrived, and not once more if
		// the emulator's loop ended right after that word. Otherwise the DMA ends it (reads of DSR0 are replaced to steer it).
		if(k > 0)
		{
			const uint32_t y22 = T.rootp->mw_dsp__DOT__mem__DOT__yint__DOT__mem[0x22];
			const uint32_t it = k < iters.size() ? iters[k] : 1;
			const int32_t li = k < lastIt.size() ? lastIt[k] : -1;
			// with words arriving while it waits: exactly as often as the emulator's, they come at the same instruction of it
			const uint32_t wce = k < wcs.size() ? wcs[k] : 1;
			bool stay, leave;
			if(!entered) { stay = wce != 0; leave = wce == 0; }	// the check behind the routine ($076b): wait loop ($0771, $0756) or not
			else
			{
				const uint32_t need = (it == 0 || li >= 0) ? it : 1;
				stay = waitIters < need;
				leave = !stay && (it == 0 || li >= 0);
			}
			T.dbg_dsr0_ovr = stay || leave; T.dbg_dsr0_val = stay ? y22 : y22 ^ 4;
			// where the loop is left by force but the DMA has not moved on yet, the RTL waits for it at the check (held), so that it
			// does not overwrite the slot that is being sent
			const uint32_t dsr0 = T.rootp->mw_dsp__DOT__periph__DOT__dsr[0];
			if(leave && (T.dbg_x1_pc == 0x76b || T.dbg_x1_pc == 0x756) && (dsr0 & ~3u) == y22) holdDma = true;
		}
		else T.dbg_dsr0_ovr = 0;
		T.eval();
		// boot: stream
		if(ei < ev.size() && ev[ei].k == 0)
		{
			if(!T.host_rx_full) { T.host_rx_wr = 1; T.host_rx_data = entry(ev[ei]); ++ei; }
		}
		else if(ei < ev.size())
		{
			const Ev& e = ev[ei];
			// position after the instruction that retires in this cycle
			uint64_t k2 = k; int64_t n2 = n;
			if(T.dbg_retire && !T.dbg_retire_int && !T.dbg_in_long && !skipNext)
			{
				if(T.dbg_retire_pc == 0x100) { ++k2; n2 = 1; } else if(!inWait(T.dbg_retire_pc)) ++n2;
			}
			uint32_t wc2 = wc; if(T.dbg_retire && !T.dbg_retire_int && !T.dbg_in_long && !skipNext && inWait(T.dbg_retire_pc) && T.dbg_retire_pc != 0x100) ++wc2;
			const bool due = k2 > e.k || (k2 == e.k && n2 >= e.n && wc2 >= e.w);
			if(due && (k2 > e.k || n2 > e.n) && !pushed) { if(late++ < 10) printf("late: event %zu %c k %llu n %lld at k %llu n %lld\n", ei, e.t, (unsigned long long)e.k, (long long)e.n, (unsigned long long)k2, (long long)n2); }
			if(due)
			{
				// keep the next instruction outside of interrupts from going on
				if(!T.dbg_x1_tag && !T.dbg_in_long) { T.dbg_hold = 1; ++holdCyc; }
				if(!pushed && T.host_rx_count == 0) { T.host_rx_wr = 1; T.host_rx_data = entry(e); pushed = true; cntAtPush = cyc; }
			}
		}
		if(holdDma) T.dbg_hold = 1;
		T.eval();
		if(!T.host_tx_empty) { rtlTx.push_back(T.host_tx_data); T.host_tx_rd = 1; T.eval(); }
		if(T.dbg_unimpl) { printf("unimplemented instruction at %06x\n", (unsigned)T.dbg_retire_pc); break; }
		if(T.dbg_retire)
		{
			++retired;
			const bool isr = T.dbg_retire_int || T.dbg_in_long;
			if(!isr)
			{
				if(skipNext) skipNext = false;
				else if(T.dbg_retire_pc == 0x100)
				{
					static size_t ci = 0; static int bad = 0;
					while(ci < nck.size() && nck[ci].k < k) ++ci;
					if(k && ci < nck.size() && nck[ci].k == k && (nck[ci].n != n || (lastIt[k] >= 0 && (uint32_t)nck[ci].w != wc)) && bad++ < 20) printf("sample %llu: %lld instructions, %u in the wait loop (%u times), emulator %lld, %d (%u)\n", (unsigned long long)k, (long long)n, wc, waitIters, (long long)nck[ci].n, nck[ci].w, nck[ci].v);
					++k; n = 1; waitIters = 0; wc = 0; entered = false;
				}
				else if(!inWait(T.dbg_retire_pc)) ++n;
				if(T.dbg_retire_pc == 0x755) ++waitIters;
				if(T.dbg_retire_pc == 0x771) entered = true;
				if(inWait(T.dbg_retire_pc)) ++wc;
				if(isRep(T.dbg_retire_ir)) skipNext = true;
			}
		}
		static const long dbgEv = getenv("DBGEV") ? atol(getenv("DBGEV")) : -1;
		if(dbgEv >= 0 && (long)ei >= dbgEv && (long)ei <= dbgEv + 2)
		{
			auto* r = T.rootp;
			printf("c%llu ev %zu k %llu n %lld hold %d push %d cnt %u pend60 %d act %d irqp %d ack %d hiw %d ret %d pc %06x int %d x1 %06x/%d\n", (unsigned long long)cyc, ei, (unsigned long long)k, (long long)n,
				T.dbg_hold, T.host_rx_wr, (unsigned)T.host_rx_count, (int)((r->mw_dsp__DOT__periph__DOT__pend >> 0x30) & 1), 0,
				r->mw_dsp__DOT__irq_pending, r->mw_dsp__DOT__irq_ack, r->mw_dsp__DOT__periph__DOT__hi_rx_wait, T.dbg_retire, (unsigned)T.dbg_retire_pc, T.dbg_retire_int, (unsigned)T.dbg_x1_pc, T.dbg_x1_tag);
			printf("   va %d vm %d v1v %d v2v %d iq %d fpc %06x ifc %d infl %d f2v %d sr %06x la %06x lc %06x early %d\n", r->mw_dsp__DOT__core__DOT__va, r->mw_dsp__DOT__core__DOT__vm, r->mw_dsp__DOT__core__DOT__v1v, r->mw_dsp__DOT__core__DOT__v2v,
				r->mw_dsp__DOT__core__DOT__iq_cnt, r->mw_dsp__DOT__core__DOT__fpc, r->mw_dsp__DOT__core__DOT__int_fcnt, r->mw_dsp__DOT__core__DOT__f_inflight, r->mw_dsp__DOT__core__DOT__f2_v,
				r->mw_dsp__DOT__core__DOT__sr_r, r->mw_dsp__DOT__core__DOT__la, r->mw_dsp__DOT__core__DOT__lc, r->mw_dsp__DOT__core__DOT__early);
		}
		tick();
		if(T.audio_strobe) { fwrite(&T.audio4, 4, 3, out); ++frames; }
		// the pushed entry is done when it left the FIFO
		if(pushed && cyc > cntAtPush && T.host_rx_count == 0) { pushed = false; ++ei; }
		static uint64_t run = 0; run = T.dbg_hold ? run + 1 : 0;
		if(T.dbg_hold) { maxHold = std::max(maxHold, run); if(run > 100000) { auto* r = T.rootp;
			printf("hold: rx count %u, irq_pending %d level %d vector %02x, sr %06x, hcr %06x, iprp %06x, hi_rx_wait %d, x1 pc %06x tag %d, in_long %d\n", (unsigned)T.host_rx_count,
				r->mw_dsp__DOT__irq_pending, r->mw_dsp__DOT__irq_level, r->mw_dsp__DOT__irq_vector, r->mw_dsp__DOT__core__DOT__sr_r, r->mw_dsp__DOT__periph__DOT__hcr,
				r->mw_dsp__DOT__periph__DOT__iprp, r->mw_dsp__DOT__periph__DOT__hi_rx_wait, (unsigned)T.dbg_x1_pc, T.dbg_x1_tag, T.dbg_in_long);
			printf("stuck at event %zu (%c k %llu n %lld)\n", ei, ev[ei].t, (unsigned long long)ev[ei].k, (long long)ev[ei].n); break; } }
		if(cyc % 7200000 == 0) { printf("%.1f s: sample %llu, event %zu, %llu instructions, %llu frames\n", cyc / 72e6, (unsigned long long)k, ei, (unsigned long long)retired, (unsigned long long)frames); fflush(stdout); }
	}
	fclose(out);
	printf("end: sample %llu, events %zu/%zu, %llu late, hold cycles %llu (longest %llu), frames %llu\n", (unsigned long long)k, ei, ev.size(), (unsigned long long)late, (unsigned long long)holdCyc, (unsigned long long)maxHold, (unsigned long long)frames);
	printf("DDR3: %llu lines read, %llu words written\n", (unsigned long long)fxr, (unsigned long long)fxw);
	size_t same = 0; while(same < rtlTx.size() && same < tx.size() && rtlTx[same] == (tx[same].v & 0xffffff)) ++same;
	printf("words back: rtl %zu, emulator %zu (up to the end of the run), first %zu identical\n", rtlTx.size(), tx.size(), same);
	if(same < rtlTx.size() && same < tx.size()) printf("  first difference at %zu: rtl %06x emulator %06x\n", same, rtlTx[same], tx[same].v);
	return 0;
}
