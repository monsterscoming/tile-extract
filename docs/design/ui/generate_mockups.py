# -*- coding: utf-8 -*-
"""UI 评审配图生成器 v2（复古像素 RPG 质感）（只生成 docs/design/ui/*.png，不改动游戏资源）。
运行：python docs/design/ui/generate_mockups.py
"""
from PIL import Image, ImageDraw, ImageFont
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
ART = os.path.join(ROOT, "assets", "art", "sector32")
OUT_DIR = os.path.dirname(os.path.abspath(__file__))

# ---------- 调色板（全部取自现有 32x32 素材，v2 加深描边 + 加一阶高光/暗部做浮雕） ----------
OUTLINE = (10, 9, 7, 255)        # 比素材描边更深一阶，撑住复古硬核的黑色雕刻边
BG_PANEL = (18, 17, 14, 255)     # 牌面底色
DARKER = (12, 12, 9, 255)
SOCKET = (30, 30, 24, 255)       # 空槽

GOLD_SPEC = (255, 255, 238, 255)   # 最亮高光（宝石反光角）
GOLD_HI = (255, 235, 160, 255)
GOLD = (227, 178, 86, 255)
GOLD_SH = (130, 92, 42, 255)
GOLD_DEEP = (74, 52, 24, 255)       # 浮雕最深暗部

CYAN_SPEC = (235, 255, 253, 255)
CYAN_HI = (190, 245, 244, 255)
CYAN = (101, 201, 212, 255)
CYAN_SH = (41, 117, 128, 255)
CYAN_DEEP = (20, 64, 71, 255)

HP_SPEC = (255, 255, 255, 255)
HP_NORMAL = ((212, 245, 196, 255), (148, 213, 144, 255), (74, 138, 92, 255))
HP_WARN = ((255, 227, 163, 255), (237, 182, 82, 255), (154, 106, 42, 255))
HP_CRIT = ((255, 196, 174, 255), (248, 108, 80, 255), (143, 59, 42, 255))

ENERGY = {
    "blue": ((225, 248, 245, 255), (110, 176, 184, 255), (46, 92, 98, 255)),
    "orange": ((255, 221, 176, 255), (224, 141, 61, 255), (120, 72, 34, 255)),
    "purple": ((245, 210, 232, 255), (181, 110, 156, 255), (92, 58, 80, 255)),
    "none": ((190, 198, 210, 255), (104, 114, 130, 255), (48, 55, 66, 255)),
}
INTENT = ((255, 208, 184, 255), (248, 108, 80, 255), (143, 59, 42, 255))
INTENT_SPEC = (255, 240, 228, 255)
GREEN_HI = (210, 250, 204, 255)
GREEN = (148, 213, 144, 255)
GREEN_SH = (68, 120, 74, 255)


def load32(name):
    return Image.open(os.path.join(ART, name + ".png")).convert("RGBA")


SPR = {n: load32(n) for n in [
    "floor_blue", "floor_orange", "floor_purple", "blue", "orange", "purple",
    "runner", "melee", "crossbow", "warden", "wall", "cell", "chest", "exit",
]}


def paste(dst, src, x, y, alpha=255):
    if alpha < 255:
        src = src.copy()
        a = src.getchannel("A").point(lambda v: v * alpha // 255)
        src.putalpha(a)
    dst.paste(src, (int(x), int(y)), src)


def scale_nearest(im, k):
    return im.resize((im.width * k, im.height * k), Image.NEAREST)


# ---------- 浮雕 / 铆钉 基础绘制（复古 RPG 窗框质感的核心手法） ----------
def bevel_fill(im, x, y, w, h, hi, base, sh, spec=None):
    """矩形内做「L 形」浮雕：左上边=高光，右下边=暗面，中心=主色，左上角再叠一颗最亮高光。"""
    px = im.load()
    for yy in range(h):
        for xx in range(w):
            if yy == 0 or xx == 0:
                c = hi
            elif yy == h - 1 or xx == w - 1:
                c = sh
            else:
                c = base
            px[x + xx, y + yy] = c
    if spec is not None and w > 1 and h > 1:
        px[x, y] = spec


def draw_ornate_frame(im, x0, y0, w, h, hi, sh, spec, bg=BG_PANEL, rivets=True):
    """复古 RPG 窗框：黑色外描边 → 金属浮雕内沿（双线）→ 黑色内凹线 → 四角铆钉高光点。"""
    d = ImageDraw.Draw(im)
    x1, y1 = x0 + w - 1, y0 + h - 1
    d.rectangle([x0, y0, x1, y1], fill=bg)
    d.rectangle([x0, y0, x1, y1], outline=OUTLINE)
    px = im.load()
    for xx in range(x0 + 1, x1):
        px[xx, y0 + 1] = hi
        px[xx, y1 - 1] = sh
    for yy in range(y0 + 1, y1):
        px[x0 + 1, yy] = hi
        px[x1 - 1, yy] = sh
    if w >= 6 and h >= 6:
        d.rectangle([x0 + 2, y0 + 2, x1 - 2, y1 - 2], outline=OUTLINE)
    if rivets:
        for (rx, ry) in [(x0, y0), (x1, y0), (x0, y1), (x1, y1)]:
            px[rx, ry] = spec


def drop_shadow(dst, x, y, w, h, offset=1, alpha=150):
    """左上实体投到右下的 1px 硬投影，强化「卡片浮在棋盘上」的厚度感。"""
    d = ImageDraw.Draw(dst, "RGBA")
    d.rectangle([x + offset, y + offset, x + w - 1 + offset, y + h - 1 + offset],
               fill=(4, 4, 3, alpha))


# ---------- 像素精灵（1 单位 = 1 虚拟像素，32 = 一格） ----------
GRAV_ROWS = [
    "................",
    "......OOOO......",
    ".....OSHHSO.....",
    ".....OSBBDO.....",
    ".....OSBBDO.....",
    ".....OSBBDO.....",
    ".....OSBBDO.....",
    ".....OSBBDO.....",
    "...OOOSBBDOOO...",
    "..OSHHBBBBDDDO..",
    "..OSBBBBBBDDDO..",
    "...OBBBBBBDDO...",
    "....OBBBBDDO....",
    ".....OBBDDO.....",
    "......OOOO......",
    "................",
]


def rows_to_sprite(rows, pal):
    h = len(rows)
    w = max(len(r) for r in rows)
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = im.load()
    for y, r in enumerate(rows):
        for x, c in enumerate(r):
            if c in pal:
                px[x, y] = pal[c]
    return im


GRAV_PAL = {"O": OUTLINE, "S": CYAN_SPEC, "H": CYAN_HI, "B": CYAN, "D": CYAN_SH}
INTENT_PAL = {"O": OUTLINE, "H": INTENT[0], "B": INTENT[1], "S": INTENT[2]}


def build_face_right():
    """玩家朝向标：11x11 实心像素箭头，四阶明暗（高光尖/主金/暗金/描边）+ 尖端宝石高光。"""
    w = h = 11
    mid = (h - 1) / 2.0
    fill = [[False] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            if x <= (w - 1) * (1 - abs(y - mid) / mid):
                fill[y][x] = True
    grid = [[None] * w for _ in range(h)]
    for x in range(w):
        ys = [y for y in range(h) if fill[y][x]]
        for i, y in enumerate(ys):
            if len(ys) == 1:
                grid[y][x] = GOLD_HI
            elif i == 0:
                grid[y][x] = GOLD_HI
            elif i == len(ys) - 1:
                grid[y][x] = GOLD_SH
            else:
                grid[y][x] = GOLD
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = im.load()
    for y in range(h):
        for x in range(w):
            if fill[y][x]:
                px[x, y] = grid[y][x]
            elif any(0 <= y + dy < h and 0 <= x + dx < w and fill[y + dy][x + dx]
                     for dy in (-1, 0, 1) for dx in (-1, 0, 1)):
                px[x, y] = OUTLINE
    if fill[int(mid)][w - 1]:
        px[w - 1, int(mid)] = GOLD_SPEC
    return im


def build_intent_right():
    """敌人移动意图：9x9 开口折角箭头（红，带尖端高光）。"""
    rows = [
        ".OO......",
        ".OHO.....",
        ".OHBS....",
        "..OHBS...",
        "...OHS...",
        "..OHBS...",
        ".OHBS....",
        ".OHO.....",
        ".OO......",
    ]
    pal = dict(INTENT_PAL)
    pal["S"] = INTENT_SPEC
    return rows_to_sprite(rows, pal)


GRAV_ARROW = rows_to_sprite(GRAV_ROWS, GRAV_PAL)       # 16x16 朝下
FACE_RIGHT = build_face_right()                        # 11x11 朝右
INTENT_RIGHT = build_intent_right()                    # 9x9 朝右

DIGITS = {
    "0": ["111", "101", "101", "101", "111"],
    "1": ["010", "110", "010", "010", "111"],
    "2": ["111", "001", "111", "100", "111"],
    "3": ["111", "001", "111", "001", "111"],
    "4": ["101", "101", "111", "001", "001"],
    "5": ["111", "100", "111", "001", "111"],
    "6": ["111", "100", "111", "101", "111"],
    "7": ["111", "001", "010", "010", "010"],
    "8": ["111", "101", "111", "101", "111"],
    "9": ["111", "101", "111", "001", "111"],
    "/": ["001", "001", "010", "100", "100"],
    "+": ["000", "010", "111", "010", "000"],
    "-": ["000", "000", "111", "000", "000"],
    " ": ["000", "000", "000", "000", "000"],
}


def draw_pixel_text(im, x, y, text, color, shadow=None):
    """3x5 像素数字/符号。返回宽度。"""
    px = im.load()
    cx = x
    for ch in text:
        g = DIGITS.get(ch, DIGITS[" "])
        for ry, row in enumerate(g):
            for rx, c in enumerate(row):
                if c == "1":
                    if shadow:
                        px[cx + rx + 1, y + ry + 1] = shadow
                    px[cx + rx, y + ry] = color
        cx += 4
    return cx - x - 1


def hp_state(ratio):
    if ratio <= 0.25:
        return HP_CRIT
    if ratio <= 0.50:
        return HP_WARN
    return HP_NORMAL


def draw_hp_plate(im, x, y, ratio, palette=None):
    """玩家 5 格宝石血条：32x7（黑外描边 + 金属槽齿），每格做浮雕切面，格 = max_hp/5。"""
    px = im.load()
    pal = palette or hp_state(ratio)
    hi, base, sh = pal
    for yy in range(7):
        for xx in range(32):
            px[x + xx, y + yy] = OUTLINE
    for yy in range(1, 6):
        for xx in range(1, 31):
            px[x + xx, y + yy] = DARKER if yy == 1 else SOCKET
    for i in range(5):
        cx = x + 1 + i * 6
        for yy in range(1, 6):
            px[cx + 5, y + yy] = OUTLINE
        seg = max(0.0, min(1.0, ratio * 5.0 - i))
        n = int(round(seg * 5.0))
        if n > 0:
            bevel_fill(im, cx, y + 1, n, 5, hi, base, sh, spec=HP_SPEC if n >= 4 else None)


def draw_energy_plate(im, x, y, energy, energy_max, weapon="none"):
    """10 格能量宝石槽：32x6，每格做浮雕切面，颜色=当前武器色。"""
    px = im.load()
    hi, base, sh = ENERGY.get(weapon, ENERGY["none"])
    for yy in range(6):
        for xx in range(32):
            px[x + xx, y + yy] = OUTLINE
    for yy in range(1, 5):
        for xx in range(1, 31):
            px[x + xx, y + yy] = DARKER if yy == 1 else SOCKET
    ratio = energy / float(max(1, energy_max))
    for i in range(10):
        cx = x + 1 + i * 3
        for yy in range(1, 5):
            px[cx + 2, y + yy] = OUTLINE
        seg = max(0.0, min(1.0, ratio * 10.0 - i))
        n = int(round(seg * 2.0))
        if n > 0:
            bevel_fill(im, cx, y + 1, n, 3, hi, base, sh)


def draw_enemy_plate(im, x, y, hp, max_hp, dim=False):
    """敌人血条：26x8，浮雕红槽 + 3x5 像素数字。"""
    w, h = 26, 8
    px = im.load()
    ratio = max(0.0, min(1.0, hp / float(max(1, max_hp))))
    hi, base, sh = INTENT
    if dim:
        hi = tuple(int(c * 0.6) for c in hi[:3]) + (255,)
        base = tuple(int(c * 0.6) for c in base[:3]) + (255,)
        sh = tuple(int(c * 0.6) for c in sh[:3]) + (255,)
    for yy in range(h):
        for xx in range(w):
            px[x + xx, y + yy] = OUTLINE
    for yy in range(1, h - 1):
        for xx in range(1, w - 1):
            px[x + xx, y + yy] = SOCKET if yy > 1 else DARKER
    fw = int(round((w - 2) * ratio))
    if fw > 0:
        bevel_fill(im, x + 1, y + 1, fw, h - 2, hi, base, sh, spec=(255, 255, 255, 255) if fw >= (w - 4) else None)
    txt = str(max(0, hp))
    tw = len(txt) * 4 - 1
    draw_pixel_text(im, x + (w - tw) // 2, y + 1, txt, (255, 248, 232, 255), shadow=OUTLINE)


# ---------- 32 虚拟像素单元（新方案 v2：复古铆钉窗框 + 宝石状态条） ----------
UNIT_TOP = 22   # 单元画布中，格子左上角的 y 偏移（上方留给血条 + 朝上箭头）
UNIT_H = 74     # 单元画布总高


def unit_canvas(hp=80, max_hp=100, energy=9, energy_max=10, weapon="orange",
                facing="down", enemy=None, dim=False, rim=True):
    """32x74 单元画布：格子占 (0,y0)-(31,y0+31)，血条在上，能量条在下，朝向标在牌外侧。"""
    im = Image.new("RGBA", (32, UNIT_H), (0, 0, 0, 0))
    y0 = UNIT_TOP
    if rim:
        drop_shadow(im, 0, y0, 32, 32, offset=1, alpha=130)
        draw_ornate_frame(im, 0, y0, 32, 32, GOLD_HI, GOLD_SH, GOLD_SPEC)
    if enemy is None:
        paste(im, SPR["runner"], 0, y0)
        draw_hp_plate(im, 0, y0 - 8, hp / float(max_hp))
        if energy is not None:
            draw_energy_plate(im, 0, y0 + 35, energy, energy_max, weapon)
    else:
        paste(im, SPR[enemy], 0, y0)
        draw_enemy_plate(im, (32 - 26) // 2, y0 - 9, int(round(hp / float(max_hp) * 100)), 100, dim=dim)
    if facing:
        arrow = {"right": FACE_RIGHT, "down": FACE_RIGHT.rotate(-90, expand=True),
                 "left": FACE_RIGHT.rotate(180, expand=True), "up": FACE_RIGHT.rotate(90, expand=True)}[facing]
        pos = {
            "right": (34, y0 + 10),
            "left": (-13, y0 + 10),
            "down": (10, y0 + 41),
            "up": (10, y0 - 20),
        }[facing]
        paste(im, arrow, pos[0], pos[1])
    return im


def paste_unit(dst, cx, cy, k, **kw):
    """把单元画布缩放 k 倍贴到画布，(cx,cy) 为格子左上角。"""
    im = unit_canvas(**kw)
    paste(dst, scale_nearest(im, k), cx, cy - UNIT_TOP * k)


# ---------- 地形/框（新方案） ----------
def draw_floor_new(dst, cx, cy, k, color):
    floor = SPR["floor_" + color]
    paste(dst, scale_nearest(floor, k), cx, cy)
    sym = SPR[color]
    paste(dst, scale_nearest(sym, k), cx, cy, alpha=170)


def draw_gravity_new(dst, cx, cy, k, kind="v"):
    """引力墙：墙贴图 + 暗青罩 + 复古铆钉切角框 + 16x16 像素箭头。"""
    cell = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    paste(cell, SPR["wall"], 0, 0)
    tint = Image.new("RGBA", (32, 32), (10, 48, 58, 150))
    cell.alpha_composite(tint)
    px = cell.load()
    for i in range(2, 30):
        px[i, 0] = OUTLINE; px[i, 31] = OUTLINE
        px[0, i] = OUTLINE; px[31, i] = OUTLINE
        px[i, 1] = CYAN_HI; px[i, 30] = CYAN_SH
        px[1, i] = CYAN_HI; px[30, i] = CYAN_SH
    for (hx, hy) in [(0, 0), (31, 0), (0, 31), (31, 31)]:
        px[hx, hy] = CYAN_SPEC
    for y in range(32):
        for x in range(32):
            if (x < 3 or x > 28) and (y < 3 or y > 28):
                cell.putpixel((x, y), SPR["wall"].getpixel((x, y)))
    arrow = {"v": GRAV_ARROW, "<": GRAV_ARROW.rotate(-90, expand=True),
             "^": GRAV_ARROW.rotate(180, expand=True), ">": GRAV_ARROW.rotate(90, expand=True)}[kind]
    paste(cell, arrow, 8, 8)
    paste(dst, scale_nearest(cell, k), cx, cy)


def draw_brackets_new(dst, cx, cy, k, hi, base, sh, arm=6, inset=1, thick=2):
    """角括号预览框（v2）：2px 浮雕 L 形角标（高光/暗面两阶）+ 内投影，比 v1 更厚重。"""
    cell = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    px = cell.load()
    a, b = inset, 31 - inset
    corners = [(a, a, 1, 1), (b, a, -1, 1), (a, b, 1, -1), (b, b, -1, -1)]
    for (x0, y0, sx, sy) in corners:
        ox, oy = x0 + (2 if sx > 0 else -2), y0 + (2 if sy > 0 else -2)
        for i in range(arm):
            xx = ox + sx * i
            yy = y0 + (thick if sy > 0 else -thick - 1)
            if 0 <= xx < 32 and 0 <= yy < 32:
                px[xx, yy] = (10, 9, 7, 150)
        for i in range(arm):
            yy = oy + sy * i
            xx = x0 + (thick if sx > 0 else -thick - 1)
            if 0 <= xx < 32 and 0 <= yy < 32:
                px[xx, yy] = (10, 9, 7, 150)
    for (x0, y0, sx, sy) in corners:
        for i in range(arm):
            for t in range(thick):
                xx, yy = x0 + sx * i, y0 + sy * t
                if 0 <= xx < 32 and 0 <= yy < 32:
                    px[xx, yy] = hi if t == 0 else sh
        for i in range(arm):
            for t in range(thick):
                xx, yy = x0 + sx * t, y0 + sy * i
                if 0 <= xx < 32 and 0 <= yy < 32:
                    px[xx, yy] = hi if t == 0 else sh
        # 角点铆钉高光
        px[x0, y0] = (255, 255, 255, 235)
    paste(dst, scale_nearest(cell, k), cx, cy)


def draw_match_frame_new(dst, cx, cy, k, pip_color):
    """四消预览：双线金框（内缩 2px，高光/暗面两阶）+ 四角铆钉 + 右上宝石色点。"""
    cell = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    px = cell.load()
    for i in range(2, 30):
        px[i, 2] = GOLD_HI
        px[i, 29] = GOLD_SH
        px[2, i] = GOLD_HI
        px[29, i] = GOLD_SH
    for (x0, y0, sx, sy) in [(2, 2, 1, 1), (29, 2, -1, 1), (2, 29, 1, -1), (29, 29, -1, -1)]:
        for i in range(5):
            for t in range(2):
                px[x0 + sx * i, y0 + sy * t] = GOLD_SPEC if t == 0 else GOLD_HI
                px[x0 + sx * t, y0 + sy * i] = GOLD_SPEC if t == 0 else GOLD_HI
        px[x0, y0] = GOLD_SPEC
    pip_hi, pip_base, pip_sh = {
        "blue": ((225, 248, 245, 255), (110, 176, 184, 255), (46, 92, 98, 255)),
        "orange": ((255, 221, 176, 255), (224, 141, 61, 255), (120, 72, 34, 255)),
        "purple": ((245, 210, 232, 255), (181, 110, 156, 255), (92, 58, 80, 255)),
    }[pip_color]
    for yy in range(6):
        for xx in range(6):
            px[22 + xx, 22 + yy] = OUTLINE
    bevel_fill(cell, 23, 23, 4, 4, pip_hi, pip_base, pip_sh, spec=(255, 255, 255, 240))
    paste(dst, scale_nearest(cell, k), cx, cy)


# ---------- 现状（按 battle_board_view.gd 现行公式复刻，tile=96 screen px） ----------
FONT_PATH = r"C:\Windows\Fonts\msyhbd.ttc"


def font(size):
    try:
        return ImageFont.truetype(FONT_PATH, size)
    except Exception:
        return ImageFont.load_default()


def draw_text_outlined(draw, xy, text, fnt, fill, outline, offsets, anchor="la"):
    x, y = xy
    for ox, oy in offsets:
        draw.text((x + ox, y + oy), text, font=fnt, fill=outline, anchor=anchor)
    draw.text((x, y), text, font=fnt, fill=fill, anchor=anchor)


def draw_before_board():
    T = 96
    cols, rows = 6, 4
    W, H = cols * T, rows * T
    im = Image.new("RGB", (W, H), (20, 20, 18))
    d = ImageDraw.Draw(im, "RGBA")

    layout = [
        ["P", "B", "P", "P", "B", "P"],
        ["B", "PLAYER", "P", "O", "B", "O"],
        ["P", "O", "B", "O", "B", "P"],
        ["W", "G", "G", "G", "G", "W"],
    ]

    def s(name, size=T):
        return SPR[name].resize((size, size), Image.NEAREST)

    for r in range(rows):
        for c in range(cols):
            t = layout[r][c]
            x, y = c * T, r * T
            if t in ("P", "B", "O"):
                key = {"P": "purple", "B": "blue", "O": "orange"}[t]
                paste(im, s("floor_" + key), x, y)
                paste(im, s(key), x, y, alpha=165)
            elif t == "W":
                paste(im, s("wall"), x, y)
            elif t == "G":
                paste(im, s("wall"), x, y)
                inner = [x + 2, y + 2, x + T - 2, y + T - 2]
                d.rectangle(inner, fill=(36, 102, 122, 107), outline=(97, 219, 242, 224), width=5)
                fnt = font(20)
                draw_text_outlined(d, (x + T // 2, y + T * 0.5 + 1), "↓", fnt,
                                   (204, 250, 255, 245), (16, 15, 12, 90), [(1, 1)], anchor="mm")
            if (r, c) in [(1, 2), (2, 2)]:
                d.rectangle([x + 10, y + 10, x + T - 10, y + T - 10], outline=(115, 255, 140, 230), width=2)
            if (r, c) == (1, 1):
                d.rectangle([x + 8, y + 8, x + T - 8, y + T - 8], outline=(255, 242, 140, 242), width=3)
                d.ellipse([x + T - 8 - 8, y + 8 - 4, x + T - 8, y + 8 + 4], fill=(212, 137, 73, 255), outline=(255, 255, 255, 230), width=1)

    cx, cy = 1 * T, 1 * T
    center = (cx + T / 2, cy + T / 2)
    radius = 0.54 * T
    d.rectangle([cx + 1, cy + 1, cx + T - 1, cy + T - 1], fill=(19, 18, 14, 240))
    paste(im, s("runner"), cx, cy)
    d.rectangle([cx, cy, cx + T, cy + T], outline=(248, 206, 117, 255), width=2)

    bar_w = radius * 2.05
    bar_h = max(10.0, radius * 0.40)
    edge = max(1.5, bar_h * 0.16)
    hp_y = center[1] - radius * 0.78
    x0 = center[0] - bar_w / 2
    y0 = hp_y - bar_h / 2
    d.rectangle([x0 - edge, y0 - edge, x0 + bar_w + edge, y0 + bar_h + edge], fill=(8, 8, 10, 250))
    d.rectangle([x0, y0, x0 + bar_w, y0 + bar_h], fill=(31, 26, 28, 250))
    d.rectangle([x0, y0, x0 + bar_w * 0.8, y0 + bar_h], fill=(61, 214, 133, 252))
    d.rectangle([x0, y0, x0 + bar_w * 0.8, y0 + bar_h * 0.28], fill=(255, 255, 255, 41))
    d.rectangle([x0 - edge, y0 - edge, x0 + bar_w + edge, y0 + bar_h + edge], outline=(245, 214, 122, 242), width=2)
    f1 = font(24)
    offs = [(-2, 0), (2, 0), (0, -2), (0, 2), (-1.5, -1.5), (1.5, -1.5), (-1.5, 1.5), (1.5, 1.5)]
    draw_text_outlined(d, (center[0], hp_y), "80", f1, (255, 255, 255, 253), (5, 5, 8, 250), offs, anchor="mm")

    e_w = radius * 1.68
    e_h = max(8.0, radius * 0.30)
    ey = center[1] + radius * 0.82
    ex0 = center[0] - e_w / 2
    ey0 = ey - e_h / 2
    eedge = max(1.5, e_h * 0.16)
    d.rectangle([ex0 - eedge, ey0 - eedge, ex0 + e_w + eedge, ey0 + e_h + eedge], fill=(8, 8, 10, 250))
    d.rectangle([ex0, ey0, ex0 + e_w, ey0 + e_h], fill=(31, 26, 28, 250))
    d.rectangle([ex0, ey0, ex0 + e_w * 0.9, ey0 + e_h], fill=(232, 177, 92, 245))
    d.rectangle([ex0, ey0, ex0 + e_w * 0.9, ey0 + e_h * 0.28], fill=(255, 255, 255, 41))
    f2 = font(20)
    offs2 = [(-1.3, 0), (1.3, 0), (0, -1.3), (0, 1.3), (-1, -1), (1, -1), (-1, 1), (1, 1)]
    draw_text_outlined(d, (center[0], ey), "9/10", f2, (255, 255, 255, 252), (5, 5, 8, 250), offs2, anchor="mm")

    fx, fy = 0.0, 1.0
    perp = (-fy, fx)
    tip = (center[0] + fx * (radius + 17), center[1] + fy * (radius + 17))
    base = (center[0] + fx * (radius + 4), center[1] + fy * (radius + 4))
    tri = [tip, (base[0] + perp[0] * 7, base[1] + perp[1] * 7), (base[0] - perp[0] * 7, base[1] - perp[1] * 7)]
    d.polygon(tri, fill=(255, 230, 122, 250), outline=(20, 23, 30, 242))
    return im


def draw_after_board():
    """新方案版面（v2 复古铆钉宝石风）：先按 96px/格 画底格，再叠加 32 虚拟像素×3 的单元。"""
    T = 96
    k = 3
    cols, rows = 6, 4
    im = Image.new("RGBA", (cols * T, rows * T), (20, 20, 18, 255))
    layout = [
        ["P", "B", "P", "P", "B", "P"],
        ["B", "PLAYER", "P", "O", "B", "O"],
        ["P", "O", "B", "O", "B", "P"],
        ["W", "G", "G", "G", "G", "W"],
    ]
    for r in range(rows):
        for c in range(cols):
            t = layout[r][c]
            x, y = c * T, r * T
            if t in ("P", "B", "O"):
                draw_floor_new(im, x, y, k, {"P": "purple", "B": "blue", "O": "orange"}[t])
            elif t == "W":
                paste(im, scale_nearest(SPR["wall"], k), x, y)
            elif t == "G":
                draw_gravity_new(im, x, y, k, "v")
    for (r, c) in [(1, 2), (2, 2)]:
        draw_brackets_new(im, c * T, r * T, k, GREEN_HI, GREEN_SH, GREEN_SH)
    draw_match_frame_new(im, 1 * T, 1 * T, k, "orange")
    paste_unit(im, 1 * T, 1 * T, k, hp=80, max_hp=100, energy=9, energy_max=10,
               weapon="orange", facing="down")
    return im.convert("RGB")


def make_compare():
    before = draw_before_board()
    after = draw_after_board()
    pad, top = 24, 46
    W = pad * 3 + before.width + after.width
    H = top + before.height + pad + 8
    sheet = Image.new("RGB", (W, H), (24, 24, 28))
    d = ImageDraw.Draw(sheet)
    f_title = font(20)
    sheet.paste(before, (pad, top))
    sheet.paste(after, (pad * 2 + before.width, top))
    d.text((pad, 12), "现状复刻（现行代码参数，32px 素材 ×3）", font=f_title, fill=(230, 190, 150))
    d.text((pad * 2 + before.width, 12), "新方案 v2：复古铆钉宝石风（32 虚拟像素网格 ×3）", font=f_title, fill=(180, 235, 190))
    d.line([(pad + before.width + pad // 2, 10), (pad + before.width + pad // 2, H - 10)], fill=(60, 60, 68), width=1)
    out = os.path.join(OUT_DIR, "compare_before_after.png")
    sheet.save(out)
    return out


def make_arrow_spec():
    """方向图标族谱：四类方向符号 × 4 方向，×8 放大。"""
    Z = 8
    tile_px = 30
    cell = tile_px * Z
    left, pad, top = 250, 22, 66
    W = left + 4 * cell + pad
    H = top + 4 * cell + pad
    sheet = Image.new("RGB", (W, H), (30, 31, 38))
    d = ImageDraw.Draw(sheet)
    f = font(20)
    fd = font(15)
    d.text((pad, 14), "方向图标族谱 v2（复古铆钉风；每格 1 虚拟像素 ×8 放大）", font=f, fill=(232, 232, 224))

    labels = [
        "引力墙（32×32 格内）\n16×16 宝石切面箭头，铆钉切角框",
        "玩家朝向（11×11）\n贴状态牌外侧中点，尖端宝石高光",
        "敌人移动意图（9×9）\n贴目标方向格边，红色折角",
        "文本方向符（7×7）\n替代系统字体里的 ↑↓←→",
    ]
    kinds = ["v", "<", "^", ">"]
    arrow7 = {
        "v": ["...#...", "...#...", "...#...", "#######", ".#####.", "..###..", "...#..."],
        "<": ["...#...", "..##...", ".###...", "#######", ".###...", "..##...", "...#..."],
        "^": ["...#...", "..###..", ".#####.", "#######", "...#...", "...#...", "...#..."],
        ">": ["...#...", "...##..", "...###.", "#######", "...###.", "...##..", "...#..."],
    }

    for r in range(4):
        y = top + r * cell
        d.text((pad, y + 40), labels[r], font=fd, fill=(206, 206, 214), spacing=8)
        for c in range(4):
            x = left + c * cell
            tile = Image.new("RGBA", (tile_px + 2, tile_px + 2), (30, 31, 38, 255))
            if r == 0:
                base = SPR["wall"].resize((32, 32), Image.NEAREST).copy()
                base.alpha_composite(Image.new("RGBA", (32, 32), (10, 48, 58, 150)))
                pxb = base.load()
                for i in range(2, 30):
                    pxb[i, 0] = OUTLINE; pxb[i, 31] = OUTLINE
                    pxb[0, i] = OUTLINE; pxb[31, i] = OUTLINE
                    pxb[i, 1] = CYAN_HI; pxb[i, 30] = CYAN_SH
                    pxb[1, i] = CYAN_HI; pxb[30, i] = CYAN_SH
                for (hx, hy) in [(0, 0), (31, 0), (0, 31), (31, 31)]:
                    pxb[hx, hy] = CYAN_SPEC
                for yy in range(32):
                    for xx in range(32):
                        if (xx < 3 or xx > 28) and (yy < 3 or yy > 28):
                            base.putpixel((xx, yy), SPR["wall"].getpixel((xx, yy)))
                arrow = {"v": GRAV_ARROW, "<": GRAV_ARROW.rotate(-90, expand=True),
                         "^": GRAV_ARROW.rotate(180, expand=True), ">": GRAV_ARROW.rotate(90, expand=True)}[kinds[c]]
                paste(base, arrow, 8, 8)
                tile = base.resize((tile_px, tile_px), Image.NEAREST)
            elif r == 1:
                small = Image.new("RGBA", (tile_px, tile_px), (0, 0, 0, 0))
                draw_ornate_frame(small, 0, 0, tile_px, tile_px, GOLD_HI, GOLD_SH, GOLD_SPEC, bg=(20, 19, 15, 255))
                arrow = {"v": FACE_RIGHT.rotate(-90, expand=True), "<": FACE_RIGHT.rotate(180, expand=True),
                         "^": FACE_RIGHT.rotate(90, expand=True), ">": FACE_RIGHT}[kinds[c]]
                paste(small, arrow, (tile_px - 11) // 2 + 1, (tile_px - 11) // 2 + 1)
                tile = small
            elif r == 2:
                small = Image.new("RGBA", (tile_px, tile_px), (27, 40, 42, 255))
                ImageDraw.Draw(small).rectangle([0, 0, tile_px - 1, tile_px - 1], outline=OUTLINE)
                arrow = {"v": INTENT_RIGHT.rotate(-90, expand=True), "<": INTENT_RIGHT.rotate(180, expand=True),
                         "^": INTENT_RIGHT.rotate(90, expand=True), ">": INTENT_RIGHT}[kinds[c]]
                pos = {">": (19, 10), "v": (10, 19), "<": (1, 10), "^": (10, 1)}[kinds[c]]
                paste(small, arrow, pos[0], pos[1])
                tile = small
            else:
                small = Image.new("RGBA", (tile_px, tile_px), (27, 27, 22, 255))
                ImageDraw.Draw(small).rectangle([0, 0, tile_px - 1, tile_px - 1], outline=OUTLINE)
                g = arrow7[kinds[c]]
                px = small.load()
                for yy, row in enumerate(g):
                    for xx, ch in enumerate(row):
                        if ch == "#":
                            px[11 + xx, 11 + yy] = (255, 240, 200, 255)
                tile = small
            big = tile.resize((tile_px * Z, tile_px * Z), Image.NEAREST)
            sheet.paste(big, (x, y))
    out = os.path.join(OUT_DIR, "arrow_family_spec.png")
    sheet.save(out)
    return out


def make_vitals_spec():
    """状态条状态总览：玩家 HP 三态 + 能量四态 + 敌人条（v2 复古铆钉宝石风）。"""
    Z = 5
    pad = 26
    row_h = UNIT_H * Z + 58
    W, H = 1080, 62 + row_h * 3 + 10
    sheet = Image.new("RGBA", (W, H), (30, 31, 38, 255))
    d = ImageDraw.Draw(sheet)
    f = font(20)
    fd = font(15)

    def unit(hp_ratio, energy, emax, weapon, facing="down", enemy=None, dim=False):
        return unit_canvas(hp=hp_ratio * 100, max_hp=100, energy=energy, energy_max=emax,
                           weapon=weapon, facing=(None if enemy is not None else facing),
                           enemy=enemy, dim=dim)

    def row(title, y, items, x0=pad, step=204):
        d.text((pad, y), title, font=fd, fill=(200, 200, 208))
        for i, (kw, lab) in enumerate(items):
            cell = unit(**kw)
            big = scale_nearest(cell, Z)
            x = x0 + i * step
            sheet.paste(big, (x, y + 26), big)
            d.text((x, y + 26 + UNIT_H * Z - 2), lab, font=fd, fill=(224, 224, 232))
        return y + row_h

    d.text((pad, 16), "角色状态条规范 v2（复古铆钉宝石风；32 虚拟像素宽，与格子左右对齐；×5 放大）", font=f, fill=(232, 232, 224))
    y = 60
    y = row("玩家生命条 · 5 格宝石切面（每格 = max_hp / 5；>50% 绿 / 25–50% 琥珀 / ≤25% 红）", y, [
        (dict(hp_ratio=1.0, energy=10, emax=10, weapon="blue"), "满血 100（10/10 蓝能量）"),
        (dict(hp_ratio=0.8, energy=9, emax=10, weapon="orange"), "80 / 100（9/10 橙能量）"),
        (dict(hp_ratio=0.5, energy=6, emax=10, weapon="orange"), "50 / 100 · 琥珀警戒"),
        (dict(hp_ratio=0.25, energy=2, emax=10, weapon="purple"), "25 / 100 · 红色濒危"),
        (dict(hp_ratio=0.0, energy=0, emax=10, weapon="none"), "0 / 100 · 倒下"),
    ])
    y = row("能量槽 · 10 格宝石切面（颜色 = 当前武器色，未装备为灰）", y, [
        (dict(hp_ratio=0.8, energy=10, emax=10, weapon="blue"), "蓝武器 10/10"),
        (dict(hp_ratio=0.8, energy=9, emax=10, weapon="orange"), "橙武器 9/10"),
        (dict(hp_ratio=0.8, energy=4, emax=10, weapon="purple"), "紫武器 4/10"),
        (dict(hp_ratio=0.8, energy=0, emax=10, weapon="none"), "未装备 / 耗尽"),
    ])
    y = row("敌人血条 · 26×8（红色宝石槽 + 3×5 像素数字，与玩家同一套浮雕语法）", y, [
        (dict(hp_ratio=0.8, energy=None, emax=10, weapon="none", enemy="melee"), "警觉 80 / 100"),
        (dict(hp_ratio=0.2, energy=None, emax=10, weapon="none", enemy="melee"), "残血 20 / 100"),
        (dict(hp_ratio=0.8, energy=None, emax=10, weapon="none", enemy="crossbow", dim=True), "休眠（整体压暗）"),
    ])
    out = os.path.join(OUT_DIR, "vitals_spec.png")
    sheet.convert("RGB").save(out)
    return out


if __name__ == "__main__":
    print(make_compare())
    print(make_arrow_spec())
    print(make_vitals_spec())
