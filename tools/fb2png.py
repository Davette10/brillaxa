import sys, zlib, struct
raw=open(sys.argv[1],'rb').read(); yoff=int(sys.argv[3]); W,H,ST=720,1280,2880
rows=[]
for y in range(yoff, yoff+H):
    r=raw[y*ST:(y+1)*ST]; px=bytearray(W*3)
    px[0::3]=r[2::4]; px[1::3]=r[1::4]; px[2::3]=r[0::4]   # BGRA -> RGB
    rows.append(b'\x00'+bytes(px))
def chunk(t,d): return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d)&0xffffffff)
open(sys.argv[2],'wb').write(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',W,H,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(b''.join(rows)))+chunk(b'IEND',b''))
