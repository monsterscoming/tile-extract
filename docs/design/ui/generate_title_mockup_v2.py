# -*- coding: utf-8 -*-
"""标题页 v2 基准图：保留原版构图，只把字体换成像素风（低分辨率栅格化 + 最近邻放大）。
零新字体资产，Godot 中可用 SubViewport 低分辨率渲染 + 最近邻采样复现。
只生成 docs/design/ui/title_mockup_v2.png，不改动任何游戏资源。
运行：py docs/design/ui/generate_title_mockup_v2.py
"""
import math
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(os.path.dirname(__file__), "title_mockup_v2.png")
BG = os.path.join(ROOT, "assets", "art", "yunling", "pawnshop", "title.png")
FONTS = "C:/Windows/Fonts"

INK = (8, 15, 23)
PAPER = (255, 224, 163)
AMBER = (240, 187, 112)
TEXT = (241, 229, 206)
TEXT_MUTE = (148, 166, 174)


def blank():
    return Image.new("RGBA", (1280, 720), (0, 0, 0, 0))


def pixel_text(canvas, text, font_path, src_size, scale, rect, color, shadow=None, glyph_gap=0, weight=0):
    """小字号栅格化后按整数倍最近邻放大，得到点阵像素字；rect = (x, y, w, h) 居中区。"""
    font = ImageFont.truetype(font_path, src_size)
    if weight > 0:
        font.set_variation_by_axes([weight])
    rx, ry, rw, rh = rect
    cw = int(math.ceil(font.getlength(text))) + glyph_gap * max(0, len(text) - 1)
    ch = src_size + 6
    tmp = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    td = ImageDraw.Draw(tmp)
    if shadow is not None:
        td.text((1, -1), text, font=font, fill=(*shadow, 220))
    if glyph_gap > 0:
        cx = 0
        for c in text:
            td.text((cx, -2), c, font=font, fill=(*color, 255))
            cx += font.getlength(c) + glyph_gap
    else:
        td.text((0, -2), text, font=font, fill=(*color, 255))
    big = tmp.resize((cw * scale, ch * scale), Image.Resampling.NEAREST)
    x = rx + (rw - big.width) // 2
    y = ry + (rh - big.height) // 2
    canvas.alpha_composite(big, (x, y))


def main():
    bg = Image.open(BG).convert("RGBA")
    zoom = max(1280 / bg.width, 720 / bg.height)
    sw, sh = round(bg.width * zoom), round(bg.height * zoom)
    bg = bg.resize((sw, sh), Image.Resampling.NEAREST)
    canvas = bg.crop(((sw - 1280) // 2, (sh - 720) // 2,
                      (sw - 1280) // 2 + 1280, (sh - 720) // 2 + 720))

    # 与 title_stage.gd 完全一致的雨线 / 压暗 / 底部渐暗
    atm = blank()
    d = ImageDraw.Draw(atm)
    for i in range(20):
        x = (i * 139) % 1280
        y = (i * 63) % 720
        d.line((x, y, x - 2, y + 12), fill=(184, 219, 225, 26), width=1)
    d.rectangle((0, 0, 1280, 720), fill=(8, 15, 23, 20))
    for i in range(10):
        t = i / 9.0
        y0 = int(720 * (0.68 + t * 0.32))
        d.rectangle((0, y0, 1280, min(720, y0 + 29)), fill=(8, 15, 23, int(20 + t * 56)))
    canvas = Image.alpha_composite(canvas, atm)

    ui = blank()
    serif = os.path.join(FONTS, "NotoSerifSC-VF.ttf")  # 可变字重宋体
    sans = os.path.join(FONTS, "msyh.ttc")

    # 标题：19px 粗宋体(Weight 700) ×3 = 57px，3×3 像素块，字距 3px×3 = 9px；不加阴影
    pixel_text(ui, "春风若有怜花意", serif, 19, 3, (120, 84, 1040, 78),
               PAPER, shadow=None, glyph_gap=3, weight=700)

    # 原版金色细线 Rule (598,172)-(682,174)
    d = ImageDraw.Draw(ui)
    d.rectangle((598, 172, 682, 173), fill=(*AMBER, 220))

    # 副标题：7px 雅黑 ×2 = 14px，2×2 像素块
    pixel_text(ui, "杂货铺  ·  山那边", sans, 7, 2, (340, 184, 600, 26), TEXT)

    # 菜单：原版居中竖排，10px 雅黑 ×2 = 20px，2×2 像素块
    menu = [("开始游戏", True), ("设置", False), ("退出游戏", False)]
    for i, (label, focused) in enumerate(menu):
        y = 476 + i * 56
        pixel_text(ui, label, sans, 10, 2, (556, y, 168, 40),
                   PAPER if focused else TEXT)

    canvas = Image.alpha_composite(canvas, ui)
    canvas.convert("RGB").save(OUT, quality=95)
    print("WROTE", OUT, canvas.size)


if __name__ == "__main__":
    main()
