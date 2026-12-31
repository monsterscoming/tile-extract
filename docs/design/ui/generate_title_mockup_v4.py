# -*- coding: utf-8 -*-
"""标题页 v4 基准图：巨大粗像素主标题压场景 + 大号粗体居中菜单 + 饱满景深氛围。
原创转化「大标题压场 / 粗体居中菜单 / 场景氛围饱满」的通用构成，不复制任何具体游戏版式、Logo 或素材。
沿用已确认：像素风、标题加粗、无突兀硬阴影。
只生成 docs/design/ui/title_mockup_v4.png，不改动任何游戏资源。
运行：py docs/design/ui/generate_title_mockup_v4.py
"""
import math
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(os.path.dirname(__file__), "title_mockup_v4.png")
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
               glyph_gap=0, weight=0, outline=None, outline_width=1):
    """小字号栅格化 + 整数倍最近邻放大 = 点阵像素字；rect 为居中区。"""
    font = ImageFont.truetype(font_path, src_size)
    if weight > 0:
        font.set_variation_by_axes([weight])
    rx, ry, rw, rh = rect
    cw = int(math.ceil(font.getlength(text))) + glyph_gap * max(0, len(text) - 1) + 8
    ch = src_size + 10
    tmp = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    td = ImageDraw.Draw(tmp)
    positions = []
    cx = 4
    for c in text:
        positions.append((cx, -2))
        cx += font.getlength(c) + glyph_gap
    for i, (ox, oy) in enumerate(positions):
        chx = text[i]
        if outline is not None:
            for dx in range(-outline_width, outline_width + 1):
                for dy in range(-outline_width, outline_width + 1):
                    if abs(dx) + abs(dy) <= outline_width + 1:
                        td.text((ox + dx, oy + dy), chx, font=font, fill=rgba(outline, 235))
        td.text((ox, oy), chx, font=font, fill=rgba(color, 255))
    big = tmp.resize((cw * scale, ch * scale), Image.Resampling.NEAREST)
    canvas.alpha_composite(big, (rx + (rw - big.width) // 2, ry + (rh - big.height) // 2))


def main():
    bg = Image.open(BG).convert("RGBA")
    zoom = max(1280 / bg.width, 720 / bg.height)
    sw, sh = round(bg.width * zoom), round(bg.height * zoom)
    bg = bg.resize((sw, sh), Image.Resampling.NEAREST)
    canvas = bg.crop(((sw - 1280) // 2, (sh - 720) // 2,
                      (sw - 1280) // 2 + 1280, (sh - 720) // 2 + 720))

    # 1) 氛围层：当铺窗斜射光束 + 雨丝 + 浮尘 + 景深暗角 + 水洼反光提亮
    atm = blank()
    d = ImageDraw.Draw(atm)
    # 当铺窗暖光束（斜向左上，像素阶梯近似，不做模糊渐变）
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
    # 水洼暖光反光（右下湿路）
    for i in range(10):
        x = 720 + (i * 53) % 420
        y = 560 + (i * 29) % 130
        d.rectangle((x, y, x + 10 + (i % 3) * 6, y + 2), fill=rgba(LAMP, 28))
    # 左右前景与底部景深暗角（多层低 alpha，柔和）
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
    serif = os.path.join(FONTS, "NotoSerifSC-VF.ttf")
    bold = os.path.join(FONTS, "msyhbd.ttc")

    # 2) 巨大粗像素主标题（34px Weight 900 ×3 = 102px），宽字距，1 源像素深墨青细描边
    pixel_text(ui, "春风若有怜花意", serif, 34, 3, (120, 60, 1040, 150),
               GOLD, glyph_gap=4, weight=900, outline=TEAL_DARK, outline_width=1)

    # 3) 副标题：小号宽字距 + 朱砂小方印（无底板）
    pixel_text(ui, "杂货铺  ·  山那边", bold, 9, 2, (340, 212, 600, 32),
               GOLD_DIM, glyph_gap=4)
    d = ImageDraw.Draw(ui)
    d.rectangle((488, 250, 496, 258), fill=rgba(SEAL, 240))
    d.point((488, 250), fill=rgba(GOLD, 255))

    # 4) 大号粗体居中菜单：无底板，选中项灯纸亮色，其余暖灰低亮
    menu = [("开始游戏", True), ("设置", False), ("退出游戏", False)]
    for i, (label, selected) in enumerate(menu):
        y = 438 + i * 58
        pixel_text(ui, label, bold, 14, 2, (440, y, 400, 44),
                   GOLD if selected else GOLD_DIM, glyph_gap=4,
                   outline=TEAL_DARK if selected else None, outline_width=1)

    # 5) 底部版权 / 版本号小字（让画面完整）
    foot_font = ImageFont.truetype(os.path.join(FONTS, "msyh.ttc"), 7)
    foot = "云岭综合服务站"
    _ = foot_font
    pixel_text(ui, foot, os.path.join(FONTS, "msyh.ttc"), 7, 2,
               (340, 668, 600, 26), (206, 214, 216), outline=INK, outline_width=1)
    ver = "v1.5"
    pixel_text(ui, ver, os.path.join(FONTS, "msyh.ttc"), 7, 2,
               (1160, 676, 100, 24), TEXT_MUTE)

    canvas = Image.alpha_composite(canvas, ui)
    canvas.convert("RGB").save(OUT, quality=95)
    print("WROTE", OUT, canvas.size)


if __name__ == "__main__":
    main()
