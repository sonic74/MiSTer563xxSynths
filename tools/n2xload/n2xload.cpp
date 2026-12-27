// How busy are the two DSPs of the Nord Lead 2x? Cycles per program address, for a growing number of held notes.
// usage: n2xload rom.bin out_prefix [program changes...]
#include <cstdio>
#include <cstring>
#include <cmath>
#include <vector>
#include <map>
#include <atomic>
#include <algorithm>
#include <fstream>
#include <unistd.h>
#include "n2xLib/n2xhardware.h"
#include "dsp56kEmu/dsp.h"
#include "dsp56kEmu/disasm.h"
#include "dsp56kEmu/opcodes.h"
struct Stat { dsp56k::DSP* dsp = nullptr; uint64_t last = 0, instr = 0, intr = 0; uint32_t pc = 0; std::vector<uint64_t> cyc = std::vector<uint64_t>(0x10000), cnt = std::vector<uint64_t>(0x10000), ever = std::vector<uint64_t>(0x10000); };
static Stat g[2]; static std::atomic<bool> on{false}; static std::atomic<int> reset[2];
static thread_local int cur = -1; static uint8_t acc[2][3][0x10000];
static void onExec(dsp56k::DSP* d, dsp56k::TWord pc)
{
	if(cur < 0 || g[cur].dsp != d) { cur = g[0].dsp == d ? 0 : g[1].dsp == d ? 1 : -1; if(cur < 0) return; }
	auto& s = g[cur]; const uint64_t c = d->getCycles();
	if(reset[cur]) { std::fill(s.cyc.begin(), s.cyc.end(), 0); std::fill(s.cnt.begin(), s.cnt.end(), 0); s.instr = 0; s.last = c; reset[cur] = 0; }
	if(on) { s.cyc[s.pc & 0xffff] += c - s.last; ++s.cnt[pc & 0xffff]; ++s.instr; }
	++s.ever[pc & 0xffff]; s.last = c; s.pc = pc;
}
static void onMem(dsp56k::EMemArea a, dsp56k::TWord ad, bool w, dsp56k::TWord) { if(cur >= 0 && a <= 2 && ad < 0x10000) acc[cur][a][ad] |= w ? 2 : 1; }
int main(int n, char** v)
{
	std::ifstream f(v[1], std::ios::binary); std::vector<uint8_t> rom((std::istreambuf_iterator<char>(f)), {});
	auto* hw = new n2x::Hardware(rom, "nl2x"); g[0].dsp = &hw->getDSPA().dsp(); g[1].dsp = &hw->getDSPB().dsp(); dsp56k::g_traceHooks.onExec = onExec; dsp56k::g_traceHooks.onMem = onMem;
	std::vector<float> wav; double en = 0; uint64_t frames = 0;
	auto run = [&](double sec) { en = 0; const uint64_t N = uint64_t(sec * n2x::g_samplerate / 64); for(uint64_t b = 0; b < N; ++b) { hw->processAudio(64, 64); auto& o = hw->getAudioOutputs(); for(int i = 0; i < 64; ++i) { const float l = (int32_t(o[0][i] << 8) >> 8) / 8388608.f + (int32_t(o[2][i] << 8) >> 8) / 8388608.f, r = (int32_t(o[1][i] << 8) >> 8) / 8388608.f + (int32_t(o[3][i] << 8) >> 8) / 8388608.f; wav.push_back(l); wav.push_back(r); en += l * l + r * r; } frames += 64; } en = std::sqrt(en / (N * 128)); };
	auto midi = [&](int a, int b, int c) { hw->sendMidi(synthLib::SMidiEvent(synthLib::MidiEventSource::Host, a, b, c)); };
	auto measure = [&](const char* t, double sec) {
		run(0.4); reset[0] = reset[1] = 1; on = true; run(0.01); while(reset[0] || reset[1]) run(0.001); run(sec); on = false; run(0.002);
		printf("== %s, level %.4f\n", t, en);
		for(int k = 0; k < 2; ++k) { auto& s = g[k]; uint64_t tot = 0; for(auto c : s.cyc) tot += c; printf(" DSP %c: %.0f cycles/s (%.1f per sample), %.2f cycles per instruction; top:", 'A' + k, double(tot) / sec, double(tot) / sec / n2x::g_samplerate, double(tot) / s.instr); std::vector<int> ix(0x10000); for(int i = 0; i < 0x10000; ++i) ix[i] = i; std::partial_sort(ix.begin(), ix.begin() + 8, ix.end(), [&](int a, int b) { return s.cyc[a] > s.cyc[b]; }); for(int i = 0; i < 8; ++i) printf(" %04x:%.1f%%", ix[i], 100. * s.cyc[ix[i]] / tot); puts(""); 
			char fn[200]; snprintf(fn, 200, "%s_%c_%s.txt", v[2], 'A' + k, t); FILE* q = fopen(fn, "w"); for(int i = 0; i < 0x10000; ++i) if(s.cnt[i] || s.cyc[i]) fprintf(q, "%04x %llu %llu\n", i, (unsigned long long)s.cnt[i], (unsigned long long)s.cyc[i]); fclose(q); }
		fflush(stdout); };
	auto slice = [&](const char* t, double sec) {
		const int wl[2] = {0x2b0, 0x2cc}, vl[2] = {0x2c5, 0x2ea}, ex[2] = {0x311, 0x336}; reset[0] = reset[1] = 1; on = true; run(0.001); while(reset[0] || reset[1]) run(0.001); run(sec); on = false; run(0.002); printf("%-14s level %.4f", t, en);
		for(int k = 0; k < 2; ++k)
		{
			auto& s = g[k]; dsp56k::Opcodes ops; dsp56k::Disassembler dis(ops); uint64_t tc = 0, w = 0, in = 0, nop = 0, vc = 0, vi = 0; const double fr = s.cnt[wl[k] - 2], n = s.cnt[vl[k]];
			for(int i = 0; i < 0x4000; ++i) { if(!s.cnt[i] && !s.cyc[i]) continue; tc += s.cyc[i]; if(i >= wl[k] && i <= wl[k] + 2) { w += s.cyc[i]; continue; } dsp56k::TWord a, b; s.dsp->memory().getOpcode(i, a, b); in += s.cnt[i]; nop += a ? 0 : s.cnt[i]; if(i >= vl[k] && (i < ex[k] || i > ex[k] + 2)) { vc += s.cyc[i]; vi += s.cnt[i]; } }
			printf(" | %c wait %5.1f busy %6.1f instr %5.1f nops %5.1f voices %4.1f voice %6.1f cyc %5.1f instr", 'A' + k, w / fr, (tc - w) / fr, in / fr, nop / fr, n / fr, vc / n, vi / n);
		}
		puts(""); fflush(stdout); };
	auto dumpEver = [&] { for(int k = 0; k < 2; ++k) { dsp56k::Opcodes ops; dsp56k::Disassembler dis(ops); char fn[200]; snprintf(fn, 200, "%s_%c.asm", v[2], 'A' + k); FILE* q = fopen(fn, "w"); int used = 0; for(uint32_t i = 0; i < 0x4000;) { dsp56k::TWord a, b; g[k].dsp->memory().getOpcode(i, a, b); std::string s; const int l = std::max(1, int(dis.disassemble(s, a, b, 0, 0, i))); if(g[k].ever[i]) { used += l; fprintf(q, "%04x %06x %s\n", i, a, s.c_str()); } i += l; } fclose(q); printf("DSP %c: %d program words executed\n", 'A' + k, used); } };
	if(getenv("BTN"))
	{
		using B = n2x::ButtonType; run(3); const int ns[] = {36, 43, 48, 52, 55, 60, 64, 67, 71, 72, 74, 76, 79, 83, 84, 86, 88, 91, 95, 96}; for(int x : ns) midi(0x90, x, 100); run(0.3); slice("start", 0.05);
		for(auto b : {std::pair{B::Osc1Shape, "Osc1Shape"}, {B::Osc2Shape, "Osc2Shape"}, {B::OscSync, "OscSync"}, {B::FilterType, "FilterType"}, {B::FilterDist, "FilterDist"}, {B::Lfo1Shape, "Lfo1Shape"}, {B::Up, "Up(program)"}}) for(int i = 0; i < 5; ++i) { hw->setButtonState(b.first, true); run(0.1); hw->setButtonState(b.first, false); run(0.1); for(int x : ns) midi(0x90, x, 100); run(0.1); slice(b.second, 0.05); }
		dumpEver(); _exit(0);
	}
	if(getenv("DEMO"))
	{
		using B = n2x::ButtonType; run(3); hw->setButtonState(B::Shift, true); run(0.2); hw->setButtonState(B::OscSync, true); run(0.5); hw->setButtonState(B::OscSync, false); hw->setButtonState(B::Shift, false);
		for(int i = 0; i < atoi(getenv("DEMO")); ++i) { char t[20]; snprintf(t, 20, "demo %.1fs", i * .25); slice(t, 0.247); } dumpEver(); _exit(0);
	}
	if(getenv("SCAN"))
	{
		run(3); const int ns[] = {36, 43, 48, 52, 55, 60, 64, 67, 71, 72, 74, 76, 79, 83, 84, 86, 88, 91, 95, 96}; const int wl[2] = {0x2b0, 0x2cc}, vl[2] = {0x2c5, 0x2ea};
		for(int p = 0; p < atoi(getenv("SCAN")); ++p)
		{
			midi(0xc0, p, 0); run(0.3); for(int x : ns) midi(0x90, x, 100); run(0.3); reset[0] = reset[1] = 1; on = true; run(0.01); while(reset[0] || reset[1]) run(0.001); run(0.15); on = false; run(0.002); printf("prog %3d level %.4f", p, en);
			for(int k = 0; k < 2; ++k)
			{
				auto& s = g[k]; dsp56k::Opcodes ops; dsp56k::Disassembler dis(ops); uint64_t tc = 0, w = 0, in = 0, nop = 0, vc = 0, vi = 0, vn = 0; const double fr = s.cnt[wl[k] - 2];
				for(int i = 0; i < 0x4000; ++i) { if(!s.cnt[i] && !s.cyc[i]) continue; tc += s.cyc[i]; if(i >= wl[k] && i <= wl[k] + 2) { w += s.cyc[i]; continue; } dsp56k::TWord a, b; s.dsp->memory().getOpcode(i, a, b); in += s.cnt[i]; nop += a ? 0 : s.cnt[i]; if(i >= vl[k] && i != (k ? 0x336 : 0x311) && i != (k ? 0x337 : 0x312) && i != (k ? 0x338 : 0x313)) { vc += s.cyc[i]; vi += s.cnt[i]; vn += a ? 0 : s.cnt[i]; } }
				printf(" | %c wait %5.1f busy %6.1f instr %5.1f nops %5.1f; voice loop %6.1f cyc %5.1f instr %4.1f nops", 'A' + k, w / fr, (tc - w) / fr, in / fr, nop / fr, vc / fr / s.cnt[vl[k]] * fr, vi / fr / s.cnt[vl[k]] * fr, vn / fr / s.cnt[vl[k]] * fr);
			}
			puts(""); fflush(stdout); for(int x : ns) midi(0x80, x, 0); run(0.05);
		}
		_exit(0);
	}
	run(3); for(int i = 3; i < n; ++i) { midi(0xc0, atoi(v[i]), 0); run(0.5); }
	measure("idle", 0.5); const int notes[] = {36, 43, 48, 52, 55, 60, 64, 67, 71, 72, 74, 76, 79, 83, 84, 86, 88, 91, 95, 96}; int h = 0;
	for(int want : {1, 2, 4, 8, 12, 16, 20}) { while(h < want) { midi(0x90, notes[h++], 100); run(0.01); } char t[32]; snprintf(t, 32, "%02dnotes", want); measure(t, 0.5); }
	for(int k = 0; k < 2; ++k) { dsp56k::Opcodes ops; dsp56k::Disassembler dis(ops); char fn[200]; snprintf(fn, 200, "%s_%c.asm", v[2], 'A' + k); FILE* q = fopen(fn, "w"); int used = 0, hi = 0; auto& m = g[k].dsp->memory(); for(uint32_t i = 0; i < 0x4000;) { dsp56k::TWord a, b; m.getOpcode(i, a, b); std::string s; const int l = std::max(1, int(dis.disassemble(s, a, b, 0, 0, i))); if(g[k].ever[i]) { used += l; hi = i; } if(g[k].ever[i]) fprintf(q, "%04x %s\n", i, s.c_str()); i += l; } fclose(q); printf("DSP %c: %d program words executed, highest %04x;", 'A' + k, used, hi);
		for(int ar = 0; ar < 3; ++ar) { int cnt = 0, mx = 0; for(int i = 0; i < 0x10000; ++i) if(acc[k][ar][i]) { ++cnt; mx = i; } printf(" %c: %d words used, highest %04x;", "XYP"[ar], cnt, mx); } puts(""); }
	{ std::string fn = std::string(v[2]) + ".wav"; FILE* q = fopen(fn.c_str(), "wb"); const uint32_t d = wav.size() * 4; auto w4 = [&](uint32_t x) { fwrite(&x, 4, 1, q); }; auto w2 = [&](uint16_t x) { fwrite(&x, 2, 1, q); }; fwrite("RIFF", 4, 1, q); w4(d + 36); fwrite("WAVEfmt ", 8, 1, q); w4(16); w2(3); w2(2); w4(98304); w4(98304 * 8); w2(8); w2(32); fwrite("data", 4, 1, q); w4(d); fwrite(wav.data(), 4, wav.size(), q); fclose(q); }
	fflush(stdout); _exit(0);
}
