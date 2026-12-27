// vatrace: run Virus A firmware in gearmulator's DSP56300 interpreter and collect statistics
// usage: vatrace <rom.mid> <out.wav> [seconds]
#include <cstdio>
#include <cstring>
#include <map>
#include <mutex>
#include <vector>
#include <atomic>
#include <algorithm>
#include <fstream>

#include "virusLib/device.h"
#include "virusLib/romloader.h"
#include "virusLib/dspSingle.h"
#include "synthLib/wavWriter.h"
#include "dsp56kEmu/dsp.h"
#include "dsp56kEmu/opcodes.h"
#include "dsp56kEmu/disasm.h"

using namespace virusLib;

static std::vector<uint64_t> g_pcCount;            // per P address exec count
static std::vector<uint8_t> g_memAcc[3];            // [P,X,Y] bit0 = read, bit1 = write
static uint64_t g_accCount[3][2][2];                // area, external, write
static std::map<uint32_t, uint64_t> g_periphAcc;    // (area<<24 | addr<<1 | write) -> count
static std::atomic<bool> g_enabled{true};

static dsp56k::DSP* g_dsp = nullptr;
static dsp56k::Opcodes* g_ops = nullptr;
static uint32_t g_prevNext = 0, g_prevPc = 0;
static std::map<std::pair<uint32_t,uint32_t>, uint64_t> g_edge;
static uint64_t g_discont = 0, g_words = 0;
static void onExec(dsp56k::DSP* _dsp, dsp56k::TWord _pc)
{
	g_dsp = _dsp;
	if(_pc != g_prevNext) { ++g_discont; ++g_edge[{g_prevPc,_pc}]; }
	g_prevPc = _pc;
	dsp56k::TWord a, b;
	_dsp->memory().getOpcode(_pc, a, b);
	const auto len = g_ops->getOpcodeLength(a);
	g_words += len;
	g_prevNext = _pc + len;
	if(_pc < g_pcCount.size()) ++g_pcCount[_pc];
}

static std::map<uint32_t, uint64_t> g_intHist;
static std::map<std::pair<uint32_t,uint32_t>, uint64_t> g_pwrites;
static void onInt(dsp56k::DSP*, dsp56k::TWord _v) { ++g_intHist[_v]; }
static void onMem(dsp56k::EMemArea _area, dsp56k::TWord _addr, bool _write, dsp56k::TWord _value)
{
	if(_area > 2) return;
	if(_addr >= 0xff0000)
	{
		++g_periphAcc[(uint32_t(_area) << 25) | ((_addr & 0xffff) << 1) | (_write ? 1 : 0)];
		if(_write && ((_addr & 0xffff) == 0xffc2 || (_addr & 0xffff) == 0xfffe)) printf("instr %llu: write %06x = %06x\n", (unsigned long long)(g_dsp ? g_dsp->getInstructionCounter() : 0), _addr, _value);
		if(_write && (_addr & 0xffff) != 0xffbc && (_addr & 0xffff) != 0xffc7) ++g_pwrites[{_addr, _value}];
		return;
	}
	++g_accCount[_area][_addr >= 0x20000 ? 1 : 0][_write ? 1 : 0];
	if(_addr < g_memAcc[_area].size())
		g_memAcc[_area][_addr] |= _write ? 2 : 1;
}

static void printRanges(const char* _name, const std::vector<uint8_t>& _v, uint8_t _mask)
{
	printf("%s:", _name);
	size_t n = 0;
	for(size_t i = 0; i < _v.size();)
	{
		if(!(_v[i] & _mask)) { ++i; continue; }
		size_t j = i;
		while(j < _v.size() && (_v[j] & _mask)) ++j;
		printf(" %05zx-%05zx", i, j - 1);
		n += j - i;
		i = j;
	}
	printf("  (%zu words)\n", n);
}

int main(int _argc, char* _argv[])
{
	if(_argc < 3) { printf("usage: vatrace rom.mid out.wav [seconds]\n"); return 1; }
	const float seconds = _argc > 3 ? static_cast<float>(atof(_argv[3])) : 4.0f;

	g_ops = new dsp56k::Opcodes();
	g_pcCount.resize(0x40000);
	for(auto& m : g_memAcc) m.resize(0x40000);
	dsp56k::g_traceHooks.onExec = onExec;
	dsp56k::g_traceHooks.onMem = onMem;
	dsp56k::g_traceHooks.onInterrupt = onInt;

	const auto rom = ROMLoader::findROM(_argv[1], DeviceModel::A);
	if(!rom.isValid()) { printf("invalid rom\n"); return 1; }
	printf("ROM model %s version %s\n", rom.getModelName().c_str(), rom.getOsVersion().c_str());

	synthLib::DeviceCreateParams params;
	params.romData = rom.getRomFileData();
	params.romName = rom.getFilename();
	params.customData = static_cast<uint32_t>(rom.getModel());
	params.preferredSamplerate = 46875.0f;
	params.hostSamplerate = 46875.0f;

	Device dev(params);
	printf("device valid %d, samplerate %f\n", dev.isValid() ? 1 : 0, dev.getSamplerate());

	const uint32_t sr = 46875;
	const uint32_t block = 64;
	const uint32_t total = static_cast<uint32_t>(seconds * sr);

	std::vector<float> outL(block), outR(block), dummy(block * 10), in(block, 0.0f);
	synthLib::TAudioInputs inputs{};
	synthLib::TAudioOutputs outputs{};
	inputs[0] = in.data(); inputs[1] = in.data();
	outputs[0] = outL.data(); outputs[1] = outR.data();
	for(int i = 2; i < 12; ++i) outputs[i] = dummy.data();
	std::vector<float> wav;

	std::vector<synthLib::SMidiEvent> midiOut;
	for(uint32_t pos = 0; pos < total; pos += block)
	{
		std::vector<synthLib::SMidiEvent> midiIn;
		const uint32_t t = pos / block;
		// play notes: C major chord at 0.25s, release at 1.5s; CC74 cutoff sweep between
		const uint32_t tOn = sr / 4 / block, tOff = sr * 3 / 2 / block;
		if(t == tOn)
		{
			midiIn.emplace_back(synthLib::MidiEventSource::Host, 0x90, 60, 100);
			midiIn.emplace_back(synthLib::MidiEventSource::Host, 0x90, 64, 100);
			midiIn.emplace_back(synthLib::MidiEventSource::Host, 0x90, 67, 100);
		}
		if(t > tOn && t < tOff && (t % 8) == 0)
			midiIn.emplace_back(synthLib::MidiEventSource::Host, 0xb0, 40, static_cast<uint8_t>((t * 2) & 127));
		if(t == tOff)
		{
			midiIn.emplace_back(synthLib::MidiEventSource::Host, 0x80, 60, 0);
			midiIn.emplace_back(synthLib::MidiEventSource::Host, 0x80, 64, 0);
			midiIn.emplace_back(synthLib::MidiEventSource::Host, 0x80, 67, 0);
		}
		midiOut.clear();
		dev.process(inputs, outputs, block, midiIn, midiOut);
		for(uint32_t i = 0; i < block; ++i) { wav.push_back(outL[i]); wav.push_back(outR[i]); }
	}

	synthLib::WavWriter w;
	w.write(_argv[2], 32, true, 2, sr, wav);

	float peak = 0;
	for(auto s : wav) peak = std::max(peak, std::fabs(s));
	printf("wrote %zu frames, peak %f\n", wav.size() / 2, peak);

	// statistics
	std::vector<uint8_t> pexec(0x40000);
	uint64_t totalInstr = 0;
	for(size_t i = 0; i < g_pcCount.size(); ++i) { pexec[i] = g_pcCount[i] ? 1 : 0; totalInstr += g_pcCount[i]; }
	printRanges("P exec ", pexec, 1);
	printRanges("P read ", g_memAcc[0], 1);
	printRanges("P write", g_memAcc[0], 2);
	printRanges("X read ", g_memAcc[1], 1);
	printRanges("X write", g_memAcc[1], 2);
	printRanges("Y read ", g_memAcc[2], 1);
	printRanges("Y write", g_memAcc[2], 2);
	{
		std::vector<uint8_t> any(0x40000);
		for(size_t i = 0; i < any.size(); ++i)
			any[i] = (g_memAcc[0][i] | g_memAcc[1][i] | g_memAcc[2][i] | (g_pcCount[i] ? 1 : 0)) && i >= 0x20000;
		printRanges("EXT any", any, 1);
		for(int a = 0; a < 3; ++a)
		{
			uint32_t mx = 0;
			for(uint32_t i = 0; i < 0x20000; ++i) if(g_memAcc[a][i] || (a == 0 && g_pcCount[i])) mx = i;
			printf("%c internal max addr %05x\n", "PXY"[a], mx);
		}
	}
	uint64_t extExec = 0;
	for(size_t i = 0x20000; i < g_pcCount.size(); ++i) extExec += g_pcCount[i];
	printf("exec external: %llu\n", (unsigned long long)extExec);
	for(int a = 0; a < 3; ++a)
		printf("%c accesses: int R %llu W %llu, ext R %llu W %llu\n", "PXY"[a], (unsigned long long)g_accCount[a][0][0], (unsigned long long)g_accCount[a][0][1], (unsigned long long)g_accCount[a][1][0], (unsigned long long)g_accCount[a][1][1]);
	printf("discontinuities %llu (%.1f/sample), words %llu (%.1f/sample)\n", (unsigned long long)g_discont, double(g_discont)/total, (unsigned long long)g_words, double(g_words)/total);
	printf("total instructions %llu = %.1f per sample\n", (unsigned long long)totalInstr, double(totalInstr) / total);

	printf("peripheral accesses:\n");
	for(auto& [k, v] : g_periphAcc)
		printf("  %c:ff%04x %s %llu\n", "PXY"[k >> 25], (k >> 1) & 0xffff, (k & 1) ? "W" : "R", (unsigned long long)v);

	printf("interrupts:\n");
	for(auto& [k, v] : g_intHist) printf("  vec %02x : %llu\n", k, (unsigned long long)v);
	printf("peripheral writes (addr=value: count):\n");
	for(auto& [k, v] : g_pwrites) printf("  %06x = %06x : %llu\n", k.first, k.second, (unsigned long long)v);
	{
		dsp56k::Disassembler dis(*g_ops);
		const auto& m = g_dsp->memory();
		auto D = [&](uint32_t pc){ dsp56k::TWord a,b; m.getOpcode(pc,a,b); std::string str; dis.disassemble(str,a,b,0,0,pc); return str; };
		std::map<std::string,uint64_t> kinds;
		for(auto& [k,c] : g_edge) { auto d = D(k.first); kinds[d.substr(0, d.find(' '))] += c; }
		printf("DISCONT by last instruction (per sample):\n");
		for(auto& [k,c] : kinds) if(double(c)/total > 0.2) printf("  D %-8s %.2f\n", k.c_str(), double(c)/total);
		std::vector<std::pair<uint64_t,uint32_t>> v;
		for(uint32_t i=0;i<g_pcCount.size();++i) if(g_pcCount[i]) v.emplace_back(g_pcCount[i], i);
		std::sort(v.rbegin(), v.rend());
		printf("HOT:\n");
		for(size_t i=0;i<45 && i<v.size();++i) printf("  H %06x %.2f %s\n", v[i].second, double(v[i].first)/total, D(v[i].second).c_str());
	}
	// opcode histogram
	dsp56k::Opcodes opcodes;
	std::map<std::string, uint64_t> hist;
	std::map<std::string, uint64_t> pairHist;
	uint64_t totalCycles = 0;
	const auto& mem = g_dsp->memory();
	auto name = [](const dsp56k::OpcodeInfo* _oi) -> std::string
	{
		if(!_oi) return "?";
		return std::string(_oi->m_assembly) + " [" + _oi->m_opcode + "]";
	};
	for(uint32_t pc = 0; pc < g_pcCount.size(); ++pc)
	{
		const auto c = g_pcCount[pc];
		if(!c) continue;
		dsp56k::TWord opA, opB;
		mem.getOpcode(pc, opA, opB);
		totalCycles += c * g_dsp->getOpcodeCycles(pc);
		std::string n;
		if(dsp56k::Opcodes::isParallelOpcode(opA))
		{
			const dsp56k::OpcodeInfo* alu = nullptr;
			const auto* mv = opcodes.findParallelOpcodeInfo(opA, alu);
			n = "ALU " + name(alu);
			hist["MOVE " + name(mv)] += c;
		}
		else
			n = name(opcodes.findNonParallelOpcodeInfo(opA));
		hist[n] += c;
	}
	printf("total cycles %llu = %.1f per sample\n", (unsigned long long)totalCycles, double(totalCycles) / total);
	std::vector<std::pair<uint64_t, std::string>> sorted;
	for(auto& [k, v] : hist) sorted.emplace_back(v, k);
	std::sort(sorted.rbegin(), sorted.rend());
	printf("opcode histogram:\n");
	for(auto& [v, k] : sorted)
		printf("  %12llu %6.3f%% %s\n", (unsigned long long)v, 100.0 * double(v) / double(totalInstr), k.c_str());
	return 0;
}
