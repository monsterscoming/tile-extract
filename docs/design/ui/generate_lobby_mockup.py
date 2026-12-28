# -*- coding: utf-8 -*-
"""大厅 / 菜单 UI 评审配图：v2「复古铆钉宝石风」大厅首页复刻 + 控件状态规格。
只生成 docs/design/ui/*.png，不改动任何游戏资源。
运行：python docs/design/ui/generate_lobby_mockup.py
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
# 复用战斗棋盘 v2 评审脚本的同一套色板与浮雕函数，保证两张评审图是同一语言
from generate_mockups import (  # noqa: E402
    OUTLINE, BG_PANEL, DARKER, SOCKET,
    GOLD_SPEC, GOLD_HI, GOLD, GOLD_SH, GOLD_DEEP,
    CYAN_SPEC, CYAN_HI, CYAN, CYAN_SH,
    drop_shadow, scale_nearest, build_face_right,
)

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT_DIR = os.path.dirname(os.path.abspath(__file__))
SAFEHOUSE = os.path.join(ROOT, "assets", "art", "lobby", "safehouse.png")

# ---------- v2 大厅扩展色（与战斗 v2 同源） ----------
TEXT = (240, 230, 210, 255)       # 米白主文字
TEXT_SUB = (184, 169, 140, 255)   # 次级说明
TEXT_MUTE = (125, 113, 89, 255)   # 弱提示 / 底部日志
PANEL_TOP = (26, 24, 19, 255)     # 按钮 / 条底
PANEL_HOVER = (40, 36, 28, 255)
PANEL_PRESS = (14, 13, 10, 255)
DISABLED_BG = (21, 20, 17, 255)
DISABLED_LINE = (48, 43, 34, 255)
BAR_BACK = (30, 30, 24, 255)
BAR_TRACK = (52, 45, 33, 255)

FONT_REG = "C:/Windows/Fonts/msyh.ttc"
FONT_BOLD = "C:/Windows/Fonts/msyhbd.ttc"
_font_cache = {}


def font(size, bold=False):
    key = (size, bold)
    if key not in _font_cache:
        _font_cache[key] = ImageFont.truetype(FONT_BOLD if bold else FONT_REG, size)
    return _font_cache[key]


# ---------- 3×5 像素数字（与 pixel_ui.gd 的 DIGIT_GLYPHS 同规格） ----------
DIGIT = {
    "0": ["###", "#.#", "#.#", "#.#", "###"],
    "1": ["..#", "..#", "..#", "..#", "..#"],
    "2": ["###", "..#", "###", "#..", "###"],
    "3": ["###", "..#", "###", "..#", "###"],
    "4": ["#.#", "#.#", "###", "..#", "..#"],
    "5": ["###", "#..", "###", "..#", "###"],
    "6": ["###", "#..", "###", "#.#", "###"],
    "7": ["###", "..#", "..#", "..#", "..#"],
    "8": ["###", "#.#", "###", "#.#", "###"],
    "9": ["###", "#.#", "###", "..#", "###"],
    "/": ["..#", "..#", ".#.", "#..", "#.."],
}


def text_w(text, f):
    box = f.getbbox(text)
    return box[2] - box[0]


def draw_pixel_number(im, x, y, text, scale=2, fill=GOLD_HI, shadow=None):
    """用 3×5 点阵画数字串（数字/斜杠之间 1px 间隔）。"""
    px = im.load()
    cx = x
    for ch in text:
        rows = DIGIT.get(ch)
        if rows is None:
            cx += 2 * scale
            continue
        for ry, row in enumerate(rows):
            for rx, c in enumerate(row):
                if c != "#":
                    continue
                for sy in range(scale):
                    for sx in range(scale):
                        px[cx + rx * scale + sx, y + ry * scale + sy] = fill
        cx += (3 + 1) * scale
    return cx


def diamond(im, cx, cy, r, hi=GOLD_HI, base=GOLD, sh=GOLD_SH):
    """像素菱形（信用/标记用的切面宝石）：r=半径像素。"""
    px = im.load()
    for dy in range(-r, r + 1):
        for dx in range(-(r - abs(dy)), (r - abs(dy)) + 1):
            c = base
            if dx + dy < 0:
                c = hi
            elif dx + dy > 0:
                c = sh
            px[cx + dx, cy + dy] = c
    px[cx - 1, cy - 1] = GOLD_SPEC


def draw_window(im, x, y, w, h, bg=BG_PANEL, hi=GOLD_HI, mid=GOLD, sh=GOLD_SH):
    """v2 窗框：1px 黑外描边 + 2px 浮雕内沿（高光/主色 与 暗面/深暗）+ 1px 内凹黑线 + 四角铆钉 + 1px 投影。"""
    d = ImageDraw.Draw(im)
    px = im.load()
    x1, y1 = x + w - 1, y + h - 1
    drop_shadow(im, x, y, w, h, offset=3, alpha=130)
    d.rectangle([x, y, x1, y1], fill=bg)
    d.rectangle([x, y, x1, y1], outline=OUTLINE)
    for xx in range(x + 1, x1):
        px[xx, y + 1] = hi
        px[xx, y + 2] = mid
        px[xx, y1 - 1] = sh
        px[xx, y1 - 2] = GOLD_DEEP
    for yy in range(y + 1, y1):
        px[x + 1, yy] = hi
        px[x + 2, yy] = mid
        px[x1 - 1, yy] = sh
        px[x1 - 2, yy] = GOLD_DEEP
    d.rectangle([x + 3, y + 3, x1 - 3, y1 - 3], outline=OUTLINE)
    for cx, cy in [(x + 1, y + 1), (x1 - 2, y + 1), (x + 1, y1 - 2), (x1 - 2, y1 - 2)]:
        px[cx, cy] = GOLD_SPEC
        px[cx + 1, cy + 1] = GOLD_SH
    # 铆钉右下暗点，让角部像一颗凸起的金属钉
    px[x + 2, y + 2] = GOLD_SH
    px[x1 - 3, y + 2] = GOLD_DEEP
    px[x + 2, y1 - 3] = GOLD_DEEP
    px[x1 - 3, y1 - 3] = GOLD_DEEP


def draw_btn(im, x, y, w, h, label, kind="normal", size=15, bold=False):
    """v2 按钮：黑描边 + 上高光/下暗面双线 + 四角铆钉；pressed 做反向浮雕 + 文字下沉 1px。"""
    d = ImageDraw.Draw(im)
    px = im.load()
    x1, y1 = x + w - 1, y + h - 1
    if kind == "action":
        base, hi, lo, fontc = GOLD, GOLD_HI, GOLD_SH, (28, 21, 10, 255)
        if kind == "action_hover":
            base, hi, lo, fontc = GOLD_HI, GOLD_SPEC, GOLD, (28, 21, 10, 255)
    if kind in ("normal", "hover", "pressed", "focus", "disabled", "action", "action_hover", "action_pressed"):
        if kind == "normal":
            base, hi, lo, fontc = PANEL_TOP, GOLD_SH, GOLD_DEEP, TEXT
        elif kind == "hover":
            base, hi, lo, fontc = PANEL_HOVER, GOLD_HI, GOLD_DEEP, GOLD_HI
        elif kind == "pressed":
            base, hi, lo, fontc = PANEL_PRESS, GOLD_DEEP, GOLD_SH, GOLD
        elif kind == "focus":
            base, hi, lo, fontc = PANEL_TOP, GOLD_SH, GOLD_DEEP, TEXT
        elif kind == "disabled":
            base, hi, lo, fontc = DISABLED_BG, DISABLED_LINE, DISABLED_LINE, TEXT_MUTE
        elif kind == "action":
            base, hi, lo, fontc = GOLD, GOLD_HI, GOLD_SH, (28, 21, 10, 255)
        elif kind == "action_hover":
            base, hi, lo, fontc = (247, 208, 122, 255), GOLD_SPEC, GOLD, (28, 21, 10, 255)
        elif kind == "action_pressed":
            base, hi, lo, fontc = GOLD_SH, GOLD_DEEP, GOLD_HI, (255, 235, 175, 255)
    d.rectangle([x, y, x1, y1], fill=base)
    d.rectangle([x, y, x1, y1], outline=OUTLINE)
    for xx in range(x + 1, x1):
        px[xx, y + 1] = hi
        px[xx, y1 - 1] = lo
    for yy in range(y + 1, y1):
        px[x + 1, yy] = hi
        px[x1 - 1, yy] = lo
    # 四角铆钉
    if kind != "disabled":
        rivet = GOLD_SPEC if kind not in ("action_pressed",) else GOLD_HI
        for cx, cy in [(x + 2, y + 2), (x1 - 2, y + 2), (x + 2, y1 - 2), (x1 - 2, y1 - 2)]:
            px[cx, cy] = rivet if kind not in ("action", "action_hover") else GOLD_SPEC
            px[cx + 1, cy + 1] = GOLD_SH if kind not in ("action", "action_hover") else GOLD_SH
    if kind == "focus":
        d.rectangle([x - 1, y - 1, x1 + 1, y1 + 1], outline=GOLD)
        for cx, cy in [(x - 1, y - 1), (x1 + 1, y - 1), (x - 1, y1 + 1), (x1 + 1, y1 + 1)]:
            px[cx, cy] = GOLD_SPEC
    f = font(size, bold)
    tx = x + w // 2
    ty = y + h // 2 + (1 if kind in ("pressed",) else 0)
    d.text((tx, ty), label, font=f, fill=fontc, anchor="mm")
    return all


def draw_tab(im, x, y, w, h, label, state="normal"):
    """v2 标签页：选中 = 凹底 + 3px 金底条 + 四角铆钉；悬停仅提亮文字/底。"""
    d = ImageDraw.Draw(im)
    px = im.load()
    x1, y1 = x + w - 1, y + h - 1
    if state == "selected":
        d.rectangle([x, y, x1, y1], fill=(32, 28, 22, 255))
        d.rectangle([x, y, x1, y1], outline=OUTLINE)
        for xx in range(x + 1, x1):
            px[xx, y + 1] = GOLD_SH
        for yy in range(y + 1, y1):
            px[x + 1, yy] = GOLD_SH
            px[x1 - 1, yy] = GOLD_DEEP
        d.rectangle([x + 2, y1 - 3, x1 - 2, y1 - 2], fill=GOLD)
        for xx in range(x + 2, x1 - 1):
            px[xx, y1 - 3] = GOLD_HI
            px[xx, y1] = OUTLINE
        px[x + 2, y + 2] = GOLD_SPEC
        px[x1 - 2, y + 2] = GOLD_SPEC
        f = font(16, True)
        d.text((x + w // 2, y + h // 2 - 1), label, font=f, fill=GOLD_HI, anchor="mm")
        return
    base = (30, 28, 22, 255) if state == "hover" else None
    if base is not None:
        d.rectangle([x, y, x1, y1], fill=base)
        d.rectangle([x, y, x1, y1], outline=(60, 52, 38, 255))
    else:
        d.line([(x + 2, y1), (x1 - 2, y1)], fill=(58, 50, 37, 255))
    f = font(16, False)
    d.text((x + w // 2, y + h // 2), label, font=f, fill=TEXT if state == "hover" else TEXT_SUB, anchor="mm")


def draw_dropdown(im, x, y, w, h, label):
    d = ImageDraw.Draw(im)
    px = im.load()
    x1, y1 = x + w - 1, y + h - 1
    d.rectangle([x, y, x1, y1], fill=PANEL_TOP)
    d.rectangle([x, y, x1, y1], outline=OUTLINE)
    for xx in range(x + 1, x1):
        px[xx, y + 1] = GOLD_SH
        px[xx, y1 - 1] = GOLD_DEEP
    for yy in range(y + 1, y1):
        px[x + 1, yy] = GOLD_SH
        px[x1 - 1, yy] = GOLD_DEEP
    f = font(14)
    d.text((x + 14, y + h // 2), label, font=f, fill=TEXT, anchor="lm")
    # 右侧 7x7 像素下箭头
    ax, ay = x1 - 20, y + h // 2 - 3
    arrow = [
        "OOOOOOO",
        "OHHHHDO",
        ".OHHDO.",
        "..OHO..",
        "...O...",
    ]
    pal = {"O": OUTLINE, "H": GOLD_HI, "D": GOLD_SH}
    for ry, row in enumerate(arrow):
        for rx, c in enumerate(row):
            if c in pal:
                px[ax + rx, ay + ry] = pal[c]


def draw_progress(im, x, y, w, h, ratio):
    d = ImageDraw.Draw(im)
    px = im.load()
    d.rectangle([x, y, x + w - 1, y + h - 1], fill=BAR_BACK)
    d.rectangle([x, y, x + w - 1, y + h - 1], outline=OUTLINE)
    fw = max(0, int(round((w - 2) * max(0.0, min(1.0, ratio)))))
    for i in range(fw):
        xx = x + 1 + i
        px[xx, y + 1] = CYAN_HI
        px[xx, y + h - 2] = CYAN_SH
        for yy in range(y + 2, y + h - 2):
            px[xx, yy] = CYAN


def outlined_text(d, xy, text, f, fill, outline=OUTLINE, anchor="la", r=1):
    x, y = xy
    for dx in range(-r, r + 1):
        for dy in range(-r, r + 1):
            if dx == 0 and dy == 0:
                continue
            d.text((x + dx, y + dy), text, font=f, fill=outline, anchor=anchor)
    d.text((x, y), text, font=f, fill=fill, anchor=anchor)


# ---------- 大厅首页 mockup（1280×720，与游戏窗口同尺寸） ----------

MAP = [
    "#############",
    "#....#......#",
    "#.##.#.####.#",
    "#.#..#....#.#",
    "#.#.####.#..#",
    "#.......#...#",
    "#.#####.#.###",
    "#.....#.....#",
    "#############",
]


def build_lobby():
    W, H = 1280, 720
    bg = Image.open(SAFEHOUSE).convert("RGBA").resize((W, H), Image.LANCZOS)
    # 统一压暗一档（v2 暖黑，不再是青绿罩），让暖金 UI 立起来
    shade = Image.new("RGBA", (W, H), (10, 9, 7, 64))
    im = Image.alpha_composite(bg, shade)
    d = ImageDraw.Draw(im)
    px = im.load()

    # ---------- 顶栏 ----------
    d.rectangle([0, 0, W - 1, 53], fill=(14, 13, 10, 238))
    d.line([(0, 53), (W - 1, 53)], fill=OUTLINE)
    d.line([(0, 52), (W - 1, 52)], fill=GOLD_SH)
    for rx in (6, 22, W - 23, W - 7):
        px[rx, 52] = GOLD_SPEC

    # 品牌
    d.text((22, 4), "第六区", font=font(24, True), fill=TEXT)
    d.text((23, 39), "SECTOR 06  /  指挥终端", font=font(10), fill=TEXT_MUTE)

    # 标签页
    tabs = ["开始游戏", "仓库", "部门", "特勤处"]
    tx = 196
    for i, t in enumerate(tabs):
        if i == 0:
            draw_tab(im, tx, 10, 84, 32, t, "selected")
        else:
            draw_tab(im, tx, 10, 84, 32, t, "normal")
        tx += 90

    # 信用：像素菱形 + 3×5 像素数字（放大 2 倍）
    diamond(im, W - 232, 26, 6)
    draw_pixel_number(im, W - 218, 17, "1200", scale=2, fill=GOLD_HI)
    for dx in range(-2, 3):
        px[W - 218 + 4 * 2 * 4 + dx, 27] = GOLD_SPEC  # 小尾点，避免数字串读成孤立块

    draw_btn(im, W - 86, 11, 70, 30, "菜单 Esc", "normal", size=13)

    # ---------- 左栏 ----------
    diamond(im, 26, 108, 4)
    d.text((38, 99), "前沿据点  /  RELAY 06", font=font(13, True), fill=GOLD)
    titled = font(44, True)
    outlined_text(d, (22, 128), "归来，", titled, TEXT)
    outlined_text(d, (22, 186), "为了再次出发。", titled, TEXT)
    d.text((24, 252), "整理装备，接受委托。", font=font(15), fill=TEXT_SUB)
    d.text((24, 274), "封锁区的下一条路线由你决定。", font=font(15), fill=TEXT_SUB)

    # 当前追踪卡片
    cx, cy, cw, ch = 16, 400, 300, 158
    draw_window(im, cx, cy, cw, ch)
    diamond(im, cx + 24, cy + 26, 3)
    d.text((cx + 34, cy + 16), "当前追踪", font=font(13, True), fill=GOLD)
    d.text((cx + 20, cy + 44), "重新建立联系", font=font(23, True), fill=TEXT)
    d.text((cx + 20, cy + 84), "成功撤离一次 · 0 / 1", font=font(14), fill=TEXT_SUB)
    draw_btn(im, cx + 20, cy + 112, cw - 40, 32, "查看任务档案   →", "normal", size=14)

    # 底部干员名
    outlined_text(d, (W // 2, 626), "渡鸦", font(26, True), TEXT, anchor="ma")
    outlined_text(d, (W // 2, 662), "第 06 勘探队  /  外勤干员", font(12), TEXT_SUB, anchor="ma")

    # ---------- 右侧面板 A：出击配置 ----------
    ax, ay, aw, ah = 896, 100, 364, 190
    draw_window(im, ax, ay, aw, ah)
    diamond(im, ax + 24, ay + 26, 3)
    d.text((ax + 34, ay + 16), "出击配置", font=font(13, True), fill=GOLD)
    d.text((ax + 20, ay + 48), "折锋阔剑  /  蓄能背心  /  共振", font=font(15), fill=TEXT)
    d.text((ax + 20, ay + 78), "生命 120  ·  初始能量 6  ·  击杀回复", font=font(12), fill=TEXT_MUTE)
    draw_btn(im, ax + 20, ay + 118, aw - 40, 44, "进入仓库整备   →", "normal", size=15)

    # ---------- 右侧面板 B：行动地点 ----------
    bx, by, bw, bh = 896, 306, 364, 352
    draw_window(im, bx, by, bw, bh)
    diamond(im, bx + 24, by + 26, 3)
    d.text((bx + 34, by + 16), "行动地点", font=font(13, True), fill=GOLD)
    draw_dropdown(im, bx + 20, by + 42, bw - 40, 36, "沉雾矿谷")

    # 小地图（像素块）
    mx, my, cell = bx + (bw - 13 * 10) // 2, by + 92, 10
    d.rectangle([mx - 5, my - 5, mx + 13 * cell + 4, my + 9 * cell + 4], fill=(16, 17, 13, 255))
    d.rectangle([mx - 5, my - 5, mx + 13 * cell + 4, my + 9 * cell + 4], outline=OUTLINE)
    d.rectangle([mx - 4, my - 4, mx + 13 * cell + 3, my + 9 * cell + 3], outline=(52, 45, 33, 255))
    for ry, row in enumerate(MAP):
        for rx, c in enumerate(row):
            col = (38, 39, 32, 255) if c == "#" else (131, 113, 69, 255)
            d.rectangle([mx + rx * cell, my + ry * cell, mx + rx * cell + cell - 1, my + ry * cell + cell - 1], fill=col)
    # 撤离点（青）与出生点（白）像素点
    d.rectangle([mx + 10 * cell + 3, my + 2 * cell + 3, mx + 10 * cell + 6, my + 2 * cell + 6], fill=(97, 255, 201, 255))
    d.rectangle([mx + 1 * cell + 3, my + 7 * cell + 3, mx + 1 * cell + 6, my + 7 * cell + 6], fill=(255, 255, 255, 255))

    d.text((bx + 20, by + 196), "44×28  ·  6 区域  ·  136 回合", font=font(14, True), fill=GOLD_HI)
    d.text((bx + 20, by + 224), "双层矿道 · 北线补给密集，南线绕行熔炉。", font=font(13), fill=TEXT_SUB)
    draw_progress(im, bx + 20, by + 256, bw - 40, 8, 0.62)
    d.text((bx + 20, by + 272), "行动准备  /  等级 06", font=font(12), fill=TEXT_MUTE)
    draw_btn(im, bx + 20, by + 296, bw - 40, 44, "行动准备   →", "action", size=16, bold=True)

    # 底部日志
    d.text((20, 700), "据点通讯在线  /  选择行动地点，准备出击。", font=font(11), fill=TEXT_MUTE)

    out = os.path.join(OUT_DIR, "lobby_mockup_v2.png")
    im.convert("RGB").save(out)
    return out


# ---------- 控件状态规格图 ----------

def build_controls():
    W, H = 1180, 640
    im = Image.new("RGBA", (W, H), (25, 24, 20, 255))
    d = ImageDraw.Draw(im)
    d.text((28, 18), "大厅 / 菜单 控件状态规范 v2（复古铆钉宝石风 · 与战斗棋盘同一套令牌）", font=font(18, True), fill=(232, 232, 224, 255))
    d.text((28, 46), "描边 #0a0907 · 牌面 #12110e · 金 #e3b256 / 高光 #ffeba0 / 暗面 #825c2a · 文字 #f0e6d2", font=font(12), fill=TEXT_SUB)

    lab = font(12)

    # 1) 普通按钮 5 态
    y = 96
    d.text((28, y - 22), "普通按钮 Button（normal / hover / pressed / focus / disabled）", font=font(13, True), fill=TEXT)
    xs = 200
    for i, (kind, name) in enumerate([("normal", "normal"), ("hover", "hover"), ("pressed", "pressed"), ("focus", "focus"), ("disabled", "disabled")]):
        x = 28 + i * (xs + 14)
        draw_btn(im, x, y, xs, 46, "进入仓库整备", kind, size=15)
        d.text((x + 2, y + 54), name, font=lab, fill=TEXT_MUTE)

    # 2) 主行动按钮 4 态
    y = 196
    d.text((28, y - 22), "主行动按钮 Action（一枚界面只放一个：确认出击 / 行动准备 / 接取任务 / 应用并保存）", font=font(13, True), fill=TEXT)
    for i, (kind, name) in enumerate([("action", "normal"), ("action_hover", "hover"), ("action_pressed", "pressed"), ("disabled", "disabled")]):
        x = 28 + i * (xs + 14)
        draw_btn(im, x, y, xs, 46, "行动准备   →", kind, size=16, bold=True)
        d.text((x + 2, y + 54), name, font=lab, fill=TEXT_MUTE)

    # 3) 标签页 3 态
    y = 296
    d.text((28, y - 22), "导航标签 Tab（顶部四个入口：开始游戏 / 仓库 / 部门 / 特勤处）", font=font(13, True), fill=TEXT)
    draw_tab(im, 28, y, 110, 36, "开始游戏", "normal")
    d.text((30, y + 44), "normal", font=lab, fill=TEXT_MUTE)
    draw_tab(im, 162, y, 110, 36, "仓库", "hover")
    d.text((164, y + 44), "hover", font=lab, fill=TEXT_MUTE)
    draw_tab(im, 296, y, 110, 36, "部门", "selected")
    d.text((298, y + 44), "selected（金底条 3px + 铆钉）", font=lab, fill=TEXT_MUTE)

    # 4) 面板窗框 + 下拉 + 进度条
    y = 392
    d.text((28, y - 24), "面板窗框 Panel / 下拉框 OptionButton / 进度条 ProgressBar", font=font(13, True), fill=TEXT)
    draw_window(im, 28, y, 330, 160)
    diamond(im, 52, y + 26, 3)
    d.text((62, y + 16), "行动地点", font=font(13, True), fill=GOLD)
    draw_dropdown(im, 48, y + 42, 290, 34, "沉雾矿谷")
    d.text((48, y + 90), "双层矿道 · 北线补给密集，南线绕行熔炉。", font=font(12), fill=TEXT_SUB)
    draw_progress(im, 48, y + 118, 290, 8, 0.62)
    d.text((30, y + 168), "窗框 = 2px 浮雕内沿 + 内凹黑线 + 四角铆钉 + 3px 投影", font=lab, fill=TEXT_MUTE)

    # 5) 像素数字 / 图标
    yy = 420
    d.text((420, yy - 28), "像素数字 3×5（放大 2 倍 = 6×10 显示）/ 像素菱形与指向标", font=font(13, True), fill=TEXT)
    draw_pixel_number(im, 420, yy, "0123456789", scale=2, fill=GOLD_HI)
    draw_pixel_number(im, 420, yy + 28, "1200  44/28  136", scale=2, fill=TEXT)
    diamond(im, 640, yy + 12, 6)
    # 指向标：11×11 金箭头（与战斗棋盘朝向标同一素材），四向旋转
    face = build_face_right()
    for i, rot in enumerate([None, Image.Transpose.ROTATE_270, Image.Transpose.ROTATE_180, Image.Transpose.ROTATE_90]):
        a = face if rot is None else face.transpose(rot)
        a = scale_nearest(a, 2)
        im.paste(a, (430 + i * 52, yy + 62), a)
    d.text((430, yy + 116), "→ 文本箭头也换成 7×7 像素字形", font=lab, fill=TEXT_MUTE)

    out = os.path.join(OUT_DIR, "lobby_controls_spec.png")
    im.convert("RGB").save(out)
    return out


if __name__ == "__main__":
    print(build_lobby())
    print(build_controls())
