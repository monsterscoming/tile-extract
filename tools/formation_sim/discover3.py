#!/usr/bin/env python3
"""爬山搜索：在 12×8 十字盘上找 4 段自然连击（MAX_CHAIN=4 能否做满）。"""
import random
import sim

W, H = 12, 8
P = (5, 3)
ROW = [(x, P[1]) for x in range(1, W - 1) if x != P[0]]
COL = [(P[0], y) for y in range(1, H - 1) if y != P[1]]
CELLS = ROW + COL
ALPH = "bop."


def build(fill):
    g = [["." for _ in range(W)] for _ in range(H)]
    for y in range(1, H - 1):
        for x in range(1, W - 1):
            g[y][x] = "."
    g[P[1]][W - 1] = ">"
    g[H - 1][P[0]] = "v"
    g[P[1]][P[0]] = "@"
    for (x, y), ch in fill.items():
        g[y][x] = ch
    return ["".join(r) for r in g]


def score(fill):
    r = sim.move_and_resolve(build(fill))
    return len(r["segs"]), r["energy"], r


def main():
    random.seed(1)
    best = (0, 0, None, None)
    for restart in range(400):
        fill = {c: random.choice(ALPH) for c in CELLS}
        cur = score(fill)
        for step in range(400):
            c = random.choice(CELLS)
            old = fill[c]
            fill[c] = random.choice([a for a in ALPH if a != old])
            new = score(fill)
            if (new[0], new[1]) >= (cur[0], cur[1]):
                cur = new
            else:
                fill[c] = old
            if (cur[0], cur[1]) > (best[0], best[1]):
                best = (cur[0], cur[1], dict(fill), cur[2])
        if best[0] >= 4:
            break
    print("best chain=%d energy=%d (restart %d)" % (best[0], best[1], restart))
    if best[3]:
        r = best[3]
        for line in r["before"]:
            print("  " + line)
        print("  ".join("c%d %s %s" % (s["combo"], s["main"], s["counts"]) for s in r["segs"]))


if __name__ == "__main__":
    main()
