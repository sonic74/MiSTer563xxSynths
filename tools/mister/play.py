import os, fcntl, struct, time, glob, sys
fd = os.open('/dev/ttyS1', os.O_RDWR | os.O_NOCTTY)
t = bytearray(44); fcntl.ioctl(fd, 0x802C542A, t)                       # TCGETS2
i, o, c, l = struct.unpack_from('4I', t); print('ttyS1 speed before:', struct.unpack_from('2I', t, 36))
struct.pack_into('4I', t, 0, 0, 0, 0o010000 | 0o60 | 0o200 | 0o4000, 0)  # raw, BOTHER | CS8 | CREAD | CLOCAL
struct.pack_into('2I', t, 36, 31250, 31250); fcntl.ioctl(fd, 0x402C542B, t)
fcntl.ioctl(fd, 0x802C542A, t); print('now:', struct.unpack_from('2I', t, 36))
def m(*b): os.write(fd, bytes(b))
def shot(n): open('/dev/MiSTer_cmd', 'w').write('screenshot\n'); time.sleep(1.5)
for n in (60, 64, 67): m(0x90, n, 100)
time.sleep(1.0); shot('chord')
for v in list(range(0, 128, 4)) + list(range(127, 40, -4)): m(0xb0, 40, v); time.sleep(0.03)
shot('sweep')
for n in (60, 64, 67): m(0x80, n, 0)
time.sleep(2.5); m(0xc0, 3); time.sleep(0.5)
m(0x90, 48, 110); time.sleep(0.6); shot('prog3'); m(0x80, 48, 0); time.sleep(3); shot('released')
os.close(fd)
