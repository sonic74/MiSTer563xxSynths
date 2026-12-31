#include <cstdio>
#include "Vmidi_led.h"
#include "verilated.h"
int main(){ auto&T=*new Vmidi_led; int bad=0; auto run=[&](int n,int every,int byte,int base,int&on,int&edges){ on=edges=0; int l=T.led; T.base=base; for(int i=0;i<n;++i){ T.valid=every&&i%every==0; T.data=byte; T.clk=1;T.eval();T.clk=0;T.eval(); on+=T.led; edges+=T.led!=l; l=T.led; } T.valid=0; };
 int on,e; auto chk=[&](const char*t,bool ok){ bad+=!ok; printf("%-44s on %5d edges %3d %s\n",t,on,e,ok?"ok":"WRONG"); };
 run(3000,0,0,0,on,e); chk("idle: off",on==0); run(3000,5000,0x90,0,on,e); chk("one note: one flash",e==2&&on>400&&on<600);
 run(10240,3,0x40,0,on,e); chk("dense MIDI: flickers",e>=18&&on>4000&&on<6000); run(3000,0,0,0,on,e); run(5000,50,0xf8,0,on,e); chk("clock: off",on==0); run(5000,50,0xfe,0,on,e); chk("active sensing: off",on==0);
 run(3000,0,0,1,on,e); chk("unsaved: on",on>=2999); run(3000,5000,0x90,1,on,e); chk("unsaved, one note: one gap",e==2&&on>2400&&on<2600); run(5000,50,0xf8,1,on,e); chk("unsaved, clock: on",on==5000); puts(bad?"FAILED":"all OK"); return bad; }
