#!/bin/bash
# Exports the sounds from the sound file of the Microwave XT core as standard MIDI files, to be sent to the synthesizer with any MIDI player.
# all sounds.mid = banks A and B, my sounds.mid = only those that differ from the factory sounds, folder "single" = each of these alone.
# The first two store the sounds in their places when played (and replace what is there), a single one only goes to the edit buffer, as in Waldorf's collections.
# MiSTer: copy to /media/fat/Scripts and start it from the Scripts menu.
# Computer: microwave_export.sh "My sounds.sav" [target folder] [folder with the firmware files], otherwise they are taken from the folder of the sound file.
python3 - "$@" <<'EOF'
import os,re,sys
FAT='/media/fat/'
def vlq(n):
    o=[n&127]; n>>=7
    while n: o.insert(0,(n&127)|128); n>>=7
    return bytes(o)
def mid(msgs):                                        # type 0, one dump every 0.25 s (Waldorf's own files: 0.09 to 0.25 s)
    t=b'\x00\xff\x51\x03\x07\xa1\x20'+b''.join((b'\x00' if i==0 else b'\x30')+b'\xf0'+vlq(len(m)-1)+m[1:] for i,m in enumerate(msgs))+b'\x30'+b'\xff\x2f\x00'
    return b'MThd'+(6).to_bytes(4,'big')+b'\x00\x00\x00\x01\x00\x60'+b'MTrk'+len(t).to_bytes(4,'big')+t
def sound_file():
    if len(sys.argv)>1: return sys.argv[1]
    try:
        p=open(FAT+'config/MicrowaveXT.s0','rb').read().split(b'\0')[0].decode()
        if p: return p if p.startswith('/') else FAT+p
    except OSError: pass
    return FAT+'games/MicrowaveXT/My sounds.sav'
def read(fn):
    try: return open(fn,'rb').read()
    except OSError as e: sys.exit('Cannot read %s: %s'%(fn,e.strerror))
def put(fn,data):                                     # an unchanged file is not written again
    try:
        if open(fn,'rb').read()==data: return 0
    except OSError: pass
    with open(fn+'.tmp','wb') as f: f.write(data); f.flush(); os.fsync(f.fileno())
    os.replace(fn+'.tmp',fn); return 1
def convert(o):                                       # sound format 0 -> 1, as the firmware does it when it reads an old sound ($113084)
    a,b,c=o[0xb8],o[0xb9],o[0xba]
    t=[o[0xec],a>>3,(a<<1&15)|b>>6,b>>2&15,(b<<2&15)|c>>5,c>>1&15,o[0xbb],(c&1)|(o[0xed]<<1&255)|(o[0xee]<<2&255)]; u=[o[0x66],o[0x67],o[0x68],o[0x64],o[0x65]]
    o[0xc0:0xf0]=o[0xbc:0xec]; o[0x6c:0xc0]=o[0x64:0xb8]
    for i in range(0xc0,0xf0,3): o[i]+=2*(o[i]>1)
    for i in (0xb0,0xb1,0xb4,0xb5,0xb8,0xb9,0xbc,0xbd): o[i]+=2*(o[i]>1)
    o[0xae]+=2*(o[0xae]>1); o[0x6c:0x71]=u; o[0x64:0x6c]=t; o[0]=1
def unpack(p,rom):                                    # 188 bytes, inverted, bit fields; the field widths are in the firmware
    w=rom[0x14b48:0x14c48] if ~p[0]&0xfe==2 else rom[0x14c48:0x14d48]
    v=int.from_bytes(bytes(x^255 for x in p),'big'); n=1504; o=bytearray()
    for k in w: n-=k; o.append(v>>n&((1<<k)-1))
    if o[0]==0: convert(o)
    o[0x52]|=o[0x5b]&0x70; o[0]=1; return o
def sounds(d,rom):                                    # 96 KB: 256 packed sounds, from $15000 on a list of changes: next, kind, number, data
    P=[bytearray(d[i*188:i*188+188]) for i in range(256)]; a=last=0
    while True:
        r=d[0x15000+a:0x18000]; n=r[0]<<8|r[1]
        if n<=last or n>0x2ff7 or n&1: break
        if r[2]==0: P[r[3]][:]=r[4:192]                # whole sound
        elif r[2]==8:                                 # single bytes
            for k in range(r[4]<<8|r[5]): P[r[3]][r[6+2*k]]=r[7+2*k]
        a=last=n
    return [bytes(unpack(p,rom)) for p in P]
src=sound_file(); print('Sound file:',src,flush=True); d=read(src)
if len(d)!=98816 or (any(d) and d[:512]!=b'MWXT FLASH 1'.ljust(512,b'\0')): sys.exit('This is not a sound file of the Microwave XT core.')
if not any(d): sys.exit('The sound file is still empty. Start the core with it first.')
def firmware(d):                                      # the two flash chips (the lower one starts with C0, the upper one with DE), or both interleaved
    h={}
    for fn in sorted(os.listdir(d)) if os.path.isdir(d) else sys.exit('No such folder: '+d):
        p=os.path.join(d,fn)
        if not os.path.isfile(p) or os.path.getsize(p) not in (131072,262144): continue
        x=read(p)
        if len(x)==262144:
            if x[:2]==b'\xc0\xde': return x
        elif x[0] in (0xc0,0xde): h[x[0]]=x
    if len(h)<2: sys.exit('The firmware files are not in the folder '+d)
    r=bytearray(262144); r[0::2]=h[0xc0]; r[1::2]=h[0xde]; return bytes(r)
rom=firmware(sys.argv[3] if len(sys.argv)>3 else os.path.dirname(os.path.abspath(src)))
if any(sum(rom[a:a+256])!=1504 or max(rom[a:a+256])>7 for a in (0x14b48,0x14c48)): sys.exit('This is not the firmware the script knows (2.33).')
S=sounds(d[512:],rom); F=sounds(rom[0x28000:],rom)
msg=lambda i,s,edit=False: b'\xf0\x3e\x0e\x00\x10'+(b'\x20\0' if edit else bytes((i>>7,i&127)))+s+bytes((sum(s)&127,0xf7))
M=[msg(i,s) for i,s in enumerate(S)]; mine=[i for i in range(256) if S[i]!=F[i]]
if any(max(s)>127 for s in S): sys.exit('The sound file is damaged.')
out=sys.argv[2] if len(sys.argv)>2 else os.path.join(os.path.dirname(os.path.abspath(src)),'export',os.path.splitext(os.path.basename(src))[0])
os.makedirs(os.path.join(out,'single'),exist_ok=True); n=put(os.path.join(out,'all sounds.mid'),mid(M))
if mine: n+=put(os.path.join(out,'my sounds.mid'),mid([M[i] for i in mine]))
for i in mine:
    t='%s%03d %s'%('AB'[i>>7],(i&127)+1,re.sub(r'[^A-Za-z0-9 ._+#()-]','_',S[i][240:256].decode('latin1')).strip(' .')); print(t)
    n+=put(os.path.join(out,'single',t.strip()+'.mid'),mid([msg(i,S[i],True)]))
print('256 sounds, %d of them yours; %d files written to\n%s'%(len(mine),n,out))
EOF
