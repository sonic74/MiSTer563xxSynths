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
# SysEx: dumps to the edit buffers and to banks, parameter changes
def dump(c, b, p, d, bad=0, rt=False):
    x = [0, c, b, p] + list(d); m = [0xf0, 0, 0x20, 0x33, 1] + x + [(sum(x) + bad) & 127, 0xf7]
    if rt: m[100:100] = [0xf8]; m[7:7] = [0xfe]
    return 'midi ' + ' '.join('%02x' % v for v in m)
par = lambda pg, p, n, v: 'midi f0 00 20 33 01 10 %02x %02x %02x %02x f7' % (pg, p, n, v)
pw = lambda pg, p, n, v: [(2, 0xf4f400 | pg), (2, p << 16 | n << 8 | v)]
import random; random.seed(1)
def snd(nm, ver=3):
    d = [random.randrange(128) for _ in range(256)]; d[0] = ver; d[240:250] = nm.ljust(10).encode(); return bytes(d)
A, B, C, D, F = (snd(n) for n in ('Edit one', 'Bank snd', 'Part snd', 'Broken', 'Fast'))
m2 = bytearray(mul[3]); m2[4:14] = b'Received  '; m2 = bytes(v & 127 for v in m2)
def mload(m, repl={}):
    r = P(0x116000, words(m))
    for p in range(16):
        k = 128 * m[32 + p] + m[48 + p]
        if k < 256: r += P(0x100000 | p << 8, words(repl[k]) if k in repl else sng[k])
    return r
nm = lambda d: "name '%s'" % d[240:250].decode()
T += [
 (dump(16, 0, 64, A), [], ''), ('wait 90', P(0x104000, words(A)), nm(A)),
 (dump(16, 0, 64, D, bad=1), [], ''), ('wait 90', [], nm(A)),                                  # wrong checksum
 ('midi f0 00 20 33 01 00 10 00 40 01 02 03 f7', [], ''), ('wait 30', [], nm(A)),              # too short
 (dump(16, 0, 64, F, rt=True), [], ''), ('wait 90', midi('f8') + P(0x104000, words(F)), nm(F)),   # real time bytes in between
 (par(0x70, 0x40, 40, 77), [], ''), ('wait 10', pw(0x70, 0x40, 40, 77), nm(F)),
 (par(0x71, 0x40, 1, 5) + ' 90 3c 64', [], ''), ('wait 10', pw(0x71, 0x40, 1, 5) + midi('90 3c 64'), ''),   # order: change, then the note
 (dump(16, 1, 20, B), [], ''), ('wait 90', [], 'program 7'),                                   # bank A020: only stored
 ('midi c0 14', [], ''), ('wait 60', P(0x104000, words(B)), 'program 20 demo 0 ' + nm(B)),
 (dump(16, 1, 20, C), [], ''), ('wait 90', P(0x104000, words(C)), nm(C)),                      # the one that is playing
 (dump(16, 3, 0, D), [], ''), ('wait 90', [], nm(C)), (dump(16, 11, 0, D), [], ''), ('wait 90', [], nm(C)),   # bank C empty, bank U is a file
 (dump(16, 0, 64, A) + dump(16, 0, 64, F)[4:], [], ''), ('wait 90', None, nm(F)),              # two without a pause
 (dump(17, 0, 0, m2), [], ''), ('wait 900', off + mode(2) + mload(m2, {20: C}), "multi 1 no 5 program 20 demo 0 name 'Received  '"),
 (dump(16, 0, 3, D), [], ''), ('wait 90', P(0x100300, words(D)), "'Received  '"),
 (par(0x72, 2, 39, 99), [], ''), ('wait 10', pw(0x72, 2, 39, 99), ''),                         # volume of part 3
 (par(0x72, 1, 32, 1), [], ''), ('wait 60', part(1, 1, m2[49]), ''), (par(0x72, 1, 33, 9), [], ''), ('wait 60', part(1, 1, 9), ''),
 (par(0x72, 0, 105, 3), [], ''), ('wait 900', None, "no 3 program 20 demo 0 name '%s'" % name(3)),
 (dump(17, 1, 3, m2), [], ''), ('wait 900', mload(m2, {20: C}), "no 3 program 20 demo 0 name 'Received  '"),
 (par(0x72, 0, 0x7a, 0), [], ''), ('wait 90', off + mode(0) + P(0x104000, words(F)), 'multi 0 no 3 program 20 demo 0 ' + nm(F))]
# editing with the buttons: part 2 (index 1)
M = bytearray(m2); M[4:14] = m2[4:14]; ps = lambda k: 128 * M[32 + 1] + M[48 + 1]
sn = lambda k: bytes(b for w in ({20: words(C)}.get(k) or sng[k])[80:84] for b in w.to_bytes(3, 'big'))[:10].decode('latin1')
def setv(par, off, step, mx=127):
    v = max(0, min(mx, M[off] + step)); ch = v != M[off]; M[off] = v; return pw(0x72, 1, par, v) if ch else []
buf = lambda: [(9, v) for v in M]
T += [('mode 1', [], ''), ('wait 900', off + mode(2) + mload(m2, {20: C}), "no 3 "), ('buffer', buf(), 'edited 0'),
 ('edit 2 0', [], "part sound %d '%s'" % (ps(0), sn(ps(0))))]
for val, par, o, mx in ((1, 39, 144, 127), (2, 34, 64, 15), (3, 35, 80, 127), (4, 36, 96, 127), (5, 37, 112, 127), (6, 38, 128, 127)):
    for st in (1, 10, 246, 255, 100, 100, 156, 156, 7):
        w = setv(par, o + 1, st - 256 if st > 127 else st, mx); T += [('edit 2 %d' % val, [], ''), ('step %d' % st, None, ''), ('wait 3', None, 'value %d' % M[o + 1])]
        T[-1] = ('wait 3', ('part', w), T[-1][2])
T += [('buffer', buf(), 'edited 1')]
for st in (255, 1, 1, 246):
    n = (M[241] & ~1) | (st < 128); w = pw(0x72, 1, 72, n & 1) if n != M[241] else []; M[241] = n; T += [('edit 2 7', [], ''), ('step %d' % st, None, ''), ('wait 3', ('part', w), 'value %d' % (n & 1))]
T += [('edit 2 0', [], '')]
for st in (1, 1, 'bank', 10, 255, 'bank', 255):
    k = ps(0); k = ((k + 128) % 256 if st == 'bank' else (k + (st - 256 if st > 127 else st)) % 256); M[33], M[49] = k >> 7, k & 127
    T += [('bank' if st == 'bank' else 'step %d' % st, None, ''), ('wait 60', ('part', part(1, k >> 7, k & 127) if k != 20 else P(0x100100, words(C))), "part sound %d '%s'" % (k, sn(k)))]
T += [('buffer', buf(), 'edited 1'), ('save', [], ''), ('wait 5', [], 'no 128 program 20 demo 0')]
M[11:14] = b' 00'
T += [('wait 5', [], "name '%s' edited 0" % M[4:14].decode()), ('edit 0 0', [], ''), ('step 1', [], ''), ('wait 900', None, 'no 0 '), ('step 255', [], ''), ('wait 900', None, "no 128 program 20 demo 0 name '%s' edited 0" % M[4:14].decode()),
 ('buffer', buf(), ''), ('edit 2 1', [], ''), ('step 3', None, ''), ('wait 3', ('part', setv(39, 145, 3)), 'edited 1'), ('save', [], ''), ('wait 5', [], 'no 128 '), ('step 3', None, '')]
out = subprocess.run([sys.argv[1], sys.argv[2]], input='\n'.join(a for a, _, _ in T) + '\n', capture_output=True, text=True).stdout
S = out.split('> ')[1:]; bad = 0; assert len(S) == len(T)
for (a, exp, txt), s in zip(T, S):
    l = s.strip().split('\n'); st = l[-1]; got = [(int(x.split()[0]), int(x.split()[1], 16)) for x in l[1:-1]]; got = [g for g in got if g != (3, 0xfe0000)]
    if a.startswith('wait') and exp is not None and a == 'wait 900' and T[[t[0] for t in T].index(a)][1] is not None: pass
    if isinstance(exp, tuple):                                                 # words may already come during the step
        got = [g for g in pv if g != (3, 0xfe0000)] + got; exp = exp[1]
    pv = [(int(x.split()[0]), int(x.split()[1], 16)) for x in l[1:-1]]
    k = len(exp) if exp is not None else 0
    ok = (exp is None or got == exp or ('demo' in txt and len(got) > k and got[-k:] == exp)) and txt in st
    if not ok:
        bad += 1; d = next((i for i in range(min(len(got), k)) if got[i] != exp[i]), min(len(got), k)); print('WRONG', a[:60], len(got), 'words, expected', k, 'first difference at', d, got[d:d + 3], exp and exp[d:d + 3], st)
    elif k or txt: print('ok   ', a[:60], '%d words' % len(got), st[2:])
print('all right' if not bad else '%d wrong' % bad); sys.exit(bad > 0)
