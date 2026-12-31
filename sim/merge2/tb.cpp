// rtl/midi_merge2.sv: random messages (running status, SysEx, real time) on two inputs. All of them must come out whole and in the order of their input. usage: tb seeds
#include <cstdio>
#include <cstdlib>
#include <deque>
#include <vector>
#include "Vmidi_merge2.h"
#include "verilated.h"
typedef std::vector<int> M;
int main(int, char** v)
{
	int bad = 0; for(int seed = 1; seed <= atoi(v[1]); ++seed)
	{
		srand(seed); auto& T = *new Vmidi_merge2; std::deque<int> in[2]; std::deque<M> exp[2]; std::deque<int> rtx; int total = 0;
		for(int i = 0; i < 2; ++i)
		{
			int rs = 0; auto put = [&](int b) { in[i].push_back(b); if(rand() % 25 == 0) { in[i].push_back(0xf8 + rand() % 5); } };
			for(int k = 0; k < 400; ++k)
			{
				M m; const int r = rand() % 12;
				if(r == 0) { m.push_back(0xf0); m.push_back(i); for(int n = rand() % (seed % 3 ? 20 : 260); n--;) m.push_back(rand() & 127); m.push_back(0xf7); rs = 0; for(int b : m) put(b); }
				else if(r == 1) { m = {0xf2, i, rand() & 127}; rs = 0; for(int b : m) put(b); }
				else { static const int st[] = {0x80, 0x90, 0xb0, 0xc0, 0xd0, 0xe0}; int s = st[rand() % 6] | (i * 8 + rand() % 2); if(rs && rand() % 2) s = rs; m = {s, rand() & 127}; if((s & 0xe0) != 0xc0) m.push_back(rand() & 127); if(s != rs) put(s); for(size_t n = 1; n < m.size(); ++n) put(m[n]); rs = s; }
				exp[i].push_back(m); ++total; if(rand() % 4 == 0) in[i].push_back(-(1 + rand() % 60));   // pause
			}
		}
		T.rst = 1; auto tick = [&] { T.clk = 1; T.eval(); T.clk = 0; T.eval(); }; for(int n = 0; n < 5; ++n) tick(); T.rst = 0;
		const int byte = 32; int wait[2] = {5, 5 + rand() % 32}, rtIn = 0, rtOut = 0, rs = 0, err = 0, got = 0; M cur; bool sx = false; long idle = 0;
		auto done = [&] { const int i = cur[0] < 0xf0 ? (cur[0] & 8) >> 3 : cur[1]; if(i > 1 || exp[i].empty() || exp[i].front() != cur) { if(!err++) { printf("seed %d: wrong message after %d:", seed, got); for(int b : cur) printf(" %02x", b); puts(""); } } else exp[i].pop_front(); ++got; cur.clear(); };
		for(long c = 0; idle < 40000 && err < 3; ++c, ++idle)
		{
			T.in_valid = 0; for(int i = 0; i < 2; ++i) if(--wait[i] <= 0 && !in[i].empty()) { const int b = in[i].front(); in[i].pop_front(); if(b < 0) wait[i] = -b * byte; else { T.in_data[i] = b; T.in_valid |= 1 << i; wait[i] = byte; rtIn += b >= 0xf8; idle = 0; } }
			tick();
			if(T.out_valid) { const int b = T.out_data; idle = 0; if(b >= 0xf8) { ++rtOut; continue; }
				if(b == 0xf7) { cur.push_back(b); sx = false; done(); } else if(b & 0x80) { if(!cur.empty()) { ++err; printf("seed %d: message cut by %02x\n", seed, b); } cur = {b}; sx = b == 0xf0; rs = b < 0xf0 ? b : 0; }
				else { if(cur.empty()) { if(!rs) { ++err; puts("data without status"); } cur = {rs}; } cur.push_back(b); if(!sx && cur.size() == ((cur[0] & 0xe0) == 0xc0 ? 2u : 3u)) done(); } }
		}
		const bool ok = !err && got == total && rtIn == rtOut; bad += !ok; if(!ok) printf("seed %d: %d of %d messages, real time %d of %d  WRONG\n", seed, got, total, rtOut, rtIn);
		if(seed == 1)      // an input stops in the middle of a SysEx: the other one must go on
		{
			std::vector<int> o; auto byteIn = [&](int i, int b, int n) { T.in_data[i] = b; T.in_valid = 1 << i; tick(); T.in_valid = 0; if(T.out_valid) o.push_back(T.out_data); while(n--) { tick(); if(T.out_valid) o.push_back(T.out_data); } };
			for(int b : {0xf0, 1, 2}) byteIn(0, b, 40); for(int b : {0x90, 60, 100}) byteIn(1, b, 40); const size_t before = o.size(); for(int n = 0; n < 400000; ++n) { tick(); if(T.out_valid) o.push_back(T.out_data); }
			for(int b : {5, 0x80, 61, 0}) byteIn(0, b, 40); const M want = {0xf0, 1, 2, 0xf7, 0x90, 60, 100, 0x80, 61, 0}; const bool k = before == 3 && o == want; bad += !k; printf("cable pulled: %s\n", k ? "OK" : "WRONG");
		}
	}
	printf("%s\n", bad ? "ERRORS" : "all messages right"); return bad > 0;
}
