import numpy as np, sys
L=lambda n:np.fromfile('out/trace_%s.bin'%n,dtype=np.uint64).reshape(-1,6)
a,b=L('rtl'),L('ref'); start=int(sys.argv[1],16) if len(sys.argv)>1 else 0x100
N=['pc','a','b','x','y','r0r4']
def blocks(t):
    i=np.nonzero(t[:,0]==start)[0]; return [t[s:e] for s,e in zip(i,list(i[1:])+[len(t)])]
A,B=blocks(a),blocks(b); print('blocks',len(A),len(B),[len(x) for x in A][:10],[len(x) for x in B][:10])
for k,(x,y) in enumerate(zip(A,B)):
    n=min(len(x),len(y)); d=np.nonzero((x[:n]!=y[:n]).any(axis=1))[0]
    if not len(d): print('block',k,'identical for',n,'instructions (lengths',len(x),len(y),')'); continue
    i=int(d[0]); print('block',k,'first difference at instruction',i)
    for j in range(max(0,i-14),min(n,i+3)): 
        print('  %s %05x a=%014x b=%014x x=%012x y=%012x r=%012x'%('*' if j>=i else ' ',*[int(v) for v in x[j]]), '' if (x[j]==y[j]).all() else '| ref '+' '.join('%s=%x'%(N[q],int(y[j][q])) for q in range(6) if x[j][q]!=y[j][q]))
    # does the pc stream diverge at all?
    dp=np.nonzero(x[:n,0]!=y[:n,0])[0]; print('  first pc difference:',int(dp[0]) if len(dp) else None)
    if k>=6: break
print('==== pc stream divergence')
for k,(x,y) in enumerate(zip(A,B)):
    n=min(len(x),len(y)); dp=np.nonzero(x[:n,0]!=y[:n,0])[0]
    if not len(dp): continue
    i=int(dp[0]); m=((x[:i,1:]!=y[:i,1:]).any(axis=1)); nl=m & ~((x[:i,0]>=0xa80)&(x[:i,0]<=0xaa0)); j=np.nonzero(nl)[0]
    print('block',k,'pc diverges at',i,'rtl',[hex(int(v)) for v in x[i-6:i+4,0]],'ref',[hex(int(v)) for v in y[i-2:i+4,0]],' data differs outside load meter in',len(j),'rows, first',[ (int(q),hex(int(x[q,0]))) for q in j[:4]],'last',[(int(q),hex(int(x[q,0]))) for q in j[-3:]])
