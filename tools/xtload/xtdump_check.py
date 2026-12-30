# Compares tools/mister/microwave_export.sh with the dumps of the firmware (xtdump). usage, from the project folder: python3 tools/xtload/xtdump_check.py folder_with_xtdump_output
import sys,os,glob,subprocess
S=sys.argv[1]; bad=0
def msgs(fn):
    d=open(fn,'rb').read(); i=22; o=[]
    def v():
        nonlocal i; n=0
        while True:
            b=d[i]; i+=1; n=n<<7|b&127
            if b<128: return n
    while i<len(d):
        v(); b=d[i]; i+=1
        if b==255: i+=1; l=v(); i+=l
        elif b==0xf0: l=v(); o.append(b'\xf0'+d[i:i+l]); i+=l
        else: raise SystemExit('bad event')
    return o
for b in sorted(glob.glob(S+'/*.bin')):
    if not os.path.exists(b[:-3]+'syx'): continue
    r=open(b,'rb').read(); d=open(b[:-3]+'syx','rb').read(); sav=b[:-3]+'sav'
    if len(d)!=67840: continue
    open(sav,'wb').write(b'MWXT FLASH 1'.ljust(512,b'\0')+r[0x28000:])
    p=subprocess.run(['tools/mister/microwave_export.sh',sav,b[:-4]+'_out','releases/mw_boot.rom'],capture_output=True,text=True)
    if p.returncode or p.stderr: print(b,p.stdout[-200:],p.stderr[-600:]); bad+=1; continue
    m=b''.join(msgs(b[:-4]+'_out/all sounds.mid')); diff=[(i//265,i%265-7,m[i],d[i]) for i in range(len(d)) if m[i]!=d[i]]
    j=0x15000; q=r[0x28000:]; n=0
    while (x:=q[0x15000+n]<<8|q[0x15001+n])>n and x<=0x2ff7: n=x
    vers=sum((~q[i*188]&0xfe)!=2 for i in range(256))
    print(os.path.basename(b),'different bytes:',len(diff),diff[:6],'| log used',n,'| old format',vers,'|',p.stdout.splitlines()[-2]); bad+=bool(diff)
print('FAILED' if bad else 'all equal')
