#!/usr/bin/env python3
"""Generate placeholder iOS icon PNGs using only Python standard library."""
import os, struct, zlib

def png(path, size):
    raw = bytearray()
    for y in range(size):
        raw.append(0)
        for x in range(size):
            dx = (x-size*.5)/size
            dy = (y-size*.5)/size
            bolt = (abs(dx + dy*.28) < .12 and -.35 < dy < .36)
            r,g,b = (255,213,45) if bolt else (27,35,61)
            raw.extend((r,g,b,255))
    def chunk(tag, data):
        return struct.pack(">I",len(data))+tag+data+struct.pack(">I",zlib.crc32(tag+data)&0xffffffff)
    data=b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">2I5B",size,size,8,6,0,0,0))+chunk(b"IDAT",zlib.compress(raw,9))+chunk(b"IEND",b"")
    with open(path,"wb") as f: f.write(data)

os.makedirs("build/icons",exist_ok=True)
png("build/icons/app_icon.png",1024)
