#!/bin/bash
# aliasing of the 46875 -> 48000 Hz conversion through MiSTer's audio_out, without and with rtl/interp8.sv
set -e
cd "$(dirname "$0")/.."; V=tools/verilator/include; rm -rf sim/audio/obj; mkdir sim/audio/obj
docker run --rm -v $PWD:/w:ro -w /tmp m563xx-sim sh -c "mkdir /tmp/s && sed -E 's/^(\t+reg +(\[[0-9]+:0\] *)?(div|add|dly1|dly2|cnt)) = 0;/\1;/' /w/sys/audio_out.sv > /tmp/s/audio_out.sv && cd /w && verilator --cc -O3 -Wno-fatal -Wno-lint -Wno-MULTIDRIVEN -Irtl rtl/interp8.sv /tmp/s/audio_out.sv sys/iir_filter.v sys/i2s.v sys/spdif.v sys/sigma_delta_dac.v sim/audio/top.sv --top-module top -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>/tmp/audio_build.log | tar -C sim/audio/obj -xf - || { grep "%Error" /tmp/audio_build.log | head; exit 1; }
g++ -O2 -std=c++17 -w -Isim/audio/obj -I$V -I$V/vltstd sim/audio/tb.cpp sim/audio/obj/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/audio/tb
python3 - <<'PY'
import numpy as np, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
fi=46875; n=int(fi*0.75); t=np.arange(n)/fi
def run(a):
    f,m=a; p='/tmp/au_%d_%s'%(f,m); (0.5*np.sin(2*np.pi*f*t)).astype(np.float32).tofile(p+'.in'); subprocess.check_call(['sim/audio/tb',p+'.in',p+'.out',m,str(f)]); y=np.fromfile(p+'.out',np.float32).astype(float)
    y=y[int(48000*.3):int(48000*.7)]; w=np.blackman(len(y)); X=np.abs(np.fft.rfft(y*w)); q=np.fft.rfftfreq(len(y),1/48000); k=abs(q-f)<25; s=np.sqrt((X[k]**2).sum()); r=(~k)&(q>30)&(q<20000); i=np.argmax(np.where(r,X,0))
    return 20*np.log10(s/np.sqrt((w**2).sum()*len(y)/4)/0.5*1.0), 20*np.log10(np.sqrt((X[r]**2).sum())/s), q[i], 20*np.log10(X[i]/X[k].max())
F=[100,440,1000,3000,5000,10000,15000,18000]
with ThreadPoolExecutor(16) as ex: R=dict(zip([(f,m) for f in F for m in ('old','new','ideal')],ex.map(run,[(f,m) for f in F for m in ('old','new','ideal')])))
print('   tone |  before: level  all unwanted  strongest        |  after: level  all unwanted  strongest  | perfect input: all unwanted')
for f in F:
    a,b=R[f,'old'],R[f,'new']; print('%7d | %8.2f dB %8.1f dB  %6.0f Hz %6.1f dB  | %8.2f dB %8.1f dB  %6.0f Hz %6.1f dB | %6.1f dB'%((f,)+a+b+(R[f,'ideal'][1],)))
PY
