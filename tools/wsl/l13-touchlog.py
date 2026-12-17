#!/usr/bin/env python3
import sys, os, struct, time
out, dev = sys.argv[1], sys.argv[2]
fmt = 'qqHHi'
sz = struct.calcsize(fmt)
f = open(out, 'w', buffering=1)
f.write("mono_ns,ev_s,ev_us,type,code,value\n")
fd = os.open(dev, os.O_RDONLY)
buf = b''
while True:
    chunk = os.read(fd, sz * 64)
    if not chunk:
        break
    buf += chunk
    n = len(buf) // sz * sz
    for off in range(0, n, sz):
        sec, usec, typ, code, val = struct.unpack(fmt, buf[off:off+sz])
        mono = time.monotonic_ns()
        f.write("%d,%d,%d,%d,%d,%d\n" % (mono, sec, usec, typ, code, val))
    buf = buf[n:]
