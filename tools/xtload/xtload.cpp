// How busy is the DSP of the Waldorf Microwave II / XT, and how much memory does it use? usage: xtload lower.bin upper.bin out_prefix
#include <cstdio>
#include <cstring>
#include <cmath>
#include <vector>
#include <map>
#include <atomic>
#include <algorithm>
#include <fstream>
#include <unistd.h>
#include "xtLib/xt.h"
#include "xtLib/xtHardware.h"
#include "xtLib/xtUc.h"
#include "dsp56kEmu/dsp.h"
#include "dsp56kEmu/disasm.h"
#include "dsp56kEmu/opcodes.h"
static dsp56k::DSP* D; static uint64_t last, instr; static uint32_t lpc; static constexpr uint32_t PN = 0x40000; static std::vector<uint64_t> cyc(PN), cnt(PN), ever(PN); static std::atomic<bool> on{false}; static std::atomic<int> rst{0};
static std::vector<uint8_t> acc[3]; static uint64_t extAcc, intAcc;
static void onExec(dsp56k::DSP* d, dsp56k::TWord pc)
{
	const uint64_t c = d->getCycles(); if(rst) { std::fill(cyc.begin(), cyc.end(), 0); std::fill(cnt.begin(), cnt.end(), 0); instr = extAcc = intAcc = 0; last = c; rst = 0; }
	if(on) { cyc[lpc] += c - last; ++cnt[pc % PN]; ++instr; } ++ever[pc % PN]; last = c; lpc = pc % PN;
}
static void onMem(dsp56k::EMemArea a, dsp56k::TWord ad, bool w, dsp56k::TWord) { if(a > 2 || ad >= 0xff0000) return; if(ad < acc[a].size()) acc[a][ad] |= w ? 2 : 1; if(ad >= 0x1000) ++extAcc; else ++intAcc; }
int main(int n, char** v)
{
	auto rd = [](const char* f) { std::ifstream s(f, std::ios::binary); return std::vector<uint8_t>((std::istreambuf_iterator<char>(s)), {}); }; auto a = rd(v[1]), b = rd(v[2]); std::vector<uint8_t> rom; for(size_t i = 0; i < a.size(); ++i) { rom.push_back(a[i]); rom.push_back(b[i]); } printf("rom starts %02x %02x\n", rom[0], rom[1]);
	for(auto& x : acc) x.resize(0x800000); dsp56k::g_traceHooks.onExec = onExec; dsp56k::g_traceHooks.onMem = onMem;
	auto* xt = new xt::Xt(rom, "mw2"); D = &xt->getHardware()->getDSP().dsp(); while(!xt->isBootCompleted()) xt->process(64);
	std::vector<float> wav; double en = 0; auto run = [&](double sec) { en = 0; const int N = std::max(1, int(sec * 40000 / 64)); for(int k = 0; k < N; ++k) { xt->process(64); auto& o = xt->getAudioOutputs(); for(int i = 0; i < 64; ++i) for(int c = 0; c < 2; ++c) { const float f = (int32_t(o[c][i] << 8) >> 8) / 8388608.f; wav.push_back(f); en += f * f; } } en = std::sqrt(en / (N * 128)); };
	auto midi = [&](int x, int y, int z) { xt->sendMidiEvent(synthLib::SMidiEvent(synthLib::MidiEventSource::Host, x, y, z)); };
	auto measure = [&](const char* t) { run(0.3); rst = 1; on = true; run(0.01); while(rst) run(0.002); run(0.3); on = false; run(0.005); uint64_t tot = 0; for(auto c : cyc) tot += c; const double fr = tot / 2048.; std::vector<int> ix(PN); for(uint32_t i = 0; i < PN; ++i) ix[i] = i; std::partial_sort(ix.begin(), ix.begin() + 8, ix.end(), [&](int p, int q) { return cyc[p] > cyc[q]; });
		printf("== %-22s level %.4f, %.0f instr per sample, cpi %.2f, data accesses per sample: internal %.0f external %.0f; top:", t, en, instr / fr, double(tot) / instr, intAcc / fr, extAcc / fr); for(int i = 0; i < 8; ++i) printf(" %04x:%.1f%%", ix[i], 100. * cyc[ix[i]] / tot); puts(""); fflush(stdout); char fn[200]; snprintf(fn, 200, "%s_%s.txt", v[3], t); FILE* q = fopen(fn, "w"); for(uint32_t i = 0; i < PN; ++i) if(cnt[i] || cyc[i]) fprintf(q, "%04x %llu %llu\n", i, (unsigned long long)cnt[i], (unsigned long long)cyc[i]); fclose(q); fflush(stdout); };
	run(3); measure("idle"); const int notes[] = {36, 48, 55, 60, 64, 67, 71, 74, 79, 83}; const int counts[] = {1, 3, 6, 10};
	for(int p : {0, 5, 20, 40, 77, 100}) { midi(0xc0, p, 0); run(0.5); int h = 0; for(int c : counts) { while(h < c) midi(0x90, notes[h++], 100); char t[40]; snprintf(t, 40, "prog%03d_%02dnotes", p, c); measure(t); } for(int x : notes) midi(0x80, x, 0); run(0.5); }
	dsp56k::Opcodes ops; dsp56k::Disassembler dis(ops); std::string fn = std::string(v[3]) + ".asm"; FILE* q = fopen(fn.c_str(), "w"); int used = 0, hi = 0, uext = 0; for(uint32_t i = 0; i < 0x20000;) { dsp56k::TWord x, y; D->memory().getOpcode(i, x, y); std::string s; const int l = std::max(1, int(dis.disassemble(s, x, y, 0, 0, i))); if(ever[i]) { used += l; hi = i; if(i >= 0x1000) uext += l; fprintf(q, "%04x %06x %s\n", i, x, s.c_str()); } i += l; } fclose(q); printf("program: %d words executed, highest %04x, %d words outside of internal memory\n", used, hi, uext);
	for(int ar = 0; ar < 3; ++ar) { printf("%c data:", "PXY"[ar]); int st = -1, lastu = -1, words = 0; for(int i = 0; i < 0x800000; ++i) if(acc[ar][i]) { ++words; if(st < 0) st = i; else if(i - lastu > 0x400) { printf(" %x-%x", st, lastu); st = i; } lastu = i; } if(st >= 0) printf(" %x-%x", st, lastu); printf(" (%d words touched)\n", words); }
	{ auto& m = D->memory(); for(uint32_t b = 0x20000; b < 0xa0000; b += 0x10000) { if(b == 0x60000 || b == 0x70000) continue; uint32_t o = 0, nz = 0, sx = 0; for(uint32_t i = b; i < b + 0x10000; ++i) { const uint32_t w = m.get(dsp56k::MemArea_Y, i); o |= w; nz += w != 0; } int tz = 0; while(tz < 24 && !(o >> tz & 1)) ++tz; printf("Y %05x: %u words not 0, bits used %06x, lowest used bit %d; written %d read %d\n", b, nz, o, tz, (int)std::count_if(&acc[2][b], &acc[2][b] + 0x10000, [](uint8_t c) { return c & 2; }), (int)std::count_if(&acc[2][b], &acc[2][b] + 0x10000, [](uint8_t c) { return c & 1; })); } printf("BCR %06x PCTL %06x OMR %06x\n", D->getPeriph(0)->read(0xfffffb, dsp56k::Nop), D->getPeriph(0)->read(0xfffffd, dsp56k::Nop), D->regs().omr.toWord()); }
	printf("AAR0-3 %06x %06x %06x %06x\n", D->getPeriph(0)->read(0xfffff9, dsp56k::Nop), D->getPeriph(0)->read(0xfffff8, dsp56k::Nop), D->getPeriph(0)->read(0xfffff7, dsp56k::Nop), D->getPeriph(0)->read(0xfffff6, dsp56k::Nop));
	fn = std::string(v[3]) + ".wav"; q = fopen(fn.c_str(), "wb"); const uint32_t d = wav.size() * 4; auto w4 = [&](uint32_t x) { fwrite(&x, 4, 1, q); }; auto w2 = [&](uint16_t x) { fwrite(&x, 2, 1, q); }; fwrite("RIFF", 4, 1, q); w4(d + 36); fwrite("WAVEfmt ", 8, 1, q); w4(16); w2(3); w2(2); w4(40000); w4(320000); w2(8); w2(32); fwrite("data", 4, 1, q); w4(d); fwrite(wav.data(), 4, wav.size(), q); fclose(q); fflush(stdout); _exit(0);
}
