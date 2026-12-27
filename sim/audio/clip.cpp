// extreme input (full scale, worst case alternating bursts): output must saturate, never wrap (sign must follow the exact value)
#include <cstdio>
#include <cstdlib>
#include <cmath>
#include <vector>
#include "Vinterp8.h"
#include "verilated.h"
int main(){ auto&T=*new Vinterp8; srand(3); T.rst=1; for(int i=0;i<4;++i){T.clk=i&1;T.eval();} T.rst=0; int wraps=0,sat=0; int prev=0;
 for(int n=0;n<20000;++n){ int v = n<8000 ? ((rand()&1)?8388607:-8388608) : ((n/40)&1) ? ((n&1)?8388607:-8388608) : ((n/80)&1 ? 8388607:-8388608); T.in_l=v&0xffffff; T.in_r=(-(v+1))&0xffffff;
  for(int c=0;c<1536;++c){ T.strobe=c==0; T.clk=1;T.eval();T.clk=0;T.eval(); int o=(int16_t)T.out_l; if(abs(o-prev)>16000) ++wraps; if(o==32767||o==-32768) ++sat; prev=o; } }
 printf("extreme signals: %d jumps (wrap around), clipped %d clocks\n",wraps,sat); return wraps; }
