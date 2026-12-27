# test files made of the factory sounds, renamed so that they can be recognized
import struct,random
random.seed(5); D='sim/files/data/'
w=struct.unpack('<98304I',open('releases/boot.rom','rb').read())
fac=[bytes((w[0x10000+p*128+i//3]>>(16-8*(i%3)))&255 for i in range(256)) for p in range(256)]
def snd(i,name,ver=None):
    d=bytearray(fac[i%256]); d[240:250]=name.encode().ljust(10)[:10]; 
    if ver is not None: d[0]=ver
    return bytes(d)
def dump(d,bank=1,prog=0,dev=0,extra=b''):
    b=bytes([0x00,0x20,0x33,0x01,dev,0x10,bank,prog])+d; cs=sum(b[4:])&0x7f; return b'\xf0'+b+bytes([cs])+extra+b'\xf7'
def vl(n):
    o=[n&127]; n>>=7
    while n: o.insert(0,(n&127)|128); n>>=7
    return bytes(o)
def mid(msgs):
    t=b'\0\xff\x03\x05Virus\0\xff\x51\x03\x07\xa1\x20'
    for m in msgs: t+=b'\x10\xf0'+vl(len(m)-1)+m[1:]
    t+=b'\0\x90\x3c\x40\x10\x80\x3c\0\0\xff\x2f\0'; return b'MThd'+struct.pack('>IHHH',6,0,1,96)+b'MTrk'+struct.pack('>I',len(t))+t
exp={}
def out(fn,data,sounds): open(D+fn,'wb').write(data); exp[fn]=sounds
S=[snd(i*3 if i!=77 else 7,'Syx %03d'%i) for i in range(128)]; out('bank.syx',b''.join(dump(s,1,i) for i,s in enumerate(S)),S)
M=[snd(200-i,'Mid %03d'%i,[2,6,7,5][i%4]) for i in range(130)]; out('bank130.mid',mid([dump(s,3,i&127,0x10) for i,s in enumerate(M)]),M)
multi=b'\xf0\x00\x20\x33\x01\x00\x11\x00\x00'+bytes(256)+b'\x00\xf7'
g=[snd(5,'Good 1'),snd(9,'TI sound',12),snd(17,'Good 3')]
bad=dump(snd(33,'Cut off'))[:150]; noname=bytearray(snd(3,'x')); noname[240]=3
out('mixed.syx',b'junk\x00\x20\x00\x00'+multi+dump(g[0])+bad+dump(g[1],0,0x40,16,bytes(256))+b'\xf0\x43\x00\xf7'+dump(bytes(noname))+dump(g[2])+dump(snd(1,'Incomplete'))[:200],g)
out('nothing.mid',mid([multi]),[]); B=[snd(i*5,'Big%05d'%i) for i in range(1100)]; out('big1100.syx',b''.join(dump(s) for s in B),B[:1024])
with open(D+'expect.txt','w') as f:
    for fn,s in exp.items():
        f.write('%s %d\n'%(fn,len(s)))
        for d in s: d=d+b'\0\0'; f.write(' '.join('%x'%int.from_bytes(d[3*k:3*k+3],'big') for k in range(86))+'\n')
