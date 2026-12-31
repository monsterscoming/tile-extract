# -*- coding: utf-8 -*-
"""标题页「场景嵌入式招牌」基准图（v1）：在真实 title.png 上按 title_screen_spec.md 合成。
只生成 docs/design/ui/title_mockup_v1.png，不改动任何游戏资源。
运行：py docs/design/ui/generate_title_mockup.py
"""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(os.path.dirname(__file__), "title_mockup_v1.png")
E = os.path.join(ROOT, "assets", "art", "yunling", "enamel")
HUD = os.path.join(ROOT, "assets", "art", "yunling", "hud", "shift.png")
BG = os.path.join(ROOT, "assets", "art", "yunling", "pawnshop", "title.png")
FONTS = "C:/Windows/Fonts"

# enamel.lua 16 色（与 PixelUI.ENAMEL_* 一一对应）
INK = (8, 15, 23)
DEEP = (17, 27, 33)
EDGE = (70, 83, 102)
AMBER = (240, 187, 112)
PAPER = (255, 224, 163)
SEAL = (163, 72, 52)
RAIN = (184, 219, 225)
TEXT = (241, 229, 206)
TEXT_SUB = (184, 201, 208)
TEXT_MUTE = (148, 166, 174)


def rgba(c, a=255):
    return (*c, a)


def blank():
    return Image.new("RGBA", (1280, 720), (0, 0, 0, 0))


def nine_slice(path, w, h, margin):
    """按 Godot StyleBoxTexture 的 texture_margin 做最近邻 9-slice。"""
    src = Image.open(path).convert("RGBA")
    sw, sh = src.size
    m = margin
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    pieces = [
        (0, 0, m, m, 0, 0, m, m),
        (m, 0, sw - m, m, m, 0, w - m, m),
        (sw - m, 0, sw, m, w - m, 0, w, m),
        (0, m, m, sh - m, 0, m, m, h - m),
        (m, m, sw - m, sh - m, m, m, w - m, h - m),
        (sw - m, m, sw, sh - m, w - m, m, w, h - m),
        (0, sh - m, m, sh, 0, h - m, m, h),
        (m, sh - m, sw - m, sh, m, h - m, w - m, h),
        (sw - m, sh - m, sw, sh, w - m, h - m, w, h),
    ]
    for x0, y0, x1, y1, dx0, dy0, dx1, dy1 in pieces:
        tile = src.crop((x0, y0, x1, y1))
        tw, th = dx1 - dx0, dy1 - dy0
        if tw > 0 and th > 0:
            out.paste(tile.resize((tw, th), Image.Resampling.NEAREST), (dx0, dy0))
    return out


def main():
    bg = Image.open(BG).convert("RGBA")
    zoom = max(1280 / bg.width, 720 / bg.height)
    sw, sh = round(bg.width * zoom), round(bg.height * zoom)
    bg = bg.resize((sw, sh), Image.Resampling.NEAREST)
    canvas = bg.crop(((sw - 1280) // 2, (sh - 720) // 2,
                      (sw - 1280) // 2 + 1280, (sh - 720) // 2 + 720))

    # 1) 氛围层：当铺窗暖光呼吸 + 雨线 + 全屏压暗 + 底部渐变 + 前景像素阶梯暗角
    atm = blank()
    d = ImageDraw.Draw(atm)
    d.rectangle((1080, 340, 1240, 520), fill=rgba(AMBER, 14))
    d.rectangle((1110, 370, 1210, 490), fill=rgba(AMBER, 20))
    for i in range(20):
        x = (i * 139) % 1280
        y = (i * 63) % 720
        d.line((x, y, x - 2, y + 12), fill=rgba(RAIN, 26), width=1)
    d.rectangle((0, 0, 1280, 720), fill=rgba(INK, 20))
    for i in range(10):
        t = i / 9.0
        y0 = int(720 * (0.68 + t * 0.32))
        d.rectangle((0, y0, 1280, min(720, y0 + 29)), fill=rgba(INK, int(20 + t * 56)))
    for i in range(4):
        d.rectangle((0, 0, 144 - i * 32, 144 - i * 32), fill=rgba(INK, 22))
        d.rectangle((0, 720 - (144 - i * 32), 144 - i * 32, 720), fill=rgba(INK, 22))
    canvas = Image.alpha_composite(canvas, atm)

    # 2) 标题招牌 (120, 72, 640, 108) + 副标题纸条 (140, 188, 320, 32)
    ui = blank()
    d = ImageDraw.Draw(ui)
    tx, ty, tw, th = 120, 72, 640, 108
    d.rectangle((tx + 3, ty + 3, tx + tw + 3, ty + th + 3), fill=rgba(INK, 220))
    d.rectangle((tx, ty, tx + tw - 1, ty + th - 1), fill=rgba(DEEP, 220))
    d.rectangle((tx, ty, tx + tw - 1, ty + th - 1), outline=rgba(EDGE, 255), width=1)
    d.line((tx + 1, ty + 1, tx + tw - 2, ty + 1), fill=rgba(PAPER, 255), width=1)
    d.line((tx + 1, ty + 1, tx + 1, ty + th - 2), fill=rgba(PAPER, 255), width=1)
    d.rectangle((tx + 8, ty + 8, tx + 15, ty + 15), fill=rgba(SEAL, 255))
    d.rectangle((tx + 8, ty + 8, tx + 9, ty + 8), fill=rgba(PAPER, 255))

    title_font = ImageFont.truetype(os.path.join(FONTS, "NotoSerifSC-VF.ttf"), 56)
    chars = "春风若有怜花意"
    spacing = 10
    widths = [title_font.getlength(c) for c in chars]
    total = sum(widths) + spacing * (len(chars) - 1)
    cx = tx + (tw - total) / 2
    for c, cw in zip(chars, widths):
        d.text((cx, ty + 20), c, font=title_font, fill=rgba(PAPER, 255))
        cx += cw + spacing

    sx, sy, sw2, sh2 = 140, 188, 320, 32
    d.rectangle((sx, sy, sx + sw2 - 1, sy + sh2 - 1), fill=rgba(DEEP, 184))
    d.rectangle((sx, sy, sx + sw2 - 1, sy + sh2 - 1), outline=rgba(EDGE, 255), width=1)
    sub_font = ImageFont.truetype(os.path.join(FONTS, "msyh.ttc"), 16)
    sub = "杂货铺  ·  山那边"
    sub_w = sub_font.getlength(sub)
    d.text((sx + (sw2 - sub_w) / 2, sy + 6), sub, font=sub_font, fill=rgba(TEXT_SUB, 255))
    canvas = Image.alpha_composite(canvas, ui)

    # 3) 菜单底板 (96, 412, 272, 208) — 真实 panel_window.png 9-slice
    mx, my, mw, mh = 96, 412, 272, 208
    canvas.alpha_composite(nine_slice(os.path.join(E, "panel_window.png"), mw, mh, 6), (mx, my))

    # 4) 菜单按钮 ×3 (112, 432+i*60, 240, 48) — 真实 btn_* 9-slice + shift.png 图标
    menu_font = ImageFont.truetype(os.path.join(FONTS, "msyh.ttc"), 18)
    key_font = ImageFont.truetype(os.path.join(FONTS, "msyh.ttc"), 12)
    items = [
        ("开始游戏", "Enter", (64, 16), True),   # shift.png 行1列4 visit
        ("设置", "S", (16, 16), False),          # shift.png 行1列1 menu
        ("退出游戏", "Esc", (64, 48), False),    # shift.png 行3列4 return
    ]
    sheet = Image.open(HUD).convert("RGBA")
    for i, (label, key, ico, hover) in enumerate(items):
        bx, by, bw, bh = 112, 432 + i * 60, 240, 48
        skin = "btn_hover.png" if hover else "btn_normal.png"
        canvas.alpha_composite(nine_slice(os.path.join(E, skin), bw, bh, 5), (bx, by))
        canvas.alpha_composite(sheet.crop((ico[0], ico[1], ico[0] + 16, ico[1] + 16)),
                               (bx + 16, by + 16))

    menu = blank()
    d = ImageDraw.Draw(menu)
    for i, (label, key, ico, hover) in enumerate(items):
        bx, by, bw, bh = 112, 432 + i * 60, 240, 48
        if hover:
            d.rectangle((bx + 1, by + 2, bx + 3, by + bh - 3), fill=rgba(AMBER, 255))
        ink = PAPER if hover else TEXT
        d.text((bx + 44, by + 12), label, font=menu_font, fill=rgba(ink, 255))
        kw = key_font.getlength(key)
        d.text((bx + bw - 16 - kw, by + 17), key, font=key_font, fill=rgba(TEXT_MUTE, 255))
    foot = "v1.5  ·  云岭"
    d.text((1240 - key_font.getlength(foot), 676), foot, font=key_font, fill=rgba(TEXT_MUTE, 255))
    canvas = Image.alpha_composite(canvas, menu)

    canvas.convert("RGB").save(OUT, quality=95)
    print("WROTE", OUT, canvas.size)


if __name__ == "__main__":
    main()
