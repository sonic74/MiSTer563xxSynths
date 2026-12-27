import numpy as np, struct, sys
def load(fn):
    d=open(fn,'rb').read(); i=d.find(b'data'); n=struct.unpack('<I',d[i+4:i+8])[0]
    return np.round(np.frombuffer(d[i+8:i+8+n],dtype=np.float32).reshape(-1,2)*2.0**23).astype(np.int64)
def match(a,b,lo=7000,maxlag=400):
    """longest exactly equal stretch over all lags, from frame lo: (equal samples, total, lag)"""
    n=min(len(a),len(b))-maxlag; best=(0,n-lo,0)
    for l in range(-maxlag,maxlag+1):
        e=int((a[lo+l:n+l]==b[lo:n]).all(axis=1).sum())
        if e>best[0]: best=(e,n-lo,l)
    return best
if __name__=='__main__':
    ons=sys.argv[1].split(); T={('%s'%k,o):load('out/s_%s_%s.wav'%(k,o)) for k in ('ref','rtl') for o in ons}
    for x,y in (('ref','ref'),('rtl','ref')):
        print('rows %s, columns %s: %% of samples bit-identical @ lag'%(x,y)); print('       '+''.join('%12s'%o for o in ons))
        for o in ons: print(o,'  '+''.join('%7.1f@%-4d'%((lambda r:(100*r[0]/r[1],r[2]))(match(T[x,o],T[y,p]))) for p in ons))
