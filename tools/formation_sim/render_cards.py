#!/usr/bin/env python3
"""把 templates.py 的 28 条定式渲染成 PNG 图卡（docs/design/formation_cards/）。
用法：python render_cards.py
每张卡：编号/名称/类型/尺寸 + 盘面（动态含结算前后对比）+ 收益标签 + 图例。
颜色取自 core/data/battle_catalog.gd 的蓝/橙/紫。
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sim
from templates import T
from sim import CN

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "docs", "design", "formation_cards"))
os.makedirs(OUT, exist_ok=True)

FONT_REG = "C:/Windows/Fonts/msyh.ttc"
FONT_BOLD = "C:/Windows/Fonts/msyhbd.ttc"
_fonts = {}


def F(size, bold=False):
    key = (size, bold)
    if key not in _fonts:
        _fonts[key] = ImageFont.truetype(FONT_BOLD if bold else FONT_REG, size)
    return _fonts[key]


# 配色
CARD_W = 1000
PAD = 44
BG_CARD = "#121925"
BG_INNER = "#0D121A"
BORDER = "#26344A"
TEXT = "#E9EFF8"
SUB = "#93A5BE"
FAINT = "#6B7D95"
COL = {"blue": "#54A3FF", "orange": "#FF9438", "purple": "#B873FF"}
CELL_EMPTY = "#172030"
CELL_EMPTY_LINE = "#212E42"
CELL_WALL = "#0A0E15"
CELL_WALL_LINE = "#2A3648"
LAVA = "#D9542B"
WATER = "#1F4E8F"
SWAMP = "#2E5A43"
FIRE = "#B93A1E"
CHEST = "#7A5326"
GRAV_BG = "#1C3347"
GRAV_FG = "#5FD0FF"
GRAV_LINE = "#2F4E67"
PLAYER_BG = "#F5F8FC"
PLAYER_FG = "#0B1220"

KIND_LABEL = {
    "static": ("静态", "#3B82F6"),
    "dynamic": ("动态", "#F59E0B"),
    "combo": ("组合技", "#A855F7"),
    "anti": ("反例", "#94A3B8"),
}
G_ALIAS = {"A06": "G01", "A07": "G02", "A08": "G03"}
G_DESC = {"A06": "引力小件", "A07": "引力小件", "A08": "引力小件"}


def hex_to_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def blend(c1, c2, t):
    a, b = hex_to_rgb(c1), hex_to_rgb(c2)
    return tuple(int(a[i] * (1 - t) + b[i] * t) for i in range(3))


def rr(d, box, r, fill=None, outline=None, width=1):
    d.rounded_rectangle(box, radius=r, fill=fill, outline=outline, width=width)


def draw_cell(d, x, y, s, ch, small=False):
    """在 (x,y) 画一格，s=格子边长。"""
    r = max(2, int(s * 0.17))
    box = [x, y, x + s, y + s]
    if ch == ".":
        rr(d, box, r, fill=CELL_EMPTY, outline=CELL_EMPTY_LINE, width=1)
        return
    if ch == "#":
        rr(d, box, r, fill=CELL_WALL, outline=CELL_WALL_LINE, width=1)
        # 内点省略
        return
    if ch == "X":
        rr(d, box, r, fill=CHEST, outline=blend(CHEST, "#FFFFFF", 0.25), width=1)
        if not small:
            d.text((x + s / 2, y + s / 2), "箱", font=F(int(s * 0.42), True), fill="#FFE7C2", anchor="mm")
        return
    if ch in "L~%F":
        fill = {"L": LAVA, "~": WATER, "%": SWAMP, "F": FIRE}[ch]
        txt = {"L": "岩", "~": "水", "%": "沼", "F": "火"}[ch]
        rr(d, box, r, fill=fill, outline=blend(fill, "#FFFFFF", 0.28), width=1)
        if not small:
            d.text((x + s / 2, y + s / 2), txt, font=F(int(s * 0.40), True), fill="#FFF3E4", anchor="mm")
        return
    if ch in "v^<>":
        rr(d, box, r, fill=GRAV_BG, outline=GRAV_LINE, width=2)
        cx, cy = x + s / 2, y + s / 2
        hw = s * 0.26  # 箭头半宽/半高
        shaft = s * 0.09
        if ch == ">":
            pts = [(cx - hw, cy - shaft), (cx + hw * 0.15, cy - shaft), (cx + hw * 0.15, cy - hw),
                   (cx + hw * 0.85, cy), (cx + hw * 0.15, cy + hw), (cx + hw * 0.15, cy + shaft),
                   (cx - hw, cy + shaft)]
        elif ch == "<":
            pts = [(cx + hw, cy - shaft), (cx - hw * 0.15, cy - shaft), (cx - hw * 0.15, cy - hw),
                   (cx - hw * 0.85, cy), (cx - hw * 0.15, cy + hw), (cx - hw * 0.15, cy + shaft),
                   (cx + hw, cy + shaft)]
        elif ch == "v":
            pts = [(cx - shaft, cy - hw), (cx - shaft, cy + hw * 0.15), (cx - hw, cy + hw * 0.15),
                   (cx, cy + hw * 0.85), (cx + hw, cy + hw * 0.15), (cx + shaft, cy + hw * 0.15),
                   (cx + shaft, cy - hw)]
        else:  # ^
            pts = [(cx - shaft, cy + hw), (cx - shaft, cy - hw * 0.15), (cx - hw, cy - hw * 0.15),
                   (cx, cy - hw * 0.85), (cx + hw, cy - hw * 0.15), (cx + shaft, cy - hw * 0.15),
                   (cx + shaft, cy + hw)]
        d.polygon(pts, fill=GRAV_FG)
        return
    if ch == "@":
        rr(d, box, r, fill="#1B2A3D", outline="#F5C451", width=max(2, int(s * 0.055)))
        cx, cy = x + s / 2, y + s / 2
        rad = s * 0.30
        d.ellipse([cx - rad, cy - rad, cx + rad, cy + rad], fill=PLAYER_BG)
        if not small:
            d.text((cx, cy + s * 0.01), "我", font=F(int(s * 0.34), True), fill=PLAYER_FG, anchor="mm")
        return
    # 色块类
    if ch in "bopBOP123":
        color = sim.GLYPH[ch]
        base = COL[color]
        if ch in "BOP":  # 污染
            fill = blend(base, "#1B1B1F", 0.48)
            rr(d, box, r, fill=fill, outline="#E5EAF2", width=max(2, int(s * 0.05)))
            if not small:
                d.text((x + s / 2, y + s / 2), "污", font=F(int(s * 0.40), True), fill="#F4F7FB", anchor="mm")
            return
        if ch in "123":  # 传送门
            rr(d, box, r, fill=base, outline=blend(base, "#0B1220", 0.35), width=1)
            cx, cy = x + s / 2, y + s / 2
            rad = s * 0.33
            d.ellipse([cx - rad, cy - rad, cx + rad, cy + rad], outline="#FFFFFF", width=max(2, int(s * 0.07)))
            if not small:
                d.text((cx, cy + s * 0.01), "门", font=F(int(s * 0.36), True), fill="#0B1420", anchor="mm")
            return
        # 普通色块
        rr(d, box, r, fill=base, outline=blend(base, "#0B1220", 0.30), width=1)
        # 顶部高光
        d.rounded_rectangle([x + s * 0.10, y + s * 0.07, x + s * 0.90, y + s * 0.22],
                            radius=max(1, int(s * 0.06)), fill=blend(base, "#FFFFFF", 0.25))
        if not small:
            d.text((x + s / 2, y + s * 0.56), CN[color], font=F(int(s * 0.42), True),
                   fill="#08111F", anchor="mm")
        return
    # 兜底
    rr(d, box, r, fill=CELL_EMPTY, outline=CELL_EMPTY_LINE, width=1)


def panel_size(rows, cell):
    w = len(rows[0])
    h = len(rows)
    gap = max(3, cell // 12)
    return w * cell + (w - 1) * gap, h * cell + (h - 1) * gap, gap


def draw_board(d, rows, x, y, cell):
    gap = max(3, cell // 12)
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            draw_cell(d, x + i * (cell + gap), y + j * (cell + gap), cell, ch)


# ───────────────────────── 每条定式的面板 / 标签 / 讲解 ─────────────────────────

def build_panels(t):
    tid, rows = t["id"], t["rows"]
    if t.get("settle") is not None:
        b = sim.Board(rows)
        before = b.render()
        sim.settle_gravity(b)
        after = b.render()
        if tid == "A06":
            return [{"rows": before, "cap": "结算前"}, {"rows": after, "cap": "引力结算后：吸力抵消，原地不动"}]
        if tid == "A07":
            return [{"rows": before, "cap": "结算前"}, {"rows": after, "cap": "引力结算后：块停在岩浆上方"}]
        if tid == "A08":
            return [{"rows": before, "cap": "结算前（v 墙在最底行）"},
                    {"rows": after, "cap": "结算后：10 格内被吸，11 格不动"}]
    if tid == "D04":
        r = sim.move_and_resolve(rows)
        board = r["board"].copy()
        board.player = (2, 2)
        sim.resolve_at(board, (2, 2))
        return [
            {"rows": r["before"], "cap": "① 站 A：竖 3 橙 → +3"},
            {"rows": r["after"], "cap": "② 余波重排：4 蓝贴到 (2,2) 右侧"},
            {"rows": board.render(), "cap": "③ 上走到 B：横 4 蓝 → +4"},
        ]
    if t["kind"] in ("dynamic",):
        r = sim.move_and_resolve(rows)
        cap2 = " → ".join("%s%d" % (CN[s["main"]], sum(s["counts"].values())) for s in r["segs"])
        return [{"rows": r["before"], "cap": "开局（@ = 落点）"},
                {"rows": r["after"], "cap": "连击结算后：" + cap2}]
    if tid == "D05":
        return [{"rows": rows, "cap": "传送落点 G2 的摆法（@ = 落到 G2 的主角）"}]
    if t["kind"] == "anti":
        return [{"rows": rows, "cap": "摆成这样不成立（无四消）"}]
    return [{"rows": rows, "cap": "摆法（@ = 主角落点）"}]


def build_chips(t):
    tid, rows = t["id"], t["rows"]
    W, H = len(rows[0]), len(rows)
    chips = []
    if t.get("settle") is not None:
        b = sim.Board(rows)
        res = sim.settle_gravity(b)
        chips.append("引力结算：不动" if res["moved"] == 0 else "引力结算：%d 块移动" % res["moved"])
        chips.append("尺寸 %d×%d" % (W, H))
        return chips
    r = sim.move_and_resolve(rows)
    segs = r["segs"]
    if segs:
        chips.append("连击 " + " → ".join("%s%d" % (CN[s["main"]], sum(s["counts"].values())) for s in segs))
        chips.append(("第 1 拍能量 %d" % r["energy"]) if t.get("two_step") else ("能量 %d" % r["energy"]))
        chips.append("主色 " + CN[segs[-1]["main"]])
        if r["drag"]:
            chips.append("滞重 %d" % r["drag"])
        portals = sum(s["portals"] for s in segs)
        if portals:
            chips.append("开 %d 扇门%s" % (portals, "（连通）" if portals >= 2 else ""))
    else:
        chips.append("无四消")
    for (bpos, bexp) in t.get("two_step", []):
        board = r["board"].copy()
        board.player = bpos
        segs2, energy2, _ = sim.resolve_at(board, bpos)
        chips.append("第 2 拍 " + " → ".join("%s%d(+%d)" % (CN[s["main"]], sum(s["counts"].values()), energy2) for s in segs2))
    if tid == "D05":
        chips.append("需 G1 已连通")
    chips.append("尺寸 %d×%d" % (W, H))
    return chips


def build_caption(t):
    tid, rows = t["id"], t["rows"]
    W, H = len(rows[0]), len(rows)
    kind = t["kind"]
    label, _ = KIND_LABEL[kind]
    if tid in G_ALIAS:
        label = "%s / %s" % (label, G_DESC[tid])
    return label, "%d×%d" % (W, H)


# ───────────────────────── 渲染 ─────────────────────────

def chip_rows(draw, chips, max_w):
    rows, cur, cur_w = [], [], 0
    for text in chips:
        f = F(20, True)
        tw = d_text_w(draw, text, f)
        w = tw + 30
        if cur and cur_w + w + 10 > max_w:
            rows.append(cur)
            cur, cur_w = [], 0
        cur.append((text, w))
        cur_w += w + 10
    if cur:
        rows.append(cur)
    return rows


def d_text_w(draw, text, font):
    b = draw.textbbox((0, 0), text, font=font)
    return b[2] - b[0]


def text_w(text, size, bold=False):
    f = F(size, bold)
    b = f.getbbox(text)
    return b[2] - b[0]


def choose_layout(panels):
    n = len(panels)
    max_w = max(len(p["rows"][0]) for p in panels)
    max_h = max(len(p["rows"]) for p in panels)
    content_w = CARD_W - 2 * PAD
    # 单面板
    if n == 1:
        cell = min(66, content_w // max_w, 720 // max_h)
        return "h", cell
    # 尝试横排：每条泳道宽 = max(盘面宽, 说明宽)
    for cell in range(min(64, 720 // max_h), 39, -2):
        lanes = []
        for p in panels:
            pw = panel_size(p["rows"], cell)[0]
            lanes.append(max(pw, text_w(p["cap"], 19) + 12))
        if sum(lanes) + 44 * (n - 1) <= content_w:
            return "h", cell
    # 竖排
    cell = min(62, content_w // max_w, 620 // max_h)
    return "v", cell


def render_card(t):
    panels = build_panels(t)
    chips = build_chips(t)
    kind_label, size_label = build_caption(t)
    _, accent = KIND_LABEL[t["kind"]]
    layout, cell = choose_layout(panels)

    # 先算面板尺寸
    dims = [panel_size(p["rows"], cell) for p in panels]
    caption_h = 34
    gap_between = 44 if layout == "h" else 30

    if layout == "h":
        lanes = [max(d[0], text_w(p["cap"], 19) + 12) for p, d in zip(panels, dims)]
        panel_area_w = sum(lanes) + gap_between * (len(panels) - 1)
        panel_area_h = max(d[1] for d in dims) + caption_h + 8
    else:
        lanes = None
        panel_area_w = max(d[0] for d in dims)
        panel_area_h = sum(d[1] + caption_h + 30 for d in dims) - 30

    # 临时画布量 chips 高度
    tmp = Image.new("RGBA", (CARD_W, 10), (0, 0, 0, 0))
    td = ImageDraw.Draw(tmp)
    crows = chip_rows(td, chips, CARD_W - 2 * PAD)
    chips_h = len(crows) * 40 + max(0, len(crows) - 1) * 10

    header_h = 104
    legend_h = 34
    total_h = 34 + header_h + 18 + panel_area_h + 26 + chips_h + 22 + legend_h + 28

    img = Image.new("RGBA", (CARD_W, total_h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rr(d, [0, 0, CARD_W - 1, total_h - 1], 22, fill=BG_CARD, outline=BORDER, width=2)

    # ── 头部
    y = 34
    tid = t["id"]
    name = t["name"]
    # 编号徽章
    badge_f = F(24, True)
    bw = max(74, d_text_w(d, tid, badge_f) + 30)
    rr(d, [PAD, y + 8, PAD + bw, y + 54], 12, fill=accent)
    d.text((PAD + bw / 2, y + 31), tid, font=badge_f, fill="#08111C", anchor="mm")
    # 标题
    title_f = F(34, True)
    d.text((PAD + bw + 16, y + 30), name, font=title_f, fill=TEXT, anchor="lm")
    # 右侧类型/尺寸
    right = "%s   %s" % (kind_label, size_label)
    d.text((CARD_W - PAD, y + 31), right, font=F(21), fill=SUB, anchor="rm")
    # 分隔线
    d.line([PAD, y + header_h - 4, CARD_W - PAD, y + header_h - 4], fill="#1F2C3F", width=2)

    # ── 面板区
    py = y + header_h + 18
    if layout == "h":
        total_pw = sum(lanes) + gap_between * (len(panels) - 1)
        px = (CARD_W - total_pw) // 2
        for idx, (p, (pw, ph, _)) in enumerate(zip(panels, dims)):
            lane = lanes[idx]
            cx = px + lane / 2
            draw_board(d, p["rows"], int(round(cx - pw / 2)), py, cell)
            d.text((cx, py + ph + 20), p["cap"], font=F(19), fill=SUB, anchor="mm")
            if idx < len(panels) - 1:
                d.text((px + lane + gap_between / 2, py + ph / 2), "→", font=F(26, True),
                       fill="#5C7EA3", anchor="mm")
            px += lane + gap_between
    else:
        cy = py
        for idx, (p, (pw, ph, _)) in enumerate(zip(panels, dims)):
            px = (CARD_W - pw) // 2
            draw_board(d, p["rows"], px, cy, cell)
            d.text((CARD_W / 2, cy + ph + 16), p["cap"], font=F(19), fill=SUB, anchor="mm")
            if idx < len(panels) - 1:
                d.text((CARD_W / 2, cy + ph + caption_h + 12), "↓", font=F(19, True),
                       fill="#5C7EA3", anchor="mm")
            cy += ph + caption_h + 30

    # ── 收益标签
    cy = y + header_h + 18 + panel_area_h + 26
    for row in crows:
        cx = PAD
        for text, w in row:
            rr(d, [cx, cy, cx + w, cy + 38], 19, fill="#1A2536", outline="#2D3E56", width=1)
            d.text((cx + w / 2, cy + 19), text, font=F(20, True), fill="#DCE7F6", anchor="mm")
            cx += w + 10
        cy += 50

    # ── 图例
    ly = total_h - 28 - legend_h + 4
    lx = PAD
    lf = F(15)
    items = [("b", "蓝"), ("o", "橙"), ("p", "紫"), ("B", "污染"), ("1", "传送门"), ("@", "主角落点")]
    for ch, label in items:
        s = 22
        draw_cell(d, lx, ly + 2, s, ch, small=True)
        lx += s + 6
        d.text((lx, ly + 13), label, font=lf, fill=FAINT, anchor="lm")
        lx += d_text_w(d, label, lf) + 16
    # 引力墙 + 墙
    s = 22
    draw_cell(d, lx, ly + 2, s, ">", small=True)
    lx += s + 6
    d.text((lx, ly + 13), "引力墙（箭头=吸力方向）", font=lf, fill=FAINT, anchor="lm")
    lx += d_text_w(d, "引力墙（箭头=吸力方向）", lf) + 16
    draw_cell(d, lx, ly + 2, s, "#", small=True)
    lx += s + 6
    d.text((lx, ly + 13), "墙", font=lf, fill=FAINT, anchor="lm")

    path = os.path.join(OUT, "%s.png" % tid)
    img.save(path)
    return path


if __name__ == "__main__":
    made = []
    for t in T:
        made.append(render_card(t))
    print("rendered %d cards -> %s" % (len(made), OUT))
    for p in made:
        print("  ", os.path.basename(p))
