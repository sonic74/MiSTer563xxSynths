#!/bin/bash
# render the status screen from a wav. usage: sim/run_video.sh in.wav out.png [start s] [frames]
set -e
cd "$(dirname "$0")/.."; V=tools/verilator/include; rm -rf sim/video/obj; mkdir sim/video/obj
docker run --rm -v $PWD:/w:ro -w /tmp m563xx-sim sh -c "verilator --cc -O3 --public-flat-rw -Wno-fatal -Wno-WIDTH -I/w/rtl /w/rtl/dsp/ram.sv /w/rtl/spectrum.sv /w/rtl/waveform.sv /w/rtl/param_display.sv /w/rtl/status_video.sv --top-module status_video -Mdir /tmp/obj >&2 && tar -C /tmp/obj -cf - ." 2>/tmp/video_build.log | tar -C sim/video/obj -xf - || { grep rror /tmp/video_build.log; exit 1; }
g++ -O2 -std=c++17 -w -Isim/video/obj -I$V -I$V/vltstd sim/video/tb.cpp sim/video/obj/*.cpp $V/verilated.cpp $V/verilated_threads.cpp -lpthread -o sim/video/tb
sim/video/tb "$1" /tmp/v.ppm ${3:-0} ${4:-10}
python3 - "$2" <<'PY'
import sys,zlib,struct,numpy as np
d=open('/tmp/v.ppm','rb').read()[15:]; raw=b''.join(b'\0'+d[y*1920:(y+1)*1920] for y in range(480)); c=lambda t,x:struct.pack('>I',len(x))+t+x+struct.pack('>I',zlib.crc32(t+x))
open(sys.argv[1],'wb').write(b'\x89PNG\r\n\x1a\n'+c(b'IHDR',struct.pack('>IIBBBBB',640,480,8,2,0,0,0))+c(b'IDAT',zlib.compress(raw))+c(b'IEND',b''))
x=np.fromfile('out/fft_in.bin',np.int16).astype(float); z=np.fromfile('out/fft_out.bin').reshape(-1,2); z=z[:,0]+1j*z[:,1]
ref=np.fft.fft(np.floor(x*(1-np.cos(2*np.pi*np.arange(2048)/2048))/2))[:1024]; e=np.abs(z-ref)
print('FFT against numpy: peak %.0f at bin %d (ref %d), max error %.1f, rms error %.2f'%(abs(z).max(),abs(z).argmax(),abs(ref).argmax(),e.max(),np.sqrt((e**2).mean())))
PY
