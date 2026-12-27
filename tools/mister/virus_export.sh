#!/bin/bash
# Exports the sounds of the selected Virus A sound bank as .syx and .mid files, each one alone and all together.
# MiSTer: copy to /media/fat/Scripts and start it from the Scripts menu. Computer: virus_export.sh bank.syx [target folder]
python3 - "$@" <<'EOF'
import os,re,sys
FAT='/media/fat/'
def vlq(n):
    o=[n&127]; n>>=7
    while n: o.insert(0,(n&127)|128); n>>=7
    return bytes(o)
def mid(msgs):                                        # type 0, one dump every half second
    t=b'\x00\xff\x51\x03\x07\xa1\x20'+b''.join((b'\x00' if i==0 else b'\x60')+b'\xf0'+vlq(len(m)-1)+m[1:] for i,m in enumerate(msgs))+b'\x60\xff\x2f\x00'
    return b'MThd'+(6).to_bytes(4,'big')+b'\x00\x00\x00\x01\x00\x60'+b'MTrk'+len(t).to_bytes(4,'big')+t
def bank_file():
    if len(sys.argv)>1: return sys.argv[1]
    try:
        p=open(FAT+'config/VirusA.s0','rb').read().split(b'\0')[0].decode()
        if p: return p if p.startswith('/') else FAT+p
    except OSError: pass
    return FAT+'games/VirusA/boot.vhd'
def put(fn,data):                                     # an unchanged file is not written again
    try:
        if open(fn,'rb').read()==data: return 0
    except OSError: pass
    with open(fn+'.tmp','wb') as f: f.write(data); f.flush(); os.fsync(f.fileno())
    os.replace(fn+'.tmp',fn); return 1
src=bank_file(); print('Sound bank:',src)
try: d=open(src,'rb').read()
except OSError as e: sys.exit('Cannot read it: %s'%e.strerror)
if len(d)!=65536: sys.exit('This is not a sound bank of the core.')
S=[]
for i in range(128):
    m=d[i*512:i*512+267]
    if not any(m): continue
    if m[:5]!=b'\xf0\x00\x20\x33\x01' or m[266]!=0xf7 or sum(m[5:265])&127!=m[265]: print('U%03d: damaged, skipped'%i); continue
    S.append((i,bytes(m),re.sub(r'[^A-Za-z0-9 ._+#()-]','_',m[249:259].decode('latin1')).strip(' .')))
if not S: sys.exit('No sounds in this bank yet.')
out=sys.argv[2] if len(sys.argv)>2 else os.path.join(os.path.dirname(os.path.abspath(src)),'export',os.path.splitext(os.path.basename(src))[0])
os.makedirs(out,exist_ok=True); n=0
for i,m,name in S:
    fn=os.path.join(out,('U%03d %s'%(i,name)).strip()); n+=put(fn+'.syx',m)+put(fn+'.mid',mid([m])); print('U%03d %s'%(i,name))
n+=put(os.path.join(out,'all sounds.syx'),b''.join(m for _,m,_ in S))+put(os.path.join(out,'all sounds.mid'),mid([m for _,m,_ in S]))
print('%d sounds, %d files written to\n%s'%(len(S),n,out))
EOF
