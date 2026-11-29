"""Generate original Stream Deck icons using Python standard library only."""
from pathlib import Path
import math,struct,zlib
ROOT=Path("com.calebmau.scarlettmixer.sdPlugin/imgs")
ROOT.mkdir(parents=True,exist_ok=True)
def build(name,size,color=False):
    bg=(28,30,36,255)
    red=(246,61,86,255)
    muted=(214,220,229,255)
    rgb=[]
    for y in range(size):
        row=bytearray()
        for x in range(size):
            X=x/size;Y=y/size
            inside=0.08<X<.92 and 0.08<Y<.92
            is_line=False
            if name in ("plugin-icon","category"):
                is_line=(.25<X<.76 and abs(Y-(.51+.12*math.sin((X-.25)*18)))<.033) or (.31<X<.72 and abs(Y-.5)<.022)
            elif name=="volume":
                is_line=(abs(X-.41)<.033 and .22<Y<.79) or (.27<X<.56 and abs(Y-.54)<.04) or (.65<X<.74 and .28<Y<.73)
            elif name=="mute":
                is_line=(.23<X<.47 and .38<Y<.63) or (abs(Y-(1.09-X))<.045 and .56<X<.78)
            elif name=="pad":
                is_line=((.2<X<.8 and .20<Y<.78) and
                         ((abs(X-.31)<.025 or abs(X-.68)<.025) or (abs(Y-.3)<.025 or abs(Y-.68)<.025)))
            elif name=="scene":
                is_line=(.25<X<.74 and .25<Y<.74 and
                         (abs(X-.25)<.03 or abs(X-.73)<.03 or abs(Y-.25)<.03 or abs(Y-.73)<.03))
            elif name=="route":
                is_line=(abs(Y-.36)<.035 and .21<X<.75) or (abs(Y-.67)<.035 and .21<X<.75) or (abs(X-.69)<.04 and .28<Y<.76)
            if is_line and inside: pixel=red if color else muted
            elif inside: pixel=bg
            else: pixel=(0,0,0,0)
            row.extend(pixel)
        rgb.append(b'\x00'+row)
    raw=b''.join(rgb)
    def chunk(kind,data):
        return struct.pack('>I',len(data))+kind+data+struct.pack('>I',zlib.crc32(kind+data)&0xffffffff)
    png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',size,size,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(raw,9))+chunk(b'IEND',b'')
    (ROOT/(name+'.png')).write_bytes(png)
    if size==72: build2(name,144,color)
def build2(name,size,color):
    # Separate high-resolution asset uses the same drawn design.
    global ROOT
    previous=ROOT
    ROOT=Path("com.calebmau.scarlettmixer.sdPlugin/imgs/hires")
    ROOT.mkdir(parents=True,exist_ok=True)
    build(name,size,color)
    file=ROOT/(name+'.png')
    file.rename(previous/(name+'@2x.png'))
    ROOT=previous
for key in ("volume","mute","pad","scene","route","plugin-icon","category"):
    build(key,72 if key!="category" else 28,key!="category")
# Plugin icon should also exist at 144 pixel native resolution for validation.
build("plugin-icon",144,True)
build("category",28,False)
