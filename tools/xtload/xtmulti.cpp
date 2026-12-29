// DSP load of the Microwave II in multi mode: 8 instruments, all effect and filter types. usage: xtmulti lower.bin upper.bin out_prefix
// Prints, per test, the busy cycles per sample (all cycles minus the wait loops at $0755-$075b and $06ab-$06b3) and the maximum over 1 ms windows.
#include <cstdio>
#include <cstring>
#include <cmath>
#include <vector>
#include <atomic>
#include <algorithm>
#include <fstream>
#include <string>
#include <unistd.h>
#include "xtLib/xt.h"
#include "xtLib/xtHardware.h"
#include "synthLib/midiTypes.h"
#include "dsp56kEmu/dsp.h"
static dsp56k::DSP* D; static uint64_t last; static uint32_t lpc; static std::atomic<bool> on{false};
static uint64_t tot, wait, waitAll;	// cycles while measuring
static std::vector<uint32_t> busy;	// busy cycles per sample: from one call of the sample routine ($0100) to the next, minus waiting
static uint64_t lastStart, lastWait; static const char* g_prefix;
static void onExec(dsp56k::DSP* d, dsp56k::TWord pc)
{
	const uint64_t c = d->getCycles();
	const bool w = (lpc >= 0x755 && lpc <= 0x75b) || (lpc >= 0x6ab && lpc <= 0x6b3);
	if(w) waitAll += c - last;
	if(on) { tot += c - last; if(w) wait += c - last; }
	if(pc == 0x100) { if(on && lastStart) busy.push_back(uint32_t((c - lastStart) - (waitAll - lastWait))); lastStart = c; lastWait = waitAll; }
	last = c; lpc = pc;
}
// The DSP renders into a ring of 8 samples that DMA sends to the ESSI; a sample may finish up to K sample periods after its slot became free.
// Smallest clock (cycles per sample) at which the producer never falls further behind than that.
static double required(const std::vector<uint32_t>& b, int K)
{
	double lo = 1000, hi = 4000;
	for(int it = 0; it < 40; ++it) { const double B = (lo + hi) / 2; double f = 0; bool ok = true; for(size_t i = 0; i < b.size(); ++i) { f = std::max(f, i * B) + b[i]; if(f - i * B > (K + 1) * B) { ok = false; break; } } (ok ? hi : lo) = B; }
	return hi;
}
int main(int n, char** v)
{
	if(n < 4) { puts("usage: xtmulti lower.bin upper.bin out_prefix"); return 1; }
	auto rd = [](const char* f) { std::ifstream s(f, std::ios::binary); return std::vector<uint8_t>((std::istreambuf_iterator<char>(s)), {}); };
	auto a = rd(v[1]), b = rd(v[2]); std::vector<uint8_t> rom; for(size_t i = 0; i < a.size(); ++i) { rom.push_back(a[i]); rom.push_back(b[i]); }
	dsp56k::g_traceHooks.onExec = onExec; g_prefix = v[3];
	auto* xt = new xt::Xt(rom, "mw2"); D = &xt->getHardware()->getDSP().dsp(); while(!xt->isBootCompleted()) xt->process(64);
	std::vector<float> wav; double en = 0;
	std::vector<uint8_t> rx;
	auto run = [&](double sec) { en = 0; const int N = std::max(1, int(sec * 40000 / 64)); for(int k = 0; k < N; ++k) { xt->process(64); std::vector<uint8_t> m; xt->receiveMidi(m); rx.insert(rx.end(), m.begin(), m.end()); auto& o = xt->getAudioOutputs(); for(int i = 0; i < 64; ++i) for(int c = 0; c < 2; ++c) { const float f = (int32_t(o[c][i] << 8) >> 8) / 8388608.f; wav.push_back(f); en += f * f; } } en = std::sqrt(en / (N * 128)); };
	auto midi = [&](int x, int y, int z) { xt->sendMidiEvent(synthLib::SMidiEvent(synthLib::MidiEventSource::Host, x, y, z)); };
	auto sysex = [&](std::vector<uint8_t> s) { synthLib::SMidiEvent e(synthLib::MidiEventSource::Host); e.sysex.assign(s.begin(), s.end()); xt->sendMidiEvent(e); run(0.05); };
	auto lcd = [&] { std::array<char, 80> l; xt->readLCD(l); printf("LCD |%.40s|\n    |%.40s|\n", l.data(), l.data() + 40); };
	// busy cycles per sample, averaged over the run and worst 1 ms window
	auto measure = [&](const char* t) {
		run(0.3); double worst = 0, sum = 0; int cnt = 0; busy.clear(); lastStart = 0;
		for(int k = 0; k < 300; ++k) { tot = wait = 0; on = true; run(0.0016); on = false; const double bz = (tot - wait) * 2048.0 / tot; worst = std::max(worst, bz); sum += bz; ++cnt; }
		{ std::string fn = std::string(g_prefix) + "_" + t + ".busy"; for(auto& ch : fn) if(ch == ' ' || ch == ',') ch = '_'; FILE* q = fopen(fn.c_str(), "wb"); fwrite(busy.data(), 4, busy.size(), q); fclose(q); }
		const uint32_t mx = busy.empty() ? 0 : *std::max_element(busy.begin(), busy.end()); const double r7 = required(busy, 7), r6 = required(busy, 6); double bm = 0; for(auto x : busy) bm += x; bm /= std::max<size_t>(1, busy.size());
		printf("== %-34s level %.4f busy cycles/sample: mean %.0f, worst 1.6 ms %.0f, samples %zu mean %.0f max %u; needed with ring slack 7: %.0f (%.1f MHz), 6: %.0f\n", t, en, sum / cnt, worst, busy.size(), bm, mx, r7, r7 * 0.04, r6); fflush(stdout); return r7; };
	run(2); lcd();
	sysex({0xf0, 0x3e, 0x0e, 0x00, 0x17, 0x01, 0xf7}); run(1); lcd();	// mode dump: multi
	rx.clear(); sysex({0xf0, 0x3e, 0x0e, 0x00, 0x01, 0x20, 0x00, 0xf7}); run(0.3);	// request multi edit buffer
	printf("multi dump (%zu bytes):", rx.size()); for(auto c : rx) printf(" %02x", c); puts("");
	auto mpar = [&](int inst, int idx, int val) { sysex({0xf0, 0x3e, 0x0e, 0x00, 0x21, (uint8_t)inst, (uint8_t)idx, (uint8_t)val, 0xf7}); };
	auto spar = [&](int part, int idx, int val) { sysex({0xf0, 0x3e, 0x0e, 0x00, 0x20, (uint8_t)part, (uint8_t)(idx >> 7), (uint8_t)(idx & 0x7f), (uint8_t)val, 0xf7}); };
	const int progs[8] = {0, 5, 20, 40, 77, 100, 12, 60};
	for(int i = 0; i < 8; ++i) { mpar(i, 0, 0); mpar(i, 1, progs[i]); mpar(i, 2, i + 1); mpar(i, 7, 1); mpar(i, 3, 127); }
	run(1); lcd();
	rx.clear(); sysex({0xf0, 0x3e, 0x0e, 0x00, 0x01, 0x20, 0x00, 0xf7}); run(0.3);
	printf("multi dump after setup (%zu bytes):", rx.size()); for(auto c : rx) printf(" %02x", c); puts("");
	double worstAll = 0; std::string worstName;
	auto m = [&](const std::string& t) { const double w = measure(t.c_str()); if(w > worstAll) { worstAll = w; worstName = t; } };
	m("multi idle");
	const int notes[] = {36, 48, 55, 60, 64, 67, 71, 74, 79, 83};
	for(int k = 0; k < 10; ++k) midi(0x90 | (k % 8), notes[k], 100);
	m("multi 10 notes on 8 channels");
	const int fx[] = {0, 1, 2, 3, 4, 5, 6, 7, 32, 33, 34};
	if(getenv("QUICK")) goto done; for(int f : fx) { for(int i = 0; i < 8; ++i) spar(i, 76, f); for(int i = 0; i < 8; ++i) { spar(i, 81, 127); spar(i, 83, 127); spar(i, 86, 127); } m("effect " + std::to_string(f) + " on all parts"); }
	for(int i = 0; i < 8; ++i) spar(i, 76, 34);
	for(int ft = 0; ft <= 12; ++ft) for(int f2 = 0; f2 <= 1; ++f2) { for(int i = 0; i < 8; ++i) { spar(i, 64, ft); spar(i, 74, f2); } m("mod delay, filter1 " + std::to_string(ft) + " filter2 " + std::to_string(f2)); }
	// mixed: every part another effect and filter
	for(int i = 0; i < 8; ++i) { spar(i, 76, fx[i + 3]); spar(i, 64, (i * 5) % 13); spar(i, 74, i & 1); }
	done: m("mixed effects and filters");
	for(int k = 0; k < 10; ++k) midi(0x80 | (k % 8), notes[k], 0);
	for(int k = 0; k < 10; ++k) midi(0x90 | (k % 8), notes[k] + 12, 127);
	m("mixed, new notes");
	lcd();
	printf("WORST: needs %.0f cycles per sample (%s); limit at 72 MHz: 1800\n", worstAll, worstName.c_str());
	std::string fn = std::string(v[3]) + ".wav"; FILE* q = fopen(fn.c_str(), "wb"); const uint32_t d = wav.size() * 4; auto w4 = [&](uint32_t x) { fwrite(&x, 4, 1, q); }; auto w2 = [&](uint16_t x) { fwrite(&x, 2, 1, q); };
	fwrite("RIFF", 4, 1, q); w4(d + 36); fwrite("WAVEfmt ", 8, 1, q); w4(16); w2(3); w2(2); w4(40000); w4(320000); w2(8); w2(32); fwrite("data", 4, 1, q); w4(d); fwrite(wav.data(), 4, wav.size(), q); fclose(q);
	fflush(stdout); _exit(0);
}
