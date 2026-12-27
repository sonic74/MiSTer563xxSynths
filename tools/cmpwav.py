import numpy as np, struct, sys
def load(fn):
    d=open(fn,'rb').read(); i=d.find(b'data'); n=struct.unpack('<I',d[i+4:i+8])[0]
    return np.frombuffer(d[i+8:i+8+n],dtype=np.float32).reshape(-1,2).astype(float)
a,b=load(sys.argv[1]),load(sys.argv[2]); n=min(len(a),len(b)); a,b=a[:n],b[:n]
best=(0,0)
for l in range(-200,201):
    m=int((a[6000+l:n-200+l]==b[6000:n-200]).all(axis=1).sum()) if n>6300 else 0
    best=max(best,(m,l))
print('BIT-IDENTICAL after frame 6000: %.2f%% of %d frames at lag %d'%(100*best[0]/max(1,n-6200),n-6200,best[1]))
ne=np.nonzero((a!=b).any(axis=1))[0]
print('identical samples: %d of %d, first difference at frame %s'%(n-len(ne),n,ne[0] if len(ne) else '-'))
sr=46875; w=sr//5
print('  t     rtl rms  ref rms   lag  corr   err/ref dB')
for s in range(0,n-w,w):
    x,y=a[s:s+w,0],b[s:s+w,0]
    rx,ry=np.sqrt((x**2).mean()),np.sqrt((y**2).mean())
    X=np.fft.irfft(np.fft.rfft(x,2*w)*np.conj(np.fft.rfft(y,2*w))); l=int(np.argmax(np.abs(X))); l=l-2*w if l>w else l
    c=X[l]/(w*rx*ry+1e-30); xs=np.roll(x,-l); m=abs(l)+1
    e=np.sqrt(((xs-y)[m:-m]**2).mean()) if 2*m<w else float('nan')
    print('%5.1f  %8.5f %8.5f %5d %6.3f  %6.1f'%(s/sr,rx,ry,l,c,20*np.log10(e/(ry+1e-12)+1e-12)))
