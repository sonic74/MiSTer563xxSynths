// vasnap: play MIDI events on the Virus A firmware and store copies of the DSP's data memory, to find where values live
// usage: vasnap <rom.mid> <out prefix> <seconds> <from> <to> <every n blocks of 64 samples> "<sec>:<hex>,<hex>,<hex> ..."
// <prefix>.mem: per copy X 0-7ff, Y 0-7ff, external 20000-3ffff (uint32); <prefix>.f32: stereo audio, 46875 Hz
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <map>
#include <sstream>
#include <tuple>
#include <vector>
#include "virusLib/device.h"
#include "virusLib/romloader.h"
#include "virusLib/dspSingle.h"
#include "dsp56kEmu/dsp.h"
#include "dsp56kEmu/opcodes.h"
#include "dsp56kEmu/disasm.h"
using namespace virusLib;
static dsp56k::DSP* g_dsp = nullptr;
static uint32_t g_pc = 0; static std::vector<uint64_t> g_cnt(0x40000); static std::map<std::tuple<uint32_t, int, uint32_t, bool>, uint64_t> g_acc; static uint32_t g_lo = 1, g_hi = 0;
static void onExec(dsp56k::DSP* d, dsp56k::TWord pc) { g_dsp = d; g_pc = pc; if(pc < g_cnt.size()) ++g_cnt[pc]; }
// env WATCH=lo-hi (hex): <prefix>.acc = which instruction reads/writes these addresses; <prefix>.dis = executed program
// always: <prefix>.cf = per voice and filter calculation: sample, voice state address, X 620-624 of filter 1, of filter 2, 2ddc6..2ddcb (18 words)
static uint32_t g_x[5], g_cf[18], g_pos = 0; static int g_pass = 0; static FILE* g_fc = nullptr;
static void onMem(dsp56k::EMemArea a, dsp56k::TWord ad, bool w, dsp56k::TWord val)
{
	if(w && a == dsp56k::MemArea_X && ad >= 0x620 && ad < 0x625) { g_x[ad - 0x620] = val; if(ad == 0x622 && g_pass < 2) { for(int i = 0; i < 5; ++i) g_cf[2 + g_pass * 5 + i] = g_x[i]; if(++g_pass == 2 && g_fc) { g_cf[0] = g_pos; fwrite(g_cf, 4, 18, g_fc); } } }
	else if(w && ad == 0x2ddcc) { g_cf[1] = val; g_pass = 0; }
	else if(w && ad >= 0x2ddc6 && ad < 0x2ddcc) g_cf[12 + ad - 0x2ddc6] = val;
	if(ad >= g_lo && ad <= g_hi && a <= 2) ++g_acc[{ad, int(a), g_pc, w}];
}
int main(int c, char* v[])
{
	if(c < 8) return 1;
	dsp56k::g_traceHooks.onExec = onExec;
	if(const char* w = getenv("WATCH")) { sscanf(w, "%x-%x", &g_lo, &g_hi); }
	dsp56k::g_traceHooks.onMem = onMem; g_fc = fopen((std::string(v[2]) + ".cf").c_str(), "wb");
	const auto rom = ROMLoader::findROM(v[1], DeviceModel::A); if(!rom.isValid()) return 1;
	synthLib::DeviceCreateParams p; p.romData = rom.getRomFileData(); p.romName = rom.getFilename(); p.customData = uint32_t(rom.getModel()); p.preferredSamplerate = p.hostSamplerate = 46875.f;
	Device dev(p);
	struct Ev { double t; std::vector<uint8_t> b; }; std::vector<Ev> ev; std::stringstream ss(v[7]); std::string s;
	while(ss >> s) { Ev e; e.t = atof(s.c_str()); std::stringstream hs(s.substr(s.find(':') + 1)); std::string h; while(std::getline(hs, h, ',')) e.b.push_back(uint8_t(strtol(h.c_str(), nullptr, 16))); ev.push_back(e); }
	const double sr = 46875, sec = atof(v[3]), from = atof(v[4]), to = atof(v[5]); const int every = atoi(v[6]), B = 64;
	std::vector<float> l(B), r(B), d(B), in(B); synthLib::TAudioInputs I{}; synthLib::TAudioOutputs O{}; I[0] = I[1] = in.data(); O[0] = l.data(); O[1] = r.data(); for(int i = 2; i < 12; ++i) O[i] = d.data();
	FILE* fm = fopen((std::string(v[2]) + ".mem").c_str(), "wb"); FILE* fa = fopen((std::string(v[2]) + ".f32").c_str(), "wb");
	std::vector<synthLib::SMidiEvent> mi, mo; size_t n = 0; int copies = 0;
	for(int b = 0; b * B / sr < sec; ++b)
	{
		const double t = b * B / sr; mi.clear(); mo.clear();
		for(; n < ev.size() && ev[n].t <= t; ++n)
		{
			if(ev[n].b[0] == 0xf0) { synthLib::SMidiEvent e(synthLib::MidiEventSource::Host); e.sysex.assign(ev[n].b.begin(), ev[n].b.end()); mi.push_back(e); }
			else mi.emplace_back(synthLib::MidiEventSource::Host, ev[n].b[0], ev[n].b[1], ev[n].b.size() > 2 ? ev[n].b[2] : 0);
		}
		g_pos = uint32_t(b * B);
		dev.process(I, O, B, mi, mo);
		for(int i = 0; i < B; ++i) { fwrite(&l[i], 4, 1, fa); fwrite(&r[i], 4, 1, fa); }
		if(t >= from && t < to && b % every == 0 && g_dsp)
		{
			std::vector<uint32_t> m; const auto& M = g_dsp->memory();
			for(uint32_t a = 0; a < 0x800; ++a) m.push_back(M.get(dsp56k::MemArea_X, a));
			for(uint32_t a = 0; a < 0x800; ++a) m.push_back(M.get(dsp56k::MemArea_Y, a));
			for(uint32_t a = 0x20000; a < 0x40000; ++a) m.push_back(M.get(dsp56k::MemArea_X, a));
			fwrite(m.data(), 4, m.size(), fm); ++copies;
		}
	}
	if(g_hi)
	{
		FILE* f = fopen((std::string(v[2]) + ".acc").c_str(), "w"); for(auto& [k, x] : g_acc) fprintf(f, "%c:%05x %c pc %05x %llu\n", "PXY"[std::get<1>(k)], std::get<0>(k), std::get<3>(k) ? 'W' : 'R', std::get<2>(k), (unsigned long long)x); fclose(f);
		f = fopen((std::string(v[2]) + ".dis").c_str(), "w"); dsp56k::Opcodes ops; dsp56k::Disassembler dis(ops);
		for(uint32_t pc = 0; pc < g_cnt.size(); ++pc) if(g_cnt[pc]) { dsp56k::TWord x, y; g_dsp->memory().getOpcode(pc, x, y); std::string q; dis.disassemble(q, x, y, 0, 0, pc); fprintf(f, "%05x %9llu %s\n", pc, (unsigned long long)g_cnt[pc], q.c_str()); } fclose(f);
	}
	fclose(fm); fclose(fa); fclose(g_fc); printf("%d copies\n", copies); fflush(stdout); _Exit(0);
}
