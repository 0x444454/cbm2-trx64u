#!/usr/bin/env python3
"""Create a 360x175 RGB332 test image in a bank-0 CBM2 container (no execution)."""
import argparse
import struct
from pathlib import Path

p=argparse.ArgumentParser(description=__doc__)
p.add_argument('output',nargs='?',default='gfx360x175.cbm2')
a=p.parse_args()
colors=[0xFF,0xFC,0x1F,0x1C,0xE3,0xE0,0x03,0x00]
pixels=bytearray(colors[min(7,x*8//360)] for y in range(175) for x in range(360))
# White outline and distinct lower corners expose clipping/stride mistakes.
for x in range(360):pixels[x]=pixels[174*360+x]=0xFF
for y in range(175):pixels[y*360]=pixels[y*360+359]=0xFF
pixels[174*360]=0xE0;pixels[-1]=0x03
Path(a.output).write_bytes(struct.pack('<BHH',0,0x0600,len(pixels))+pixels+struct.pack('<BHHB',0,0x0201,1,1))
print(f'{a.output}: {len(pixels)} RGB332 pixels, bank 0 $0600-$FC17; MOD0 framebuffer enabled')
