import struct, sys, time
x, y = int(sys.argv[1]), int(sys.argv[2])
f = open('/dev/input/event0', 'wb', buffering=0)
def ev(t, c, v): f.write(struct.pack('llHHi', 0, 0, t, c, v))
EV_SYN, EV_KEY, EV_ABS = 0, 1, 3
ev(EV_ABS, 0x2f, 0); ev(EV_ABS, 0x39, 4242); ev(EV_ABS, 0x35, x); ev(EV_ABS, 0x36, y)
ev(EV_KEY, 330, 1); ev(EV_ABS, 0, x); ev(EV_ABS, 1, y); ev(EV_SYN, 0, 0)
time.sleep(0.08)
ev(EV_ABS, 0x2f, 0); ev(EV_ABS, 0x39, -1); ev(EV_KEY, 330, 0); ev(EV_SYN, 0, 0)
