# SysEx messages for sim/cosim (MULTI=file): multi mode, multi n and the sounds of its 16 parts. usage: dumps.py First.mid second.mid boot.rom n out.syx
import sys, os, struct
import flash
sec = flash.flash_image(sys.argv[2]); rom = struct.unpack('<98304I', open(sys.argv[3], 'rb').read()); n = int(sys.argv[4]); m = sec[0x8000 + 256 * n:0x8100 + 256 * n]
def dump(kind, no, d): b = bytes([0x10, kind, 0, no]) + d; return bytes([0xf0, 0, 0x20, 0x33, 1]) + b + bytes([sum(b) & 127, 0xf7])
o = bytes.fromhex('f000203301107200' + '7a02f7') + dump(0x11, 0, m)
for p in range(16):
    k = 0x10000 + 128 * (128 * m[32 + p] + m[48 + p]); o += dump(0x10, p, b''.join((w & 0xffffff).to_bytes(3, 'big') for w in rom[k:k + 86])[:256])
assert max(x for x in o if x not in (0xf0, 0xf7)) < 128; open(sys.argv[5], 'wb').write(o); print(m[4:14], len(o), 'bytes')
