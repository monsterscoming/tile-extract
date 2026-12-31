# -*- coding: utf-8 -*-
"""标题页 v3 基准图：暖木手作招牌 + 像素粗字 + 场景嵌入式 UI（原创，不复刻具体游戏版式）。
保留 v2 已确认的粗像素标题、无硬阴影；把透明浮字升级为挂在画面里的木牌 / 纸签。
只生成 docs/design/ui/title_mockup_v3.png，不改动任何游戏资源。
运行：py docs/design/ui/generate_title_mockup_v3.py
"""
import math
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(os.path.dirname(__file__), "title_mockup_v3.png")
BG = os.path.join(ROOT, "assets", "art", "yunling", "pawnshop", "title.png")
FONTS = "C:/Windows/Fonts"

# 暖木手作色板（与云岭当铺内景的深木、暖灯呼应，原创配色）
DARK_WOOD = (54, 34, 24)
WOOD = (108, 68, 44)
WOOD_HI = (158, 108, 68)
WOOD_EDGE = (206, 158, 102)
PAPER = (244, 224, 180)
PAPER_DIM = (222, 198, 152)
INK_BROWN = (62, 40, 28)
SEAL = (176, 66, 46)
BRASS = (228, 180, 102)
LAMP = (255, 214, 132)
RAIN = (184, 219, 225)
SHADOW = (16, 14, 12)


def rgba(c, a=255):
    return (*c, a)


def blank():
    return Image.new("RGBA", (1280, 720), (0, 0, 0, 0))


def pixel_text(canvas, text, font_path, src_size, scale, rect, color,
               glyph_gap=0, weight=0, outline=None):
    """小字号栅格化 + 整数倍最近邻放大 = 点阵像素字；rect 为居中区。"""
    font = ImageFont.truetype(font_path, src_size)
    if weight > 0:
        font.set_variation_by_axes([weight])
    rx, ry, rw, rh = rect
    cw = int(math.ceil(font.getlength(text))) + glyph_gap * max(0, len(text) - 1) + 4
    ch = src_size + 8
    tmp = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    td = ImageDraw.Draw(tmp)
    positions = []
    cx = 2
    for c in text:
        positions.append((cx, -2))
        cx += font.getlength(c) + glyph_gap
    for i, (ox, oy) in enumerate(positions):
        chx = text[i]
        if outline is not None:
            for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                td.text((ox + dx, oy + dy), chx, font=font, fill=rgba(outline, 255))
        td.text((ox, oy), chx, font=font, fill=rgba(color, 255))
    big = tmp.resize((cw * scale, ch * scale), Image.Resampling.NEAREST)
    canvas.alpha_composite(big, (rx + (rw - big.width) // 2, ry + (rh - big.height) // 2))


def wood_plaque(layer, rect, hang=False, active=False):
    """手作木牌：深木投影 + 暖木底 + 上下木纹 + 亮边 + 四枚黄铜钉。"""
    d = ImageDraw.Draw(layer)
    x, y, w, h = rect
    d.rectangle((x + 4, y + 4, x + w + 4, y + h + 4), fill=rgba(SHADOW, 150))
    if hang:
        for hx in (x + 64, x + w - 64):
            d.line((hx, y - 28, hx, y + 2), fill=rgba(DARK_WOOD, 255), width=3)
            d.line((hx - 1, y - 28, hx - 1, y + 2), fill=rgba(BRASS, 180), width=1)
    d.rectangle((x, y, x + w - 1, y + h - 1), fill=rgba(WOOD, 255))
    d.rectangle((x + 2, y + 2, x + w - 3, y + 6), fill=rgba(WOOD_HI, 255))
    d.rectangle((x + 2, y + h - 7, x + w - 3, y + h - 3), fill=rgba(DARK_WOOD, 255))
    # 木纹横带（手作颗粒，不跨四角）
    for gy in (y + 14, y + h - 16):
        d.line((x + 14, gy, x + w - 14, gy), fill=rgba(WOOD_HI, 90), width=1)
    edge = WOOD_EDGE if active else (168, 120, 78)
    d.rectangle((x, y, x + w - 1, y + h - 1), outline=rgba(edge, 255), width=1)
    d.line((x + 1, y + 1, x + w - 2, y + 1), fill=rgba(PAPER_DIM, 190 if active else 110), width=1)
    # 四枚黄铜钉
    for nx, ny in ((x + 8, y + 8), (x + w - 9, y + 8), (x + 8, y + h - 9), (x + w - 9, y + h - 9)):
        d.rectangle((nx, ny, nx + 2, ny + 2), fill=rgba(BRASS, 255))
        d.point((nx, ny), fill=rgba(PAPER, 255))
    if active:
        d.rectangle((x + 1, y + 6, x + 4, y + h - 7), fill=rgba(LAMP, 255))


def main():
    bg = Image.open(BG).convert("RGBA")
    zoom = max(1280 / bg.width, 720 / bg.height)
    sw, sh = round(bg.width * zoom), round(bg.height * zoom)
    bg = bg.resize((sw, sh), Image.Resampling.NEAREST)
    canvas = bg.crop(((sw - 1280) // 2, (sh - 720) // 2,
                      (sw - 1280) // 2 + 1280, (sh - 720) // 2 + 720))

    # 氛围：当铺窗暖光呼吸 + 柔和前景暗角（多层低 alpha，无生硬阶梯）
    atm = blank()
    d = ImageDraw.Draw(atm)
    for i in range(6):
        pad = i * 14
        d.rectangle((1060 + pad, 310 + pad, 1260 - pad, 540 - pad),
                    fill=rgba(LAMP, max(2, 16 - i * 2)))
    for i in range(20):
        x = (i * 139) % 1280
        y = (i * 63) % 720
        d.line((x, y, x - 2, y + 12), fill=rgba(RAIN, 26), width=1)
    d.rectangle((0, 0, 1280, 720), fill=rgba((8, 15, 23), 18))
    for i in range(12):
        t = i / 11.0
        y0 = int(720 * (0.66 + t * 0.34))
        d.rectangle((0, y0, 1280, min(720, y0 + 24)), fill=rgba((8, 15, 23), int(14 + t * 44)))
    # 飘浮暖色光点（灯下浮尘）
    for i in range(14):
        x = 980 + (i * 37) % 260
        y = 300 + (i * 53) % 260
        d.rectangle((x, y, x + 1, y + 1), fill=rgba(LAMP, 70 + (i % 3) * 30))
    canvas = Image.alpha_composite(canvas, atm)

    serif = os.path.join(FONTS, "NotoSerifSC-VF.ttf")
    sans = os.path.join(FONTS, "msyh.ttc")
    ui = blank()

    # 1) 标题木牌 (170, 62, 940, 124)：挂绳 + 暖木 + 粗像素字（1px 暖暗描边，无硬投影）
    wood_plaque(ui, (170, 62, 940, 124), hang=True)
    pixel_text(ui, "春风若有怜花意", serif, 19, 3, (170, 72, 940, 104),
               PAPER, glyph_gap=3, weight=700, outline=DARK_WOOD)
    # 木牌左下朱砂小印
    d = ImageDraw.Draw(ui)
    d.rectangle((190, 152, 199, 161), fill=rgba(SEAL, 255))
    d.point((190, 152), fill=rgba(PAPER, 255))

    # 2) 副标题纸签 (460, 202, 360, 34)：米黄纸 + 深棕像素字 + 朱砂角
    d.rectangle((464, 206, 824, 240), fill=rgba(SHADOW, 120))
    d.rectangle((460, 202, 820, 236), fill=rgba(PAPER_DIM, 245))
    d.rectangle((460, 202, 820, 236), outline=rgba(DARK_WOOD, 255), width=1)
    d.rectangle((464, 206, 468, 210), fill=rgba(SEAL, 255))
    pixel_text(ui, "杂货铺  ·  山那边", sans, 8, 2, (460, 204, 360, 30), INK_BROWN)

    # 3) 菜单：三块独立木牌 (96, 432+i*56, 224, 46)，第一块为焦点态
    for i, (label, key, active) in enumerate([("开始游戏", "Enter", True),
                                              ("设置", "S", False),
                                              ("退出游戏", "Esc", False)]):
        rect = (96, 432 + i * 56, 224, 46)
        wood_plaque(ui, rect, active=active)
        d = ImageDraw.Draw(ui)
        # 左侧铜制小图标位（16×16，手绘感几何符号）
        ix, iy = rect[0] + 18, rect[1] + 15
        d.rectangle((ix, iy, ix + 15, iy + 15), fill=rgba(DARK_WOOD, 255), outline=rgba(BRASS, 255), width=1)
        if i == 0:
            d.rectangle((ix + 4, iy + 4, ix + 11, iy + 11), fill=rgba(LAMP, 255))
        elif i == 1:
            d.line((ix + 4, iy + 5, ix + 11, iy + 5), fill=rgba(BRASS, 255), width=2)
            d.line((ix + 4, iy + 9, ix + 11, iy + 9), fill=rgba(BRASS, 255), width=2)
        else:
            d.line((ix + 3, iy + 12, ix + 12, iy + 3), fill=rgba(BRASS, 255), width=2)
        pixel_text(ui, label, sans, 11, 2, (rect[0] + 40, rect[1], 130, rect[3]),
                   PAPER if active else PAPER_DIM, weight=0)
        kw = ImageFont.truetype(sans, 8).getlength(key) * 2
        pixel_text(ui, key, sans, 8, 2, (rect[0] + 168, rect[1], 48, rect[3]), PAPER_DIM)

    # 4) 右下角营业小木牌（生活细节，非年代字样）
    wood_plaque(ui, (1052, 660, 172, 34))
    pixel_text(ui, "秋雨 · 营业中", sans, 7, 2, (1052, 662, 172, 30), PAPER_DIM)

    canvas = Image.alpha_composite(canvas, ui)
    canvas.convert("RGB").save(OUT, quality=95)
    print("WROTE", OUT, canvas.size)


if __name__ == "__main__":
    main()
