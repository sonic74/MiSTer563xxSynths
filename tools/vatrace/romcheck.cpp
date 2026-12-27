#include <cstdio>
#include <vector>
#include <array>
#include <string>
#include <thread>
#include <sstream>
#include <mutex>
#include <functional>
#include <map>
#include <atomic>
#include <list>
#include <condition_variable>
#define private public
#include "virusLib/romloader.h"
using namespace virusLib;
int main(int, char** v)
{
	const auto rom = ROMLoader::findROM(v[1], DeviceModel::A);
	std::vector<uint32_t> w(0x18000); FILE* f = fopen(v[2], "rb"); if(!f || fread(w.data(), 4, w.size(), f) != w.size()) return 1;
	const auto& s = rom.m_commandStream; size_t bad = s.size() != w[3];
	for(size_t i = 0; i < s.size(); ++i) bad += s[i] != w[0x800 + i];
	size_t pb = 0;
	for(int b = 0; b < 2; ++b) for(int p = 0; p < 128; ++p) { ROMFile::TPreset t{}; if(!rom.getSingle(b, p, t)) { ++pb; continue; } for(int i = 0; i < 256; ++i) pb += ((w[0x10000 + (b * 128 + p) * 128 + i / 3] >> (16 - 8 * (i % 3))) & 255) != t[i]; }
	printf("stream words %zu, stream mismatches %zu, preset byte mismatches %zu\n", s.size(), bad, pb);
}
