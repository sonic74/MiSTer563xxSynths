// disassemble from out/dump_*.bin: dis <dump> <hexaddr> <count>   |  dis <dump> ref <hexword>  (find users of an address)
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
#include "dsp56kEmu/disasm.h"
#include "dsp56kEmu/opcodes.h"
int main(int c, char** v)
{
	std::vector<uint32_t> d(0x3000 + 0x20000);
	FILE* f = fopen(v[1], "rb"); if(!f || fread(d.data(), 4, d.size(), f) != d.size()) return 1;
	auto P = [&](uint32_t a) -> uint32_t { return a >= 0x20000 ? d[0x3000 + (a & 0x1ffff)] : d[a & 0xfff]; };
	dsp56k::Opcodes ops; dsp56k::Disassembler dis(ops);
	auto show = [&](uint32_t a) { std::string s; auto n = dis.disassemble(s, P(a), P(a + 1), 0, 0, a); printf("%06x: %06x %s\n", a, P(a), s.c_str()); return n ? n : 1; };
	if(!strcmp(v[2], "ref"))
	{
		const uint32_t w = strtoul(v[3], nullptr, 16);
		for(uint32_t a = 0; a < 0x40000; ++a) if((a < 0x1000 || a >= 0x20000) && P(a) == w && a > 0) show(a - 1);
	}
	else { uint32_t a = strtoul(v[2], nullptr, 16); const uint32_t e = a + strtoul(v[3], nullptr, 16); while(a < e) a += show(a); }
}
