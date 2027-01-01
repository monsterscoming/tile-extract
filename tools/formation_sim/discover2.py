#!/usr/bin/env python3
"""随机搜索：12×8（默认盘面）主角十字线随机配色，找 3/4 段自然连击的样例。"""
import random
import sim


def build(W, H, p, fill, row_wall=">", col_wall="v"):
    g = [["#" for _ in range(W)] for _ in range(H)]
    for y in range(1, H - 1):
        for x in range(1, W - 1):
            g[y][x] = "."
    g[p[1]][p[0]] = "@"
    g[p[1]][W - 1] = row_wall
    g[H - 1][p[0]] = col_wall
    for (x, y), ch in fill.items():
        g[y][x] = ch
    return ["".join(r) for r in g]


def main():
    random.seed(7)
    W, H = 12, 8
    p = (5, 3)
    row_cells = [(x, p[1]) for x in range(1, W - 1) if x != p[0]]
    col_cells = [(p[0], y) for y in range(1, H - 1) if y != p[1]]
    best = {}
    alph = "bop."
    for it in range(120000):
        fill = {c: random.choice(alph) for c in row_cells + col_cells}
        rows = build(W, H, p, fill)
        r = sim.move_and_resolve(rows)
        n = len(r["segs"])
        if n >= 3 and n not in best:
            best[n] = (rows, r)
            print("\n=== 找到 %d 段 ===" % n)
            for line in r["before"]:
                print("  " + line)
            print("  →".join(" combo%d %s %s" % (s["combo"], s["main"], s["counts"]) for s in r["segs"]), "能量", r["energy"])
            if 4 in best:
                break
    print("结果:", sorted(best))


if __name__ == "__main__":
    main()
