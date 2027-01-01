#!/usr/bin/env python3
"""穷举：7×7 十字盘（行有 > 墙、列有 v 墙，主角居中）上 8 个十字格全部配色组合 → 连击段数分布 / 最短样例。
仅用于发现与核对定式，不参与游戏。"""
from itertools import product
import sim

ALPH = ["b", "o", "p", "."]


def build(row_cells, col_cells):
    g = [["." for _ in range(7)] for _ in range(7)]
    for x in range(7):
        g[0][x] = g[6][x] = "#"
    for y in range(7):
        g[y][0] = g[y][6] = "#"
    g[3][6] = ">"  # 行墙（右侧，向左吸）→ 距离 d=3
    g[6][3] = "v"  # 列墙（下方，向上吸）→ 距离 d=3
    g[3][3] = "@"
    (g[3][1], g[3][2], g[3][4], g[3][5]) = row_cells
    (g[1][3], g[2][3], g[4][3], g[5][3]) = col_cells
    return ["".join(r) for r in g]


def main():
    dist = {}
    examples = {}
    for combo in product(ALPH, repeat=8):
        rows = build(combo[:4], combo[4:])
        r = sim.move_and_resolve(rows)
        n = len(r["segs"])
        dist[n] = dist.get(n, 0) + 1
        if n >= 2:
            sig = tuple((tuple(sorted(s["counts"].items())), s["main"]) for s in r["segs"])
            examples.setdefault(n, {}).setdefault(sig, rows)
    print("段数分布:", dict(sorted(dist.items())))
    for n in sorted(examples):
        print("\n=== %d 段连击：%d 种颜色签名 ===" % (n, len(examples[n])))
        for sig, rows in list(examples[n].items())[:12]:
            desc = " → ".join("%s%d" % (sim.CN[s[1]], sum(v for _, v in s[0])) for s in sig)
            print("  [%s]" % desc)
            for line in rows:
                print("    " + line)


if __name__ == "__main__":
    main()
