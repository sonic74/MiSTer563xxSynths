// How busy is the DSP of the Waldorf microQ, and how much memory does it use?
// usage: [SPEED=61] mqload firmware.bin out_prefix [programs...]     (firmware.bin starts with "2.23"; programs 0-299 = A001-C100)
// SPEED: DSP clock in percent of the original 118.54 MHz; 61 = about 72 MHz. The firmware works in blocks of 16 samples, waits for the
// next one at $118-$121 and $1db-$1e4, and calls $382 once per voice. In between it looks at the DMA and drops the rest of the voices when
// the time of the block is over ($c94-$cbf).
// Writes cycles per program address for every measurement and a listing of all code that was executed.
#include <cstdio>
#include <cmath>
#include <cstdlib>
#include <vector>
#include <atomic>
#include <algorithm>
#include <fstream>
#include <string>
#include <unistd.h>
#include "mqLib/microq.h"
#include "mqLib/mqhardware.h"
#include "synthLib/midiTypes.h"
#include "dsp56kEmu/dsp.h"
#include "dsp56kEmu/disasm.h"
#include "dsp56kEmu/opcodes.h"
static constexpr uint32_t PN = 0x2000;	// the program stays in the internal memory (checked: ext)
static dsp56k::DSP* D; static uint64_t last, instr, intAcc, extAcc, extP; static uint32_t lpc;
static std::vector<uint64_t> cyc(PN), cnt(PN), ever(PN); static std::vector<uint8_t> acc[3];
static std::atomic<bool> on{false}; static std::atomic<int> rst{0};
static void onExec(dsp56k::DSP* d, dsp56k::TWord pc)
{
	const uint64_t c = d->getCycles();
	if(rst) { std::fill(cyc.begin(), cyc.end(), 0); std::fill(cnt.begin(), cnt.end(), 0); instr = intAcc = extAcc = 0; last = c; rst = 0; }
	if(pc >= PN) { ++extP; pc &= PN - 1; }
	if(on) { cyc[lpc] += c - last; ++cnt[pc]; ++instr; }
	++ever[pc]; last = c; lpc = pc;
}
static void onMem(dsp56k::EMemArea a, dsp56k::TWord ad, bool w, dsp56k::TWord)
{
	if(a > 2 || ad >= 0xff0000) return;
	if(ad < acc[a].size()) acc[a][ad] |= w ? 2 : 1;
	if(on) { if(ad >= 0x2000) ++extAcc; else ++intAcc; }
}
int main(int n, char** v)
{
	std::ifstream f(v[1], std::ios::binary); std::vector<uint8_t> rom((std::istreambuf_iterator<char>(f)), {});
	for(auto& x : acc) x.resize(0x800000);
	dsp56k::g_traceHooks.onExec = onExec; dsp56k::g_traceHooks.onMem = onMem;
	auto* mq = new mqLib::MicroQ(mqLib::BootMode::Default, rom, "mq"); D = &mq->getHardware()->getDSP().dsp();
	double en = 0; const int speed = getenv("SPEED") ? atoi(getenv("SPEED")) : 100; double cps = 2688;
	auto run = [&](double sec) { en = 0; const int N = std::max(1, int(sec * 44100 / 64)); for(int k = 0; k < N; ++k) { mq->process(64); auto& o = mq->getAudioOutputs(); for(int i = 0; i < 64; ++i) for(int c = 0; c < 2; ++c) { const double s = (int32_t(o[c][i] << 8) >> 8) / 8388608.; en += s * s; } } en = std::sqrt(en / (N * 128)); };
	auto lcd = [&] { std::array<char, 40> l; mq->readLCD(l); std::string s(l.begin(), l.end()); for(auto& c : s) if(c < 32 || c > 126) c = '?'; return s.substr(0, 20) + "|" + s.substr(20); };
	auto midi = [&](int a, int b, int c) { mq->sendMidiEvent(synthLib::SMidiEvent(synthLib::MidiEventSource::Host, a, b, c)); };
	while(!mq->isBootCompleted()) mq->process(64);
	mq->setButton(mqLib::Buttons::ButtonType::Play, false); printf("booted\n"); run(4); printf("LCD %s\n", lcd().c_str()); fflush(stdout);
	{ synthLib::SMidiEvent e(synthLib::MidiEventSource::Host); e.sysex = {0xf0, 0x3e, 0x10, 0x7f, 0x24, 0, 57, 2, 0xf7}; mq->sendMidiEvent(e); run(0.3); }	// program change reception on, with bank
	if(speed != 100) { mq->getHardware()->getDSP().getPeriph().getEsaiClock().setSpeedPercent(speed); cps = 2688. * speed / 100; run(1); }
	for(auto& x : acc) std::fill(x.begin(), x.end(), 0);	// without the memory test at the start
	auto measure = [&](const std::string& t, double sec) {
		rst = 1; on = true; run(0.005); while(rst) run(0.002); run(sec); on = false; run(0.003);
		uint64_t tot = 0; for(auto c : cyc) tot += c; 
		const double blocks = cnt[0x14b]; const uint64_t w = cyc[0x118] + cyc[0x121] + cyc[0x1db] + cyc[0x1e4];
		printf("%-10s level %.4f, per sample: %.0f cycles, busy %.0f, %.0f instr, accesses internal %.0f external %.0f; voices %.2f, blocks %.1f%%\n", t.c_str(), en, tot / blocks / 16, (tot - w) / blocks / 16, instr / blocks / 16, intAcc / blocks / 16, extAcc / blocks / 16, cnt[0x382] / blocks, 100 * blocks * 16 * cps / tot); fflush(stdout);
		FILE* q = fopen((std::string(v[2]) + "_" + t + ".txt").c_str(), "w"); for(uint32_t i = 0; i < PN; ++i) if(cnt[i] || cyc[i]) fprintf(q, "%04x %llu %llu\n", i, (unsigned long long)cnt[i], (unsigned long long)cyc[i]); fclose(q); };
	measure("idle", 0.2);
	for(int p = 3; p < n; ++p)
	{
		midi(0xb0, 0, 0); midi(0xb0, 32, 64 + atoi(v[p]) / 100); midi(0xc0, atoi(v[p]) % 100, 0); run(0.6); printf("LCD %s\n", lcd().c_str()); int h = 0;
		for(int want : {1, 4, 8, 16, 32}) { while(h < want) { midi(0x90, 36 + 2 * h++, 100); run(0.004); } run(0.15); char t[40]; snprintf(t, 40, "p%03d_%02d", atoi(v[p]), want); measure(t, 0.15); }
		for(int i = 0; i < 32; ++i) midi(0x80, 36 + 2 * i, 0); run(0.5);
	}
	dsp56k::Opcodes ops; dsp56k::Disassembler dis(ops); FILE* q = fopen((std::string(v[2]) + ".asm").c_str(), "w"); int used = 0, hi = 0;
	for(uint32_t i = 0; i < PN;) { dsp56k::TWord a, b; D->memory().getOpcode(i, a, b); std::string s; const int l = std::max(1, int(dis.disassemble(s, a, b, 0, 0, i))); if(ever[i]) { used += l; hi = i; fprintf(q, "%04x %06x %s\n", i, a, s.c_str()); } i += l; }
	fclose(q); printf("program: %d words executed, highest %04x, %llu instructions fetched from external memory\n", used, hi, (unsigned long long)extP);
	for(int ar = 0; ar < 3; ++ar) { printf("%c data:", "PXY"[ar]); int st = -1, lu = -1, w = 0; for(int i = 0; i < 0x800000; ++i) if(acc[ar][i]) { ++w; if(st < 0) st = i; else if(i - lu > 0x400) { printf(" %x-%x", st, lu); st = i; } lu = i; } if(st >= 0) printf(" %x-%x", st, lu); printf(" (%d words)\n", w); }
	auto per = [&](int a) { return D->getPeriph(0)->read(a, dsp56k::Nop); };
	printf("BCR %06x PCTL %06x OMR %06x AAR0-3 %06x %06x %06x %06x\n", per(0xfffffb), per(0xfffffd), D->regs().omr.toWord(), per(0xfffff9), per(0xfffff8), per(0xfffff7), per(0xfffff6));
	fflush(stdout); _exit(0);
}
