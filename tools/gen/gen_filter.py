#!/usr/bin/env python3
# Program and constants of the small floating point unit in rtl/filter_view.sv (curve of the two filters of a voice): writes rtl/filter_prog.svh
# Numbers: sign, exponent (9 bits, signed), 18 bit mantissa with the leading one: mant * 2^(exp - 17).
import math, os
R = {}; K = {}; P = []
def reg(n): return R.setdefault(n, len(R))
def const(v):
    s = v < 0; v = abs(v); e = math.floor(math.log2(v)); m = round(v * 2 ** (17 - e))
    if m == 1 << 18: m >>= 1; e += 1
    w = s << 27 | (e & 511) << 18 | m; return 32 + K.setdefault(w, len(K))
MUL, ADD, SUB, LD, LOG, LOOP, OUT = range(7); ALWAYS, TWICE, SERP, SERN, PAR, SPLIT = range(6)
src = lambda a: const(a) if isinstance(a, float) else reg(a)
def op(o, d, a, b, c=ALWAYS): P.append(c << 20 | o << 17 | d << 12 | a << 6 | b)
def mul(d, a, b, c=ALWAYS): a, b = src(a), src(b); op(MUL, reg(d), a, b, c)
def add(d, a, b, c=ALWAYS): a, b = src(a), src(b); op(ADD, reg(d), a, b, c)
def sub(d, a, b, c=ALWAYS): a, b = src(a), src(b); op(SUB, reg(d), a, b, c)
def log(slot, a, c=ALWAYS): op(LOG, slot, src(a), 0, c)
def mag(slot, n, c=ALWAYS): mul('t', n + 'r', n + 'r', c); mul('u', n + 'i', n + 'i', c); add('t', 't', 'u', c); log(slot, 't', c)
# once per picture: whole numbers in units of 2^-23
for k, n in enumerate('SN1 PN1 MN1 SD1 PD1 MD1 SN2 PN2 MN2 SD2 PD2 MD2 q g1 sh n'.split()): op(LD, reg(n), k, 0)      # n = 1 - |m|
for s, g in ((5, 'g1'), (6, 'sh')): mul('t', g, g); log(s, 't')
mul('M', 'q', math.sqrt(.5), SERP); add('M', 'q', 'q', PAR); sub('M', 'g1', 'g1', SERN); sub('M', 'M', 'q', SERN)     # q = m; SERN: |m|
mul('t', 'M', 'M', PAR); log(7, 't', PAR)
mul('w', 1.0, 2 * math.pi * 30 / 46875 / 2)                                                                         # half the angle
op(LOOP, 0, 0, 0)
# per column: sine and cosine of half the angle, p = 1 - cos w, s = sin w
mul('q', 'w', 'w')
mul('t', 'q', 1 / 362880); sub('t', 't', 1 / 5040); mul('t', 't', 'q'); add('t', 't', 1 / 120); mul('t', 't', 'q'); sub('t', 't', 1 / 6); mul('t', 't', 'q'); add('t', 't', 1.0); mul('sh', 't', 'w')
mul('t', 'q', 1 / 40320); sub('t', 't', 1 / 720); mul('t', 't', 'q'); add('t', 't', 1 / 24); mul('t', 't', 'q'); sub('t', 't', .5); mul('t', 't', 'q'); add('t', 't', 1.0)
mul('s', 'sh', 't'); add('s', 's', 's'); mul('p', 'sh', 'sh'); add('p', 'p', 'p')
for i in '12':
    for n in 'ND': mul('t', 'p', 'P' + n + i); sub(n + i + 'r', 'S' + n + i, 't'); mul(n + i + 'i', 'M' + n + i, 's')
# 24 dB: twice the same filter, the gain once more
for n in ('N1', 'D1'):
    mul('t', n + 'r', n + 'r', TWICE); mul('u', n + 'i', n + 'i', TWICE); mul(n + 'i', n + 'i', n + 'r', TWICE); add(n + 'i', n + 'i', n + 'i', TWICE); sub(n + 'r', 't', 'u', TWICE)
for x in 'ri': mul('N1' + x, 'N1' + x, 'g1', TWICE)
# serial: F1 (F2 + M) or F2 (|m| + (1 - |m|) F1); parallel: F2 + M F1
for x in 'ri':
    mul('t', 'D2' + x, 'M', SERP); add('K' + x, 'N2' + x, 't', SERP)
    mul('t', 'N1' + x, 'n', SERN); mul('u', 'D1' + x, 'M', SERN); add('K' + x, 't', 'u', SERN)
mul('t', 'N2r', 'D1r', PAR); mul('u', 'N2i', 'D1i', PAR); sub('Kr', 't', 'u', PAR); mul('t', 'N2r', 'D1i', PAR); mul('u', 'N2i', 'D1r', PAR); add('Ki', 't', 'u', PAR)
mul('t', 'N1r', 'D2r', PAR); mul('u', 'N1i', 'D2i', PAR); sub('t', 't', 'u', PAR); mul('t', 't', 'M', PAR); add('Kr', 'Kr', 't', PAR)
mul('t', 'N1r', 'D2i', PAR); mul('u', 'N1i', 'D2r', PAR); add('t', 't', 'u', PAR); mul('t', 't', 'M', PAR); add('Ki', 'Ki', 't', PAR)
for s, n in enumerate(('N1', 'D1', 'N2', 'D2')): mag(s, n)
for c in (SERP, SERN, PAR): mag(4, 'K', c)
mul('w', 'w', (20000 / 30) ** (1 / 576)); op(OUT, 0, 0, 0)
assert len(R) <= 32 and len(K) <= 32 and len(P) <= 256, (len(R), len(K), len(P))
o = '// made by tools/gen/gen_filter.py, do not edit\n'
o += 'function automatic logic [22:0] prog(input logic [7:0] a);\n\tcase (a)\n' + ''.join("\t\t8'd%d: prog = 23'h%06x;\n" % x for x in enumerate(P)) + "\t\tdefault: prog = 23'h%06x;\n\tendcase\nendfunction\n" % (OUT << 17)
o += 'function automatic logic [27:0] konst(input logic [4:0] a);\n\tcase (a)\n' + ''.join("\t\t5'd%d: konst = 28'h%07x;\n" % (i, w) for w, i in K.items()) + "\t\tdefault: konst = 28'd0;\n\tendcase\nendfunction\n"
o += 'function automatic logic [5:0] logt(input logic [5:0] a);\n\tcase (a)\n' + ''.join("\t\t6'd%d: logt = 6'd%d;\n" % (i, min(63, round(64 * math.log2(1 + (i + .5) / 64)))) for i in range(64)) + '\tendcase\nendfunction\n'
open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../rtl/filter_prog.svh'), 'w').write(o)
print(len(P), 'instructions,', len(R), 'registers,', len(K), 'constants')
