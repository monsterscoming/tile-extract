# -*- coding: utf-8 -*-
"""生成 v2「复古铆钉宝石风」9-slice UI 皮肤（assets/art/ui/*.png）。
只写 assets/art/ui/ 下的 PNG；运行：python tools/gen_ui_skin.py
色板与 docs/design/ui/generate_mockups.py / scenes/ui/pixel_ui.gd 保持同源。
"""
import os
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "assets", "art", "ui")
os.makedirs(OUT, exist_ok=True)

# ---------- 色板（= pixel_ui.gd 的 Color8 常量） ----------
OUTLINE = (10, 9, 7, 255)
PANEL_BG = (18, 17, 14, 255)        # #12110e
DARKER = (12, 12, 9, 255)           # #0c0c09
SOCKET = (30, 30, 24, 255)          # #1e1e18
PANEL_TOP = (26, 24, 19, 255)       # #1a1813
PANEL_HOVER = (40, 36, 28, 255)     # #28241c
PANEL_PRESS = (14, 13, 10, 255)     # #0e0d0a
DISABLED_BG = (21, 20, 17, 255)     # #151411
DISABLED_LINE = (48, 43, 34, 255)   # #302b22

GOLD_SPEC = (255, 255, 238, 255)
GOLD_HI = (255, 235, 160, 255)
GOLD = (227, 178, 86, 255)
GOLD_SH = (130, 92, 42, 255)
GOLD_DEEP = (74, 52, 24, 255)

CYAN_SPEC = (235, 255, 253, 255)
CYAN_HI = (190, 245, 244, 255)
CYAN = (101, 201, 212, 255)
CYAN_SH = (41, 117, 128, 255)


def new(w, h, color):
    return Image.new("RGBA", (w, h), color)


def save(im, name):
    path = os.path.join(OUT, name)
    im.save(path)
    return path


# ---------- 面板窗框 32×32（margin 6）：黑描边 → 双线浮雕 → 内凹黑线 → 四角铆钉 ----------
def panel_window():
    im = new(32, 32, PANEL_BG)
    px = im.load()
    W = H = 32
    for i in range(W):
        px[i, 0] = OUTLINE
        px[i, H - 1] = OUTLINE
        if 0 < i < W - 1:
            px[i, 1] = GOLD_HI
            px[i, 2] = GOLD
            px[i, H - 2] = GOLD_SH
            px[i, H - 3] = GOLD_DEEP
    for j in range(H):
        px[0, j] = OUTLINE
        px[W - 1, j] = OUTLINE
        if 0 < j < H - 1:
            px[1, j] = GOLD_HI
            px[2, j] = GOLD
            px[W - 2, j] = GOLD_SH
            px[W - 3, j] = GOLD_DEEP
    # 内凹黑线
    for i in range(3, W - 3):
        px[i, 3] = OUTLINE
        px[i, H - 4] = OUTLINE
    for j in range(3, H - 3):
        px[3, j] = OUTLINE
        px[W - 4, j] = OUTLINE
    # 四角铆钉：#ffffee 亮 + 内侧 #825c2a 暗
    for cx, cy in [(1, 1), (W - 3, 1), (1, H - 3), (W - 3, H - 3)]:
        px[cx, cy] = GOLD_SPEC
        px[cx + 1, cy + 1] = GOLD_SH
    px[2, 2] = GOLD_SH
    px[W - 4, 2] = GOLD_DEEP
    px[2, H - 4] = GOLD_DEEP
    px[W - 4, H - 4] = GOLD_DEEP
    return save(im, "panel_window.png")


# ---------- 按钮 24×24（margin 5）：黑描边 + 上高光/下暗面 + 四角铆钉 ----------
def button(name, bg, hi, lo, rivet, border=OUTLINE, rivets=True):
    im = new(24, 24, bg)
    px = im.load()
    W = H = 24
    for i in range(W):
        px[i, 0] = border
        px[i, H - 1] = border
        if 0 < i < W - 1:
            px[i, 1] = hi
            px[i, H - 2] = lo
    for j in range(H):
        px[0, j] = border
        px[W - 1, j] = border
        if 0 < j < H - 1:
            px[1, j] = hi
            px[W - 2, j] = lo
    if rivets:
        for cx, cy in [(2, 2), (W - 3, 2), (2, H - 3), (W - 3, H - 3)]:
            px[cx, cy] = rivet
            px[cx + 1, cy + 1] = GOLD_SH if rivet == GOLD_SPEC else rivet
    return save(im, name)


def button_focus():
    """焦点框：透明底 + 1px 金外框 + 四角最亮高光（叠在 normal 之上）。"""
    im = new(24, 24, (0, 0, 0, 0))
    px = im.load()
    W = H = 24
    for i in range(W):
        px[i, 0] = GOLD
        px[i, H - 1] = GOLD
    for j in range(H):
        px[0, j] = GOLD
        px[W - 1, j] = GOLD
    for cx, cy in [(0, 0), (W - 1, 0), (0, H - 1), (W - 1, H - 1)]:
        px[cx, cy] = GOLD_SPEC
    return save(im, "btn_focus.png")


# ---------- 导航标签 24×24（margin 5） ----------
def tab_hover():
    im = new(24, 24, (30, 28, 22, 255))
    px = im.load()
    W = H = 24
    for i in range(W):
        px[i, 0] = (60, 52, 38, 255)
        px[i, H - 1] = (40, 34, 24, 255)
        if 0 < i < W - 1:
            px[i, 1] = (76, 65, 48, 255)
    for j in range(H):
        px[0, j] = (60, 52, 38, 255)
        px[W - 1, j] = (40, 34, 24, 255)
    return save(im, "tab_hover.png")


def tab_selected():
    im = new(24, 24, (32, 28, 22, 255))
    px = im.load()
    W = H = 24
    for i in range(W):
        px[i, 0] = OUTLINE
        px[i, H - 1] = OUTLINE
        if 0 < i < W - 1:
            px[i, 1] = GOLD_SH
    for j in range(H):
        px[0, j] = OUTLINE
        px[W - 1, j] = OUTLINE
        if 0 < j < H - 1:
            px[1, j] = GOLD_SH
            px[W - 2, j] = GOLD_DEEP
    # 底部 3px 金底条（上 1px 最亮 + 下 1px 暗），下面留 1px 底再压 1px 黑线
    for i in range(2, W - 2):
        px[i, H - 4] = GOLD_HI
        px[i, H - 3] = GOLD
        px[i, H - 2] = GOLD_SH
    for cx, cy in [(2, 2), (W - 3, 2)]:
        px[cx, cy] = GOLD_SPEC
    return save(im, "tab_selected.png")


# ---------- 下拉箭头 7×5 ----------
def arrow_down():
    rows = [
        "OOOOOOO",
        "OHHHHDO",
        ".OHHDO.",
        "..OHO..",
        "...O...",
    ]
    pal = {"O": OUTLINE, "H": GOLD_HI, "D": GOLD_SH}
    im = new(7, 5, (0, 0, 0, 0))
    px = im.load()
    for y, row in enumerate(rows):
        for x, c in enumerate(row):
            if c in pal:
                px[x, y] = pal[c]
    return save(im, "arrow_down.png")


# ---------- 进度条 8×8（margin 2）：底槽 + 青色切面填充 ----------
def progress():
    bg = new(8, 8, SOCKET)
    px = bg.load()
    for i in range(8):
        px[i, 0] = OUTLINE
        px[i, 7] = OUTLINE
        px[0, i] = OUTLINE
        px[7, i] = OUTLINE
        px[i, 1] = DARKER
    save(bg, "progress_bg.png")

    fill = new(8, 8, (0, 0, 0, 0))
    px = fill.load()
    for i in range(1, 7):
        px[i, 1] = CYAN_HI
        px[i, 6] = CYAN_SH
        px[1, i] = CYAN_HI
        px[6, i] = CYAN_SH
    for y in range(2, 6):
        for x in range(2, 6):
            px[x, y] = CYAN
    px[1, 1] = CYAN_SPEC
    return save(fill, "progress_fill.png")


if __name__ == "__main__":
    print(panel_window())
    print(button("btn_normal.png", PANEL_TOP, GOLD_SH, GOLD_DEEP, GOLD_SPEC))
    print(button("btn_hover.png", PANEL_HOVER, GOLD_HI, GOLD_DEEP, GOLD_SPEC))
    print(button("btn_pressed.png", PANEL_PRESS, GOLD_DEEP, GOLD_SH, GOLD_HI))
    print(button("btn_disabled.png", DISABLED_BG, DISABLED_LINE, DISABLED_LINE, GOLD_SPEC, border=DISABLED_LINE, rivets=False))
    print(button_focus())
    print(button("btn_action_normal.png", GOLD, GOLD_HI, GOLD_SH, GOLD_SPEC))
    print(button("btn_action_hover.png", (247, 208, 122, 255), GOLD_SPEC, GOLD, GOLD_SPEC))
    print(button("btn_action_pressed.png", GOLD_SH, GOLD_DEEP, GOLD_HI, GOLD_HI))
    print(button("btn_action_disabled.png", DISABLED_BG, DISABLED_LINE, DISABLED_LINE, GOLD_SPEC, border=DISABLED_LINE, rivets=False))
    print(tab_hover())
    print(tab_selected())
    print(arrow_down())
    print(progress())
