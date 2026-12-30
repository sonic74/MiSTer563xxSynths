# expected words from the original file itself (not from the ROM image), as gearmulator's Microcontroller::loadMulti / partProgramChange send them.
# usage: check.py tb boot.rom First.mid second.mid
import sys, subprocess, runpy, os
import flash
second = flash.flash_image(sys.argv[4])
mul = [second[0x8000 + 256 * k:0x8100 + 256 * k] for k in range(128)]
import struct
rom = struct.unpack('<98304I', open(sys.argv[2], 'rb').read())
sng = [[w & 0xffffff for w in rom[0x10000 + 128 * k:0x10000 + 128 * k + 86]] for k in range(256)]
words = lambda b: [int.from_bytes((b + b'\0\0')[3 * i:3 * i + 3], 'big') for i in range(86)]
P = lambda h, w: [(2, 0xf47555), (2, h)] + [(2, x) for x in w]
part = lambda p, b, n: P(0x100000 | p << 8, sng[128 * b + n])
off = [(3, x << 16) for c in range(16) for x in (0xb0 | c, 123, 0)]
mode = lambda m: [(2, 0xf4f472), (2, 0x7a00 | m)]
def multi(n):
    m = mul[n]; return off + mode(2) + P(0x116000, words(m)) + sum((part(p, m[32 + p], m[48 + p]) for p in range(16)), [])
on = lambda n, ch: [p for p in range(16) if mul[n][64 + p] == ch]
pc = lambda n, ch, b, v: sum((part(p, b if b is not None else mul[n][32 + p], v) for p in on(n, ch) if mul[n][240 + p] & 64), [])
midi = lambda s: [(3, int(x, 16) << 16) for x in s.split()]
single = lambda k: P(0x104000, sng[k])
name = lambda n: mul[n][4:14].decode()
T = [  # action, expected words, expected text in the state line
 ('mode 0', None, ''), ('wait 60', None, 'program 0'),
 ('step 2', [], ''), ('wait 60', single(2), 'multi 0'),
 ('midi 95 3c 64 85 3c 00', [], ''), ('wait 10', midi('90 3c 64 80 3c 00'), ''),
 ('mode 1', [], ''), ('wait 900', multi(0), "no 0 program 2 demo 0 name '%s'" % name(0)),
 ('midi 95 3c 64 85 3c 00', [], ''), ('wait 10', midi('95 3c 64 85 3c 00'), ''),
 ('step 3', [], ''), ('wait 900', multi(3), "no 3 program 2 demo 0 name '%s'" % name(3)),
 ('midi c0 09', [], ''), ('wait 90', pc(3, 0, None, 9), "'%s'" % name(3)),
 ('midi b3 20 01 c3 05', [], ''), ('wait 60', pc(3, 3, 1, 5), ''),
 ('midi b3 20 40 c3 06 b3 07 40', [], ''), ('wait 60', midi('b3 07 40'), ''),          # bank does not exist
 ('demo', [], 'multi 1'), ('wait 300', None, "demo 1 name 'Demo Song '"), ('midi c3 05', [], ''), ('wait 20', None, 'demo 1'),
 ('demo', [], ''), ('wait 900', multi(3), "no 3 program 2 demo 0 name '%s'" % name(3)),
 ('step 248', [], ''), ('wait 900', multi(123), 'no 123'), ('step 10', [], ''), ('wait 900', multi(5), 'no 5 '),
 ('mode 0', [], ''), ('wait 300', off + mode(0) + single(2), 'multi 0 no 5 program 2'),
 ('midi c0 07', [], ''), ('wait 60', single(7), 'program 7')]
out = subprocess.run([sys.argv[1], sys.argv[2]], input='\n'.join(a for a, _, _ in T) + '\n', capture_output=True, text=True).stdout
S = out.split('> ')[1:]; bad = 0; assert len(S) == len(T)
for (a, exp, txt), s in zip(T, S):
    l = s.strip().split('\n'); st = l[-1]; got = [(int(x.split()[0]), int(x.split()[1], 16)) for x in l[1:-1]]; got = [g for g in got if g != (3, 0xfe0000)]
    if a.startswith('wait') and exp is not None and a == 'wait 900' and T[[t[0] for t in T].index(a)][1] is not None: pass
    k = len(exp) if exp is not None else 0
    ok = (exp is None or got == exp or ('demo' in txt and len(got) > k and got[-k:] == exp)) and txt in st
    if not ok:
        bad += 1; d = next((i for i in range(min(len(got), k)) if got[i] != exp[i]), min(len(got), k)); print('WRONG', a, len(got), 'words, expected', k, 'first difference at', d, got[d:d + 3], exp and exp[d:d + 3], st)
    elif k or txt: print('ok   ', a, '%d words' % len(got), st[2:])
print('all right' if not bad else '%d wrong' % bad); sys.exit(bad > 0)
