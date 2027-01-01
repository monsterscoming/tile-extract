#!/usr/bin/env python3
"""定式占地 → 推荐工作区档位核对。

两张表：
1) 每条定式的占位外框（含定式自带的墙/引力墙）与「+1 格隔离带」后的工作区。
2) 现有房间的 内场（去掉外框墙）尺寸，以及各档内场能装下哪些定式。

运行：python zones.py
"""
import re
import glob
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import templates  # noqa: E402

# 内场档位：名字 -> (内场宽, 内场高, 对应外框)
TIERS = [
    ("XL 复合大厅", 14, 8, "16x10"),
    ("L 全定式场", 12, 8, "14x10"),
    ("M 标准场", 10, 6, "12x8"),
    ("S 小件场", 6, 4, "8x6"),
]


def footprint(t):
    rows = t["rows"]
    return max(len(r) for r in rows), len(rows)


def main():
    forms = [t for t in templates.T if t["kind"] != "anti"]

    print("== 1) 定式占地 / 工作区（外框 + 四边各 1 格隔离带）==")
    print(f"{'id':4} {'name':20} {'外框(w×h)':>10} {'隔离后':>8}")
    for t in forms:
        w, h = footprint(t)
        print(f"{t['id']:4} {t['name'][:18]:20} {f'{w}x{h}':>10} {f'{w+2}x{h+2}':>8}")

    print("\n== 2) 各档内场能装下的定式（只按外框 w<=W 且 h<=H）==")
    for name, W, H, outer in TIERS:
        fit = [t for t in forms if footprint(t)[0] <= W and footprint(t)[1] <= H]
        print(f"\n-- {name} 内场 {W}x{H}（外框 {outer}）: {len(fit)} 条")
        print("   " + ", ".join(f"{t['id']}({footprint(t)[0]}x{footprint(t)[1]})" for t in fit))
        # 动态类单独点名
        dyn = [t for t in fit if t["kind"] in ("dynamic", "combo")]
        print("   动态/组合: " + (", ".join(t["id"] for t in dyn) if dyn else "无"))

    print("\n== 3) 现有房间内场（去掉最外圈墙后）==")
    root = os.path.abspath(os.path.join(HERE, "..", ".."))
    for p in sorted(glob.glob(os.path.join(root, "core", "data", "*.tres"))):
        s = open(p, encoding="utf-8", errors="ignore").read()
        m = re.search(r'terrain = "(.*?)"\n(?=[a-z_]+ = |\[)', s, re.S)
        if not m:
            continue
        title = re.search(r'title = "(.*?)"', s)
        lines = m.group(1).split("\n")
        h, w = len(lines), len(lines[0])
        inner = f"{w-2}x{h-2}"
        tier = "?"
        for name, W, H, outer in TIERS:
            if w == W + 2 and h == H + 2:
                tier = name
        print(f"{os.path.basename(p):18} {title.group(1) if title else '':10} 全图 {w}x{h} 内场 {inner} -> {tier}")


if __name__ == "__main__":
    main()
