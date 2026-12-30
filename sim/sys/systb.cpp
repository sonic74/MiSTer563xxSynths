// System test: the Virus A firmware on either the RTL DSP or gearmulator's DSP (reference), both driven by
// gearmulator's HLE microcontroller with one identical host schedule keyed to the audio frame number.
// usage: systb rtl|ref <rom.mid> <out.wav> [seconds] [test: chord|voices]
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
#include <thread>
#include <cmath>
#include <map>
#include <functional>
#include <string>
#include <atomic>
#include <algorithm>
#include "virusLib/romloader.h"
#include "virusLib/dspSingle.h"
#include "virusLib/microcontroller.h"
#include "synthLib/wavWriter.h"
#include "dsp56kEmu/dsp.h"
#include "dsp56kEmu/hdi08.h"
#include "Vdsp56303.h"
#include "Vdsp56303___024root.h"
#include "verilated.h"
using namespace virusLib;

static bool g_voices = false, g_mono = false;

// test "words": the words of a file (WORDS=file, "frame flags word", see replay.cpp) instead of gearmulator's microcontroller
struct Word { int64_t t; int f; uint32_t d; };
static std::vector<Word> g_words; static size_t g_wi = 0; static dsp56k::HDI08* g_hdi = nullptr;
static void wordFrame(const int64_t f)
{
	static int left = 0; static uint32_t inPreset = 0, last = 0, lastf = 0; static bool wait = false; auto& h = *g_hdi;
	while(h.hasTX()) { const uint32_t t = h.readTX(); if(left) { if(!--left) { wait = false; printf("%lld: answer\n", (long long)f); } } else if(t == 0xf400f4) left = 86; }
	while(g_wi < g_words.size() && f >= g_words[g_wi].t && h.rxData().size() < 8)
	{
		const auto& w = g_words[g_wi]; if(wait && w.d == 0xf47555) break;
		if(uint32_t(w.f) != lastf) { if(!h.rxData().empty()) break; h.setHostFlags(w.f & 1, w.f >> 1); lastf = w.f; }
		h.writeRX(&w.d, 1); ++g_wi;
		if(inPreset && inPreset-- == 86) wait = (w.d >> 16) < 6;
		if(last == 0xf47555) { inPreset = 86; printf("%lld: preset %06x\n", (long long)f, w.d); }
		last = w.d;
	}
}

// host actions of one audio frame, the same for both DSPs
static void hostFrame(Microcontroller& mc, const uint64_t _f)
{
	// SHIFT: start-up of the firmware takes a slightly different number of audio frames on the two DSPs
	static const int64_t shift = getenv("SHIFT") ? atoi(getenv("SHIFT")) : 0;
	const uint64_t f = static_cast<int64_t>(_f) > shift ? _f - shift : 0;
	if(!g_words.empty()) { wordFrame(int64_t(_f)); return; }
	mc.getMidiQueue(0).onAudioWritten();
	mc.process();
	if(!f) return;
	auto midi = [&](uint8_t a, uint8_t b, uint8_t c) { mc.sendMIDI(synthLib::SMidiEvent(synthLib::MidiEventSource::Host, a, b, c)); };
	if(f == 2040) mc.sendInitControlCommands(127);
	if(f == 2048) mc.createDefaultState();
	if(f <= 2048) return;
	static const uint64_t on = getenv("ON") ? strtoull(getenv("ON"), nullptr, 0) : 6000;
	if(g_mono)
	{
		// one event at a time: can be sent over serial MIDI without crossing a processing block (see sim/core)
		if(f < 5960 || (f - 5960) % 512) return;
		const uint64_t k = (f - 5960) / 512;
		if(k == 0) midi(0x90, 60, 100);
		else if(k < 40) midi(0xb0, 40, (k * 3) & 127);
		else if(k == 40) midi(0x80, 60, 0);
		else if(k == 60) midi(0xc0, 3, 0);
		else if(k == 70) midi(0x90, 48, 110);
		else if(k == 74) midi(0x90, 55, 110);
		else if(k == 100) midi(0x80, 48, 0);
		else if(k == 101) midi(0x80, 55, 0);
	}
	else if(!g_voices)
	{
		if(f == on) for(int n : {60, 64, 67}) midi(0x90, n, 100);
		if(f > on && f < on + 50000 && (f - on) % 512 == 0) midi(0xb0, 40, ((f - on) / 512) & 127);
		if(f == on + 50000) for(int n : {60, 64, 67}) midi(0x80, n, 0);
	}
	else
	{
		// different programs, 16 notes each (more than the 12 voices of the Virus A)
		const uint64_t seg = 24000, k = (f - on) / seg, r = (f - on) % seg;
		if(f >= on)
		{
			if(r == 0) midi(0xc0, static_cast<uint8_t>(k * 7 + 1), 0);
			for(int i = 0; i < 16; ++i)
			{
				if(r == 3000 + i * 300u) midi(0x90, 36 + i * 3, 110);
				if(r == 20000 + i * 10u) midi(0x80, 36 + i * 3, 0);
			}
		}
	}
	if(f % 64 == 0) mc.refillMidiQueues();
}

static void dumpMem(const char* tag, const std::function<uint32_t(int, uint32_t)>& rd)
{
	const std::string fn = std::string("out/dump_") + tag + ".bin";
	FILE* f = fopen(fn.c_str(), "wb");
	auto w = [&](uint32_t v) { v &= 0xffffff; fwrite(&v, 4, 1, f); };
	for(int a = 0; a < 3; ++a) for(uint32_t i = 0; i < 0x1000; ++i) w(rd(a, i));
	for(uint32_t i = 0x20000; i < 0x40000; ++i) w(rd(0, i));
	fclose(f);
}
// firmware load meter: highest output position (samples of the block already played) when a block was finished
static void loadMeter(uint64_t f, uint32_t v) { static int32_t mx = -999999; const int32_t x = static_cast<int32_t>(v << 8) >> 8; if(x > -0x700000) mx = std::max(mx, x); if(f % 1024 == 0) { printf("LOAD %llu %d\n", (unsigned long long)f, mx); mx = -999999; } }
// instruction trace (interrupt code excluded): pc, a, b, x, y as 64 bit words
static FILE* g_trace = nullptr;
static uint64_t g_t0 = 0, g_t1 = 0;
static void traceOut(uint32_t pc, uint64_t a, uint64_t b, uint64_t x, uint64_t y, uint64_t rr) { const uint64_t w[6] = {pc, a, b, x, y, rr}; fwrite(w, 8, 6, g_trace); }
static std::atomic<uint64_t> g_frame{0};
static void refExec(dsp56k::DSP* d, dsp56k::TWord pc)
{
	if(!g_trace || g_frame < g_t0 || g_frame >= g_t1 || d->getProcessingMode() == dsp56k::DSP::LongInterrupt) return;
	const auto& r = d->regs();
	auto s56 = [](uint64_t v) { return (v >> 8) & 0xffffffffffffffull; };
	traceOut(pc, s56(r.a.var), s56(r.b.var), r.x.var & 0xffffffffffffull, r.y.var & 0xffffffffffffull, (uint64_t(r.r[0].var & 0xffffff) << 24) | (r.r[4].var & 0xffffff));
}
static float sample(uint32_t v) { return static_cast<float>(static_cast<int32_t>(v << 8) >> 8) / 8388608.0f; }

static void finish(const char* file, const std::vector<float>& wav)
{
	synthLib::WavWriter w;
	w.write(file, 32, true, 2, 46875, wav);
	float peak = 0;
	for(auto v : wav) peak = std::max(peak, std::fabs(v));
	printf("wrote %zu frames, peak %f\n", wav.size() / 2, peak);
	if(g_trace) fclose(g_trace);
	fflush(stdout);
	_exit(0);
}

int main(int argc, char* argv[])
{
	if(argc < 4) { printf("usage: systb rtl|ref rom.mid out.wav [seconds] [chord|voices]\n"); return 1; }
	const bool ref = !strcmp(argv[1], "ref");
	const double seconds = argc > 4 ? atof(argv[4]) : 2.0;
	g_voices = argc > 5 && !strcmp(argv[5], "voices");
	const uint64_t dumpAt = getenv("DUMP") ? strtoull(getenv("DUMP"), nullptr, 0) : 0;
	if(getenv("TRACE")) { sscanf(getenv("TRACE"), "%lu,%lu", &g_t0, &g_t1); g_trace = fopen(ref ? "out/trace_ref.bin" : "out/trace_rtl.bin", "wb"); }
	g_mono = argc > 5 && !strcmp(argv[5], "mono");
	const uint64_t maxFrames = static_cast<uint64_t>(seconds * 46875);

	const auto rom = ROMLoader::findROM(argv[2], DeviceModel::A);
	if(!rom.isValid()) { printf("invalid rom\n"); return 1; }
	DspSingle dsp(0x40000, false, nullptr, true);
	Microcontroller mc(dsp, rom, false);
	g_hdi = &dsp.getHDI08(); if(getenv("WORDS")) { FILE* wf = fopen(getenv("WORDS"), "r"); long long t; int fl; unsigned d; while(fscanf(wf, "%lld %d %x", &t, &fl, &d) == 3) g_words.push_back({t, fl, d}); fclose(wf); }
	std::vector<float> wav;
	wav.reserve(maxFrames * 2 + 16);

	if(ref)
	{
		if(g_trace) dsp56k::g_traceHooks.onExec = refExec;
		uint64_t frames = 0;
		std::atomic<bool> done{false};
		auto& audio = dsp.getAudio();
		while(audio.getAudioInputs().size() < 1024) audio.getAudioInputs().push_back({});
		audio.setCallback([&](dsp56k::Audio* a)
		{
			if(done) return;
			const auto fr = a->getAudioOutputs().pop_front();
			a->getAudioInputs().push_back({});
			wav.push_back(sample(fr[0][0]));
			wav.push_back(sample(fr[1][0]));
			++frames; g_frame = frames;
			if(frames == 2040) dsp.disableESSI1();
			hostFrame(mc, frames);
			loadMeter(frames, dsp.getMemory().get(dsp56k::MemArea_P, 0x2e65a));
			if(frames == dumpAt) dumpMem("ref", [&](int ar, uint32_t ad) { return dsp.getMemory().get(static_cast<dsp56k::EMemArea>(ar), ad); });
			if(frames >= maxFrames) done = true;
		});
		if(getenv("REFSPEED")) dsp.getEsxiClock().setSpeedPercent(atoi(getenv("REFSPEED")));
		if(getenv("REFCYCLES")) dsp.getEsxiClock().setClockSource(dsp56k::EsxiClock::ClockSource::Cycles);
		auto boot = rom.bootDSP(dsp);
		dsp.startDSPThread(false);
		boot.detach();
		while(!done) std::this_thread::sleep_for(std::chrono::milliseconds(20));
		finish(argv[3], wav);
	}

	auto boot = rom.bootDSP(dsp);
	boot.detach();
	auto& hdi = dsp.getHDI08();
	Verilated::commandArgs(argc, argv);
	auto& T = *new Vdsp56303;
	auto* r = T.rootp;
	auto tick = [&] { T.clk = 1; T.eval(); T.clk = 0; T.eval(); };
	T.rst = 1; T.reset_pc = 0x100; T.h_we = 0; T.host_rx_wr = 0; T.host_tx_rd = 0;
	tick();
	for(uint32_t a = 0; a < 0x1000; ++a)
	{
		T.h_we = 1; T.h_space = 0; T.h_addr = a; T.h_wdata = dsp.getMemory().get(dsp56k::MemArea_P, a);
		tick();
	}
	T.h_we = 0;
	for(int i = 0; i < 4; ++i) tick();
	T.rst = 0;

	uint64_t frames = 0, retired = 0, rtlOverrun = 0, cyc = 0, ex = 0;
	uint32_t lastFlags = 0;
	// optional host word rate limit in DSP clocks (the emulator raises at most one RX interrupt per 200 instructions)
	const uint64_t rxGap = getenv("RXGAP") ? strtoull(getenv("RXGAP"), nullptr, 0) : 0;
	uint64_t lastRx = 0;
	for(; frames < maxFrames; ++cyc)
	{
		// host flags travel in band, in front of the data written after them
		T.host_rx_wr = 0;
		const uint32_t flags = (hdi.readStatusRegister() >> 3) & 3;
		if(flags != lastFlags && !T.host_rx_full) { T.host_rx_wr = 1; T.host_rx_data = 0x1000000 | flags; lastFlags = flags; }
		else if(!T.host_rx_full && hdi.hasRXData() && (frames < 2000 || cyc - lastRx >= rxGap)) { lastRx = cyc; T.host_rx_wr = 1; T.host_rx_data = hdi.readRX(dsp56k::Nop); }
		T.host_tx_rd = 0;
		T.eval();
		if(!T.host_tx_empty) { hdi.writeTX(T.host_tx_data); T.host_tx_rd = 1; T.eval(); }

		if(T.dbg_unimpl) { printf("unimplemented instruction at pc %06x\n", (unsigned)T.dbg_retire_pc); break; }
		if(T.dbg_retire) ++retired;
		static bool lastRep = false;   // the reference logs a repeated instruction with its REP
#define K(x) r->dsp56303__DOT__core__DOT__##x
		if(g_trace && frames >= g_t0 && frames < g_t1 && T.dbg_retire && !K(in_long_int) && !K(dbg_retire_int) && !lastRep)
			traceOut(T.dbg_retire_pc, K(ra), K(rb), (uint64_t(K(x1)) << 24) | K(x0), (uint64_t(K(y1)) << 24) | K(y0), (uint64_t(K(rr)[0]) << 24) | K(rr)[4]);
		if(T.dbg_retire && !K(in_long_int) && !K(dbg_retire_int)) lastRep = K(dbg_cls) == 10;
		if(r->dsp56303__DOT__irq_ack && r->dsp56303__DOT__irq_ack_vector == 0x32) ++ex, printf("ESSI rx exception at frame %llu\n", (unsigned long long)frames);
		if(r->dsp56303__DOT__irq_ack && r->dsp56303__DOT__irq_ack_vector == 0x38) ++ex, printf("ESSI tx exception at frame %llu\n", (unsigned long long)frames);
		if(T.audio_strobe)
		{
			wav.push_back(sample(T.audio_l));
			wav.push_back(sample(T.audio_r));
			++frames;
			hostFrame(mc, frames);
			loadMeter(frames, r->dsp56303__DOT__mem__DOT__ext__DOT__mem[0xe65a]);
			if(frames == dumpAt) dumpMem("rtl", [&](int ar, uint32_t ad) -> uint32_t { return ad >= 0x20000 ? r->dsp56303__DOT__mem__DOT__ext__DOT__mem[ad - 0x20000] : ar == 0 ? r->dsp56303__DOT__mem__DOT__pint__DOT__mem[ad] : ar == 1 ? r->dsp56303__DOT__mem__DOT__xint__DOT__mem[ad] : r->dsp56303__DOT__mem__DOT__yint__DOT__mem[ad]; });
			if(frames % 9375 == 0) { printf("frame %llu: %.1f instr/frame\n", (unsigned long long)frames, double(retired) / double(frames)); fflush(stdout); }
		}
		tick();
	}
	finish(argv[3], wav);
}
