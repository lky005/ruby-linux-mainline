#!/usr/bin/env python3
import ctypes, os, time
lib = ctypes.CDLL("libdrm.so.2")
lib.drmCrtcGetSequence.restype = ctypes.c_int
lib.drmCrtcGetSequence.argtypes = [ctypes.c_int, ctypes.c_uint32,
                                   ctypes.POINTER(ctypes.c_uint64),
                                   ctypes.POINTER(ctypes.c_uint64)]
fd = os.open("/dev/dri/card1", os.O_RDWR)

def irqs():
    d = {}
    for l in open("/proc/interrupts"):
        if "rdma" in l or ("ovl" in l and "1400" in l):
            p = l.split()
            d[p[-1]] = int(p[1])
    return d

s = ctypes.c_uint64(); n = ctypes.c_uint64()
i0 = irqs()
lib.drmCrtcGetSequence(fd, 61, ctypes.byref(s), ctypes.byref(n))
q0 = s.value; t0 = time.monotonic()
time.sleep(2.0)
t1 = time.monotonic()
lib.drmCrtcGetSequence(fd, 61, ctypes.byref(s), ctypes.byref(n))
q1 = s.value; i1 = irqs()
print("vblank_seq_rate %.1f Hz" % ((q1 - q0) / (t1 - t0)))
for k in sorted(i1):
    print(" %s %.1f/s" % (k, (i1[k] - i0.get(k, 0)) / (t1 - t0)))
