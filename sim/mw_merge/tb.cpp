// mw_midi_merge: a UART stream with running status and SysEx, own messages in between; the output must give the same UART messages
// (running status resolved) plus the own ones, each whole, and keep the minimum gap between bytes
#include <cstdio>
#include <cstdlib>
#include <vector>
#include <string>
#include "Vmw_midi_merge.h"
#include "verilated.h"
static std::vector<std::vector<int>> parse(const std::vector<int>& b)
{
	std::vector<std::vector<int>> m; int rs = 0; std::vector<int> cur; bool sx = false;
	auto len = [](int s) { return (s >> 4) == 0xc || (s >> 4) == 0xd ? 2 : 3; };
	for(int x : b)
	{
		if(sx) { cur.push_back(x); if(x == 0xf7) { m.push_back(cur); cur.clear(); sx = false; } continue; }
		if(x == 0xf0) { cur = {x}; sx = true; continue; }
		if(x >= 0x80) { rs = x; cur = {x}; continue; }
		if(cur.empty()) cur = {rs};
		cur.push_back(x);
		if((int)cur.size() == len(rs)) { m.push_back(cur); cur.clear(); }
	}
	return m;
}
int main(int argc, char** argv)
{
	Verilated::commandArgs(argc, argv);
	auto& T = *new Vmw_midi_merge;
	std::vector<int> in, out; std::vector<std::vector<int>> own;
	// input: notes with running status, a controller, a SysEx
	for(int i = 0; i < 40; ++i) { if(i % 10 == 0) in.push_back(0x90); in.push_back(60 + i % 12); in.push_back(i % 3 ? 100 : 0); }
	in.push_back(0xb0); in.push_back(74); in.push_back(64); in.push_back(75); in.push_back(65);
	for(int x : {0xf0, 0x3e, 0x0e, 0x00, 0x17, 0x01, 0xf7}) in.push_back(x);
	for(int i = 0; i < 10; ++i) { in.push_back(0x80 | (i & 1)); in.push_back(50 + i); in.push_back(0); }
	T.rst = 1; T.clk = 0; T.eval(); for(int i = 0; i < 4; ++i) { T.clk = 1; T.eval(); T.clk = 0; T.eval(); } T.rst = 0;
	size_t ii = 0; uint64_t next = 0, lastOut = 0; int minGap = 1 << 30; int nown = 0;
	for(uint64_t c = 0; c < 72000000ull; ++c)
	{
		T.in_valid = 0;
		if(ii < in.size() && c >= next) { T.in_valid = 1; T.in_data = in[ii++]; next = c + 23040 + (rand() % 3000); }
		if(!T.msg_req && nown < 6 && c % 1500000 == 777) { T.msg_req = 1; T.msg_len = 5; const uint64_t pc = 10 + nown; T.msg = (0xb0ull << 56) | (0x20ull << 48) | (1ull << 40) | (0xc0ull << 32) | (pc << 24); own.push_back({0xb0, 0x20, 1}); own.push_back({0xc0, (int)pc}); ++nown; }
		T.clk = 1; T.eval();
		if(T.msg_ack) T.msg_req = 0;
		if(T.out_valid) { out.push_back(T.out_data); if(lastOut) minGap = std::min<int>(minGap, c - lastOut); lastOut = c; }
		T.clk = 0; T.eval();
	}
	auto a = parse(in), b = parse(out);
	// remove own messages from the output, in order
	std::vector<std::vector<int>> rest; size_t oi = 0;
	for(auto& m : b) { if(oi < own.size() && m == own[oi]) { ++oi; continue; } rest.push_back(m); }
	printf("input %zu messages, output %zu, own %zu of %zu found, min gap %d clocks\n", a.size(), b.size(), oi, own.size(), minGap);
	const bool ok = rest == a && oi == own.size() && minGap >= 23040;
	printf("%s\n", ok ? "OK" : "FAILED");
	return ok ? 0 : 1;
}
