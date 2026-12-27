import numpy as np
a=np.fromfile('out/dump_rtl.bin',dtype=np.uint32); b=np.fromfile('out/dump_ref.bin',dtype=np.uint32)
def nm(i): return ('P','X','Y')[i//4096]+':%04x'%(i%4096) if i<12288 else 'E:%05x'%(i-12288+0x20000)
d=np.nonzero(a!=b)[0]; print(len(d),'words differ'); 
runs=[]; 
for i in d:
    if runs and i-runs[-1][1]<=8: runs[-1][1]=i
    else: runs.append([i,i])
for s,e in runs[:60]: print(nm(s),'-',nm(e),'rtl',' '.join('%06x'%x for x in a[s:min(e+1,s+5)]),'| ref',' '.join('%06x'%x for x in b[s:min(e+1,s+5)]))
