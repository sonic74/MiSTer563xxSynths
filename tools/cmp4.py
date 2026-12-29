#!/usr/bin/env python3
# Compare the four ESSI words per frame of gearmulator (xtdsp: 4 x uint32 per frame) with the RTL (sim/mw_dsp: 96 bit, 3 x uint32 per frame).
# Finds, for every emulator output, the RTL word and the frame offset at which they agree and reports how many frames are identical.
import sys
import numpy as np

ref = np.fromfile(sys.argv[1], dtype=np.uint32).reshape(-1, 4) & 0xffffff
w = np.fromfile(sys.argv[2], dtype=np.uint32).reshape(-1, 3).astype(np.uint64)
v = [w[:, 0] | (w[:, 1] << 32), (w[:, 1] >> 32) | (w[:, 2] << 0)]
lo = w[:, 0] | ((w[:, 1] & 0xffffffff) << 32)
hi = (w[:, 1] >> 0) >> 32 | (w[:, 2] << 0)
full = [int(a) | (int(b) << 32) | (int(c) << 64) for a, b, c in zip(w[:, 0], w[:, 1], w[:, 2])]
rtl = np.array([[(x >> (24 * i)) & 0xffffff for i in range(4)] for x in full], dtype=np.uint32).reshape(-1, 4)
names = ["slot0 TX0", "slot0 TX1", "slot1 TX0", "slot1 TX1"]
print(f"frames: emulator {len(ref)}, rtl {len(rtl)}")
ok = True
for c in range(4):
    r = ref[:, c]
    nz = np.nonzero(r)[0]
    if len(nz) == 0:
        print(f"emulator output {c}: silent"); continue
    # a window with varying data
    start = None
    for i in nz:
        if i + 64 < len(r) and len(set(r[i:i + 64].tolist())) > 16: start = i; break
    if start is None: start = nz[0]
    pat = r[start:start + 64]
    found = None
    for rc in range(4):
        x = rtl[:, rc]
        for j in range(len(x) - 64):
            if x[j] == pat[0] and np.array_equal(x[j:j + 64], pat): found = (rc, j - start); break
        if found: break
    if not found:
        print(f"emulator output {c}: no match in the RTL output"); ok = False; continue
    rc, lag = found
    a0 = max(0, -lag); n = min(len(r) - a0, len(rtl) - (a0 + lag))
    a = r[a0:a0 + n]; b = rtl[a0 + lag:a0 + lag + n, rc]
    diff = np.nonzero(a != b)[0]
    nzc = np.count_nonzero(a)
    if len(diff) == 0:
        print(f"emulator output {c} = RTL {names[rc]}, offset {lag} frames: {n} frames IDENTICAL ({nzc} not zero)")
    else:
        ok = False
        print(f"emulator output {c} = RTL {names[rc]}, offset {lag}: {len(diff)} of {n} frames differ, first at emulator frame {a0 + diff[0]} "
              f"({a[diff[0]]:06x} vs {b[diff[0]]:06x}), identical before: {diff[0]}")
print("BIT-IDENTICAL" if ok else "DIFFERENT")
