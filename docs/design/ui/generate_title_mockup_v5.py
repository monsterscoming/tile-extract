# -*- coding: utf-8 -*-
"""标题页 v5 基准图：超粗无衬线黑体 + 1-bit 二值化点阵放大（字形利落、无灰边）。
沿用 v4 的构图与氛围；只改字体与栅格化方式。
只生成 docs/design/ui/title_mockup_v5.png 与 title_mockup_v5_zoom.png，不改动游戏资源。
运行：py docs/design/ui/generate_title_mockup_v5.py
"""
import math
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(os.path.dirname(__file__), "title_mockup_v5.png")
ZOOM = os.path.join(os.path.dirname(__file__), "title_mockup_v5_zoom.png")
BG = os.path.join(ROOT, "assets", "art", "yunling", "pawnshop", "title.png")
FONTS = "C:/Windows/Fonts"

LAMP = (255, 214, 132)
GOLD = (255, 218, 138)
GOLD_DIM = (232, 218, 190)
INK = (8, 17, 26)
TEAL_DARK = (18, 48, 62)
TEXT_MUTE = (176, 192, 198)
SEAL = (176, 66, 46)
RAIN = (184, 219, 225)


def rgba(c, a=255):
    return (*c, a)


def blank():
    return Image.new("RGBA", (1280, 720), (0, 0, 0, 0))


def pixel_text(canvas, text, font_path, src_size, scale, rect, color,
               glyph_gap=0, weight=0, outline=None, threshold=110):
    """小字号栅格化 → 1-bit 二值化（去抗锯齿灰边）→ 整数倍最近邻放大 = 干净点阵字。"""
    font = ImageFont.truetype(font_path, src_size)
    if weight > 0:
        font.set_variation_by_axes([weight])
    rx, ry, rw, rh = rect
    cw = int(math.ceil(font.getlength(text))) + glyph_gap * max(0, len(text) - 1) + 8
    ch = src_size + 10
    mask = Image.new("L", (cw, ch), 0)
    md = ImageDraw.Draw(mask)
    cx = 4
    for c in text:
        md.text((cx, -2), c, font=font, fill=255)
        cx += font.getlength(c) + glyph_gap
    mask = mask.point(lambda v: 255 if v >= threshold else 0)
    x = rx + (rw - cw * scale) // 2
    y = ry + (rh - ch * scale) // 2
    if outline is not None:
        om = mask.filter(ImageFilter.MaxFilter(3))
        ol = Image.new("RGBA", (cw, ch), (*outline, 235))
        ol.putalpha(om.point(lambda v: int(v * 235 / 255)))
        canvas.alpha_composite(ol.resize((cw * scale, ch * scale), Image.Resampling.NEAREST), (x, y))
    fg = Image.new("RGBA", (cw, ch), (*color, 255))
    fg.putalpha(mask)
    canvas.alpha_composite(fg.resize((cw * scale, ch * scale), Image.Resampling.NEAREST), (x, y))


def main():
    bg = Image.open(BG).convert("RGBA")
    zoom = max(1280 / bg.width, 720 / bg.height)
    sw, sh = round(bg.width * zoom), round(bg.height * zoom)
    bg = bg.resize((sw, sh), Image.Resampling.NEAREST)
    canvas = bg.crop(((sw - 1280) // 2, (sh - 720) // 2,
                      (sw - 1280) // 2 + 1280, (sh - 720) // 2 + 720))

    atm = blank()
    d = ImageDraw.Draw(atm)
    for i in range(9):
        t = i / 8.0
        x0 = int(1160 - t * 360)
        y0 = int(410 - t * 220)
        d.rectangle((x0, y0, x0 + 36, y0 + 36), fill=rgba(LAMP, max(2, int(18 - t * 14))))
    for i in range(28):
        x = (i * 139) % 1280
        y = (i * 63) % 720
        d.line((x, y, x - 2, y + 13), fill=rgba(RAIN, 30), width=1)
    for i in range(22):
        x = 960 + (i * 41) % 290
        y = 280 + (i * 57) % 300
        s = 1 + (i % 2)
        d.rectangle((x, y, x + s, y + s), fill=rgba(LAMP, 60 + (i % 4) * 25))
    for i in range(10):
        x = 720 + (i * 53) % 420
        y = 560 + (i * 29) % 130
        d.rectangle((x, y, x + 10 + (i % 3) * 6, y + 2), fill=rgba(LAMP, 28))
    for i in range(6):
        a = 16 - i * 2
        d.rectangle((0, 0, 140 - i * 22, 720), fill=rgba(INK, a))
        d.rectangle((1280 - (100 - i * 16), 0, 1280, 720), fill=rgba(INK, a))
    for i in range(12):
        t = i / 11.0
        y0 = int(720 * (0.66 + t * 0.34))
        d.rectangle((0, y0, 1280, min(720, y0 + 24)), fill=rgba(INK, int(12 + t * 40)))
    canvas = Image.alpha_composite(canvas, atm)

    ui = blank()
    sans = os.path.join(FONTS, "NotoSansSC-VF.ttf")  # 超粗无衬线黑体
    mono = os.path.join(FONTS, "msyh.ttc")

    # 主标题：34px Weight 900 ×3 = 102px，1-bit 点阵，1 源像素深墨青细描边
    pixel_text(ui, "春风若有怜花意", sans, 34, 3, (120, 60, 1040, 150),
               GOLD, glyph_gap=4, weight=900, outline=TEAL_DARK, threshold=110)
    pixel_text(ui, "杂货铺  ·  山那边", mono, 9, 2, (340, 212, 600, 32),
               GOLD_DIM, glyph_gap=4, threshold=110)
    d = ImageDraw.Draw(ui)
    d.rectangle((488, 250, 496, 258), fill=rgba(SEAL, 240))
    d.point((488, 250), fill=rgba(GOLD, 255))

    menu = [("开始游戏", True), ("设置", False), ("退出游戏", False)]
    for i, (label, selected) in enumerate(menu):
        y = 438 + i * 58
        pixel_text(ui, label, mono, 14, 2, (440, y, 400, 44),
                   GOLD if selected else GOLD_DIM, glyph_gap=4,
                   outline=TEAL_DARK if selected else None, threshold=110)

    pixel_text(ui, "云岭综合服务站", mono, 7, 2, (340, 668, 600, 26),
               (206, 214, 216), outline=INK, threshold=110)
    pixel_text(ui, "v1.5", mono, 7, 2, (1160, 676, 100, 24), TEXT_MUTE, threshold=110)

    canvas = Image.alpha_composite(canvas, ui)
    canvas.convert("RGB").save(OUT, quality=95)
    crop = canvas.crop((120, 50, 1120, 200)).resize((2000, 300), Image.Resampling.NEAREST)
    crop.convert("RGB").save(ZOOM, quality=95)
    print("WROTE", OUT, ZOOM)


if __name__ == "__main__":
    main()
