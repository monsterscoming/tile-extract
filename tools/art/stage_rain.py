"""Paint a looping shower. Store four independent 32-bit compressed cels per exposure.
The art can be edited and re-exported directly in Aseprite, without this generator.
"""
import random
from pathlib import Path
from struct import pack
from zlib import compress
from PIL import Image, ImageDraw

WIDTH, HEIGHT, FRAMES = 640, 360, 16
LAYERS = ('01 / 远雨', '02 / 斜雨', '03 / 近镜水线', '04 / 湿路 · 溅点与水环')


def string(text):
    data = text.encode('utf-8')
    return pack('<H', len(data)) + data


def chunk(kind, data):
    return pack('<IH', len(data)+6, kind) + data


def layer(name):
    return chunk(0x2004, pack('<6HB3x', 1, 0, 0, 0, 0, 0, 255) + string(name))


def cel(n, image):
    pixels = compress(image.tobytes(), 6)
    return chunk(0x2005, pack('<HhhBHh5xHH', n, 0, 0, 255, 2, 0, WIDTH, HEIGHT)+pixels)


def rain(output):
    rng = random.Random(3127)
    groups = []
    for count, low, high, faint, bright in [(620,4,8,19,46),(245,9,16,29,67),(56,17,30,34,68)]:
        groups.append([(rng.randrange(WIDTH), rng.randrange(400), rng.randint(low,high),
                        rng.randint(faint,bright)) for _ in range(count)])
    points = []
    for _ in range(138):
        x = rng.randrange(20,628)
        lo = 342 if x>540 else 319 if x>375 else 294
        points.append((x, rng.randrange(lo,358), rng.randrange(FRAMES), rng.randrange(49,133)))
    frames = []
    for f in range(FRAMES):
        chunks = []
        if f==0:
            chunks.extend(layer(n) for n in LAYERS)
            tag = pack('<H8xHHBH6x4x',1,0,FRAMES-1,0,0) + string('shower')
            chunks.append(chunk(0x2018,tag))
            swatches = [(161,198,228),(255,223,175),(147,196,227),(255,207,128)]
            palette = pack('<III8x',4,0,3)+b''.join(pack('<H4B',0,*rgb,255) for rgb in swatches)
            chunks.append(chunk(0x2019,palette))
        for n, drops in enumerate(groups):
            image = Image.new('RGBA',(WIDTH,HEIGHT))
            px = image.load()
            for u,v,length,alpha in drops:
                y = (v + (n+1)*f*25)%400-36
                x = (u-y//7)%WIDTH
                lit = 370<x<539 and 139<y<293
                peak = alpha*(.48 if x<185 else 1.21 if lit else 1)
                color = (255,223,175) if lit else (161,198,228)
                for j in range(length):
                    if 0<=y+j<HEIGHT:
                        px[(x-j//7)%WIDTH,y+j] = (*color, int(peak*(.39+.61*j/length)))
            chunks.append(cel(n,image))
        image = Image.new('RGBA',(WIDTH,HEIGHT))
        brush = ImageDraw.Draw(image)
        for x,y,phase,peak in points:
            age = (phase+f)%FRAMES
            if age>5:
                continue
            base = (255,207,128) if 379<x<523 or 236<x<260 else (147,196,227)
            c = (*base, int(peak*(1-age/6)))
            if not age:
                brush.line((x,y-1,x,y),fill=c)
            else:
                brush.point([(x-age,y),(x+age,y)], fill=c)
                if age==1:
                    brush.point([(x-1,y-2),(x+1,y-1)],fill=c)
                else:
                    brush.line((x-age+2,y+1,x+age-2,y+1),fill=c)
        chunks.append(cel(3,image))
        payload = b''.join(chunks)
        frames.append(pack('<IHHH2xI',16+len(payload),0xf1fa,len(chunks),65,len(chunks))+payload)
    payload = b''.join(frames)
    header = pack('<I5HIH8xB3xHBBhhHH',128+len(payload),0xa5e0,FRAMES,WIDTH,HEIGHT,32,
                  1,65,0,4,1,1,0,0,8,8)
    Path(output).write_bytes(header.ljust(128,b'\0')+payload)
    print('Rain: 4 layers, 16 frames, 65 ms')
