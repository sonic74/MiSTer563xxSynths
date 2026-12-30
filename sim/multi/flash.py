# contents of the flash sectors in one of the .mid files, for the tests
import sys
def flash_image(fn):
    d = open(fn, 'rb').read(); out = bytearray(); i = 0
    while (i := d.find(b'\x00\x20\x33', i)) >= 0:
        j = d.index(b'\xf7', i); p = d[i + 4:j]; i = j             # from the 50 to the checksum
        if p[0] != 0x50: continue
        if sum(p[:-1]) & 127 != p[-1]: sys.exit('%s: checksum error' % fn)
        n = p[3:-1]
        if len(n) == 128: out += bytes(n[k + 1] << 4 | n[k] for k in range(0, 128, 2))
    return bytes(out)
