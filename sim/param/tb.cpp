#include <cstdio>
#include <string>
#include "Vparam_display.h"
#include "verilated.h"
int main(int c, char** v)
{
	auto& T = *new Vparam_display; auto tick = [&] { T.clk = 1; T.eval(); T.clk = 0; T.eval(); };
	auto show = [&](int n, int x) { T.cc = n; T.val = x; T.cc_valid = 1; tick(); T.cc_valid = 0; for(int i = 0; i < 400; ++i) tick(); std::string s; for(int i = 0; i < 30; ++i) { T.col = i; T.eval(); s += T.ch == 16 ? '<' : char(T.ch); if(i == 15) s += "|  |"; } return (T.upper ? "up  |" : "low |") + s; };
	for(auto p : {std::pair{40, 87}, {40, 0}, {40, 127}, {40, 100}, {17, 0}, {17, 63}, {17, 64}, {17, 72}, {17, 126}, {17, 127}, {19, 0}, {19, 1}, {19, 2}, {19, 63}, {20, 64}, {20, 52}, {20, 0}, {20, 76}, {28, 0}, {28, 1}, {28, 90}, {51, 3}, {51, 4}, {49, 5}, {49, 6}, {53, 2}, {68, 4}, {94, 1}, {97, 0}, {97, 1}, {97, 2}, {97, 11}, {97, 60}, {57, 64}, {57, 10}, {10, 0}, {10, 64}, {10, 127}, {73, 0}, {73, 9}, {101, 3}, {14, 5}, {3, 127}, {1, 33}, {32, 1}, {32, 5}}) printf("CC %3d = %3d  |%s|\n", p.first, p.second, show(p.first, p.second).c_str());
}
