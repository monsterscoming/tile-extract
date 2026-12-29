"""One-time plate preparation & matte painting. Normal edits need only stage_export.lua.
Run with --build to reconstruct the masters, NEVER over hand-edited masters without backup.
"""
from pathlib import Path
import argparse
import subprocess
import tempfile

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parents[1]
OUT = ROOT / 'assets/art/yunling/stage'
PLATES = OUT / '.plates'
W, H = 640, 360
Y, X = np.mgrid[:H, :W]
RNG = np.random.default_rng(3127)


def normalize(name):
    # Discard the chroma matte BEFORE resampling. Preserve the hard edge of small tools.
    path = PLATES / (name + '.png')
    src = Image.open(path).convert('RGB')
    expected = (96, 232) if name == 'mechanic' else (W, H)
    if src.size == expected:
        return
    assert src.size == ((1024, 1536) if name == 'mechanic' else (1792, 1024))
    if name == 'mechanic':
        src = src.crop((208, 24, 816, 1496))
    data = np.array(src).astype('float32')
    if name in ('mechanic', 'veranda'):
        r, g, b = data.transpose(2, 0, 1)
        key = (np.minimum(r, b) - g > 38) & (b > 65)
        # Cover the magenta spill around the edge of the bulb.
        if name == 'veranda':
            y, x = np.ogrid[:data.shape[0], :data.shape[1]]
            key |= (x > 337) & (x < 441) & (y > 209) & (y < 485) & (b > 120)
        clean = cv2.inpaint(data.astype('uint8'), key.astype('uint8'), 2, cv2.INPAINT_NS)
        opaque = cv2.resize((~key).astype('float32'), expected, interpolation=cv2.INTER_AREA)
        data = np.where(key[..., None], clean, data)
    fx = cv2.resize(data, expected, interpolation=cv2.INTER_AREA)
    detail = fx - cv2.GaussianBlur(fx, (5, 5), .82)
    fx += detail * (.64 if name == 'mechanic' else .54)
    fx = np.clip(fx, 0, 255).astype('uint8')
    im = Image.fromarray(fx)
    if name in ('mechanic', 'veranda'):
        m = opaque >= (.47 if name == 'mechanic' else .51)
        if name == 'mechanic':
            _, labels, stats, _ = cv2.connectedComponentsWithStats(m.astype('uint8'), 8)
            m = labels == (1 + stats[1:, cv2.CC_STAT_AREA].argmax())
        im.putalpha(Image.fromarray(m.astype('uint8') * 255))
    im.save(path, optimize=True)


def mask(points, shape=(H, W)):
    a = np.zeros(shape, np.uint8)
    cv2.fillPoly(a, [np.array(points, np.int32)], 1)
    return a.astype(bool)


def repair(a, region, radius=4):
    return cv2.inpaint(a, region.astype('uint8'), radius, cv2.INPAINT_NS)


def shade(a, gain, lift=(0, 0, 0)):
    return np.clip(a.astype('float32') * gain + lift, 0, 255).astype('uint8')


def quant(a, count=112):
    # Weighted split palette on the final grid; never introduce error-diffusion grain.
    return np.array(Image.fromarray(a).quantize(count, dither=Image.Dither.NONE).convert('RGB'))


def put(folder, name, rgb, region=None):
    im = Image.fromarray(rgb)
    if region is not None:
        im.putalpha(Image.fromarray(region.astype('uint8') * 255))
    im.save(folder / (name + '.png'))


def street(folder):
    basin = np.array(Image.open(PLATES / 'basin.png'))
    # A muted steel blue ramp leaves headroom for hot spots and rain.
    basin = quant(shade(basin, (1.22, 1.31, .98), (3, 6, 9)), 128)
    tower = mask([(272,73),(277,73),(278,85),(294,89),(288,102),(286,110),
                  (320,145),(320,153),(301,154),(283,130),(281,158),(266,161),
                  (264,141),(252,169),(244,172),(264,114),(258,105),(260,92),(272,85)])
    tower &= (basin[..., 1] < 49) | (Y < 86)
    hills = repair(basin, cv2.dilate(tower.astype('uint8'), np.ones((3,3), 'uint8')), 6)
    # Large overlapping painted layers instead of rectangular band slices.
    roofline = [(0,143),(54,163),(113,181),(137,182),(156,204),(202,214),
                (219,202),(249,221),(269,227),(312,207),(337,209),(383,177),
                (410,175),(430,159),(468,149),(531,159),(555,147),(639,138)]
    tier = mask(roofline + [(639,359),(0,359)])
    hidden = hills[np.minimum(Y, np.interp(X, *zip(*roofline)).astype(int) - 1), X]
    put(folder, 'hills', np.where(tier[...,None], cv2.blur(hidden, (9,7)), hills))
    put(folder, 'flats', basin, tier)
    put(folder, 'winder', basin, tower)
    raw = np.array(Image.open(PLATES / 'street.png'))
    base = quant(shade(raw, (1.14, 1.17, 1.20), (3, 6, 10)), 160)
    left = mask([(0,0),(200,0),(179,7),(179,45),(191,54),(188,59),(179,60),
                 (179,90),(195,98),(195,107),(178,112),(178,148),(186,152),(185,269),
                 (198,271),(200,283),(173,291),(131,297),(87,297),(0,308)])
    arcade = mask([(90,181),(200,191),(222,196),(249,187),(253,173),(290,169),
                   (318,154),(365,147),(392,135),(421,131),(464,232),(450,320),
                   (328,300),(293,287),(220,282),(164,296),(114,298)])
    shop = mask([(363,113),(396,102),(426,88),(471,72),(467,58),(631,0),(639,0),
                 (639,338),(623,338),(612,332),(582,325),(565,329),(552,326),
                 (537,318),(442,309),(372,302),(372,250),(390,246),(391,119),(365,118)])
    # Keep the foreground road removable; the valley has its own intact stretch of asphalt.
    road = mask([(0,304),(175,290),(221,282),(273,283),(310,289),(340,298),
                 (394,299),(541,315),(639,334),(639,359),(0,359)])
    put(folder, 'street', base, arcade & ~shop & ~left)
    put(folder, 'road', base, road & ~shop & ~left)
    put(folder, 'tenement', base, left)
    fascia = mask([(411,106),(600,63),(600,110),(411,141)])
    # Repaint the brickwork under the sign so the blank enamel can be moved.
    brick = base.copy()
    sy, sx = np.where(fascia)
    brick[sy, sx] = base[123 + sy % 30, 605 + sx % 26]
    put(folder, 'depot', brick, shop)
    put(folder, 'enamel', base, fascia)
    lettering(folder)


def glyph(text, size, step, font='simhei.ttf', stroke=0):
    f = ImageFont.truetype(font, size)
    bitmap = Image.new('L', (step * len(text), size + 10))
    ctx = ImageDraw.Draw(bitmap)
    for i, ch in enumerate(text):
        ctx.text((i*step + step//2, size//2+5), ch, font=f, anchor='mm',
                 fill=255, stroke_width=stroke, stroke_fill=255)
    return np.array(bitmap.crop(bitmap.getbbox()))


def lettering(folder):
    face = glyph('综合服务站', 24, 30)
    h, w = face.shape
    matrix = cv2.getPerspectiveTransform(np.float32([[0,0],[w,0],[w,h],[0,h]]),
                                        np.float32([[445,110],[589,78],[589,102],[445,128]]))
    letters = cv2.warpPerspective(face, matrix, (W,H)) > 85
    # Two small columns read right-to-left on a stamped lozenge.
    badge = np.zeros((H,W),bool)
    for x, text in [(432,'云岭'),(420,'煤矿')]:
        for i, ch in enumerate(text):
            g = glyph(ch, 11, 12)
            y = 112 + 11*i - (x-420)//5
            badge[y:y+len(g), x:x+g.shape[1]] = g > 80
    gold = shade(np.full((H,W,3), (248,209,139), np.uint8),
                 (1.03-(X[...,None]-420)/970) * RNG.uniform(.91,1.05,(H,W,1)))
    put(folder, 'gold', quant(gold, 10), letters | badge)
    red = np.zeros((H,W),bool)
    for i, ch in enumerate('公用电话'):
        g = glyph(ch, 12, 14)
        y = 203+14*i
        red[y:y+len(g), 400:400+g.shape[1]] = g>88
    put(folder, 'call', np.full((H,W,3),(255,203,126), np.uint8), red)
    # Offset a clean lead-type impression by one pixel, keeping the counters open.
    mark = glyph('雾线撤离', 42, 45, 'simsun.ttc')
    ly, lx = np.mgrid[:52,:184]
    ink = np.zeros_like(lx, dtype=bool)
    ink[5:5+len(mark), 4:4+mark.shape[1]] = mark>102
    ink = cv2.dilate(ink.astype('uint8'), np.array([[0,1,0],[1,1,0],[0,0,0]],'uint8'))>0
    # Draw the rain radical as an eave with four drops. Keep both the crossbar and tile gaps.
    ink[2:20,:45] = False
    ink[5:7,9:38] = True
    ink[4:7,33:36] = True
    ink[3:5,34] = True
    ink[7:19,21:25] = True
    ink[9:11,5:42] = True
    ink[10:14,5:8] = True
    ink[12:16,4:7] = True
    ink[10:14,38:41] = True
    ink[12:15,37:39] = True
    for x in (11,28):
        for y in (12,16):
            ink[y:y+2,x:x+5] = True
            ink[y+1:y+3,x+3:x+7] = True
    # Deliberate pinholes only in thick areas, never along the serif hairlines.
    thick = cv2.erode(ink.astype('uint8'), np.ones((3,3),'uint8'))>0
    ink &= ~((RNG.uniform(size=ink.shape)<.023) & thick)
    color = shade(np.full((*ink.shape,3),(255,241,209), np.uint8),
                  np.where(ly[...,None]<27,1,1-(ly[...,None]-26)*.006))
    put(folder, 'type', quant(color, 8), ink)


def porch(folder):
    src = np.array(Image.open(PLATES / 'veranda.png'))
    # Slide the counter 60 px into the safe zone; keep a whole bicycle behind the mission panel.
    # Compress only the empty bay, not the props. Side jambs are completed in Aseprite.
    u = np.interp(X,[0,60,287,402,570,639],[0,0,227,471,639,639]).round().astype(int)
    room = src[Y,u]
    opaque = room[...,3]>0
    rgb = quant(shade(room[...,:3], (1.12,1.15,1.21),(2,4,8)), 152)
    lamp = mask([(189,0),(197,0),(197,35),(231,63),(234,69),(212,73),
                 (199,78),(188,78),(182,74),(156,71),(156,64),(186,39)])
    lamp &= opaque
    phone = mask([(195,220),(205,216),(211,203),(213,195),(219,188),(240,184),
                  (257,186),(269,191),(268,201),(259,201),(272,216),(271,226),
                  (215,229),(195,227)]) & opaque
    counter = (X<289) & (Y>=np.interp(X,[0,87,110,128,143,165,188,195,230,270,288],
                                               [199,166,194,189,189,214,215,222,222,221,221]))
    counter |= mask([(60,226),(60,162),(79,155),(87,167),(95,212),(134,209),(135,225)])
    counter &= opaque & (Y<np.interp(X,[0,90,154,277,288],[361,361,348,307,303]))
    door = (X>=380)&(Y>37)&opaque & ((Y<283)|mask([(399,263),(639,248),(639,351),
                                    (562,345),(560,331),(487,325),(478,303),(412,306)]))
    floor = (Y>=283)&~door&~counter
    beam = (Y<43) & ~lamp & opaque
    # At the handset cut, extend the timber post behind it, not the magenta matte.
    surround = opaque & ~floor & ~counter & ~door & ~beam & ~lamp & ~phone
    surround |= ((lamp|phone) & ((X<180)|((X>=218)&(X<=239))) & (Y>=39))
    frame = rgb.copy()
    replace = (lamp | phone) & surround
    frame[replace] = rgb[125, X[replace]]
    put(folder, 'frame', frame, surround)
    put(folder, 'beam', repair(rgb,lamp), beam | (lamp&(Y<39)))
    put(folder, 'door', rgb, door)
    ground = rgb.copy()
    ground[floor & ~opaque] = rgb[287, X[floor & ~opaque]]
    put(folder, 'floor', ground, floor)
    desk = rgb.copy()
    under = phone & counter
    desk[under] = rgb[231, X[under]]
    put(folder, 'desk', desk, counter)
    put(folder, 'phone', rgb, phone)
    put(folder, 'lamp', rgb, lamp)


def mechanic(folder):
    a = np.array(Image.open(PLATES / 'mechanic.png'))
    y, x = np.mgrid[:232,:96]
    valid = a[...,3]>0
    body = a[...,:3].copy()
    # Despill & use a curated, common 48-entry ramp across the animation.
    r,g,b = body.transpose(2,0,1).astype(int)
    spill = (r>g+16)&(b>g+19)&valid
    body[spill] = [16,19,29]
    ramp = ['080e19','101525','181f30','222e43','303f58','415978','6387a2','a3bfd0',
            '0a1627','102441','153256','1a416c','255382','356797','548db1','83b6cc',
            '24151b','46252a','743628','924832','b2643e','d07b47','e3985d','f4b477',
            'ffcd8b','ffe6a0','ffedc0','e2c7ab','ac9686','806f63','524343','2d292c',
            '1e1917','33241d','493326','64452a','845634','aa7540','ce9448','eba74c',
            '27271e','403820','594a27','776035','928555','d4b872','872c21','d64427']
    pal = np.array([tuple(bytes.fromhex(v)) for v in ramp], np.int32)
    dist = ((body[:,:,None,:].astype(np.int32)-pal)**2).sum(axis=3)
    ink = pal[dist.argmin(2)].astype('uint8')
    edge = valid & (cv2.erode(valid.astype('uint8'), np.ones((3,3),'uint8'))==0)
    ink[edge & (ink[...,0]<100) & (ink[...,2]<80)] = pal[0]
    def part(points):
        return mask(points, valid.shape) & valid
    legs = part([(16,113),(35,120),(52,118),(62,111),(70,119),(83,143),(95,231),(0,231),(0,144),(24,132)])
    arm = part([(0,68),(17,68),(27,78),(23,109),(22,129),(24,139),(35,147),
                (35,158),(21,159),(21,148),(0,141)])
    bag = part([(51,92),(62,93),(69,99),(82,98),(95,116),(95,137),(75,136),
                (65,130),(62,118),(59,102)])
    head = part([(12,0),(72,0),(62,39),(51,36),(40,41),(28,38),(18,32)])
    sleeve = part([(49,79),(64,77),(72,70),(81,70),(94,84),(85,103),(71,96),
                   (56,91),(50,87)])
    # Underpaint only along internal seams. The outside contour remains a hard alpha cut.
    ordered = [('tool',arm),('grip',sleeve),('pouch',bag),('face',head),('legs',legs)]
    rest = valid.copy()
    for name, m in ordered:
        area = m & rest
        if name == 'legs':
            # The spanner moves independently. Continue the navy trouser fold under its jaw.
            patch = arm & (y>=137) & (x>=26)
            cloth = ink.copy()
            cloth[patch] = ink[y[patch], np.maximum(36, x[patch])]
            cloth[patch & (x==26)] = pal[0]
            put(folder, name, cloth, area | patch)
        else:
            put(folder, name, ink, area)
        rest &= ~m
    put(folder, 'jacket', ink, rest)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--aseprite', default='D:/SoftWare/Aseprite/app/aseprite.exe')
    parser.add_argument('--build', action='store_true', help='Overwrite the selected Aseprite masters')
    parser.add_argument('--only', choices=['plates','rain','all'], default='all')
    args = parser.parse_args()
    if not args.build:
        parser.print_help()
        return
    if args.only != 'plates':
        from stage_rain import rain
        rain(OUT / 'rain.aseprite')
        if args.only == 'rain':
            return
    with tempfile.TemporaryDirectory(prefix='parts_', dir=PLATES) as tmp:
        folder = Path(tmp)
        for name in ('street','basin','veranda','mechanic'):
            normalize(name)
        street(folder)
        porch(folder)
        mechanic(folder)
        cmd = [args.aseprite, '-b', '--script-param','input='+folder.as_posix(),
               '--script-param','dest='+OUT.as_posix(), '--script', str(TOOLS/'stage_build.lua')]
        log = subprocess.run(cmd, cwd=ROOT, timeout=90, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        print(log.stdout.decode('utf-8', errors='replace'))
        if log.returncode or b'STAGE_MASTERS_OK' not in log.stdout:
            raise RuntimeError('Aseprite build did not complete')


if __name__ == '__main__':
    main()
