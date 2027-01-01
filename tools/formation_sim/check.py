#!/usr/bin/env python3
"""跑 templates.py 的每一条定式，断言期望并从模拟器输出结果表（Markdown）。
用法： python check.py            # 断言 + 汇总表
       python check.py -v         # 连盘面/结算回放一起打印
"""
import sys
import sim
from templates import T
from sim import CN

VERBOSE = "-v" in sys.argv
fails = []
rows_out = []


def segs_desc(segs):
    return " → ".join("%s%d" % (CN[s["main"]], sum(s["counts"].values())) for s in segs) or "—"


for t in T:
    tid, rows = t["id"], t["rows"]
    W, H = len(rows[0]), len(rows)
    if t.get("settle") is not None:
        b = sim.Board(rows)
        res = sim.settle_gravity(b)
        ok = res["moved"] == t["settle"]["moves"]
        rows_out.append((tid, t["name"], t["kind"], "%d×%d" % (W, H), "引力结算", "动 %d" % res["moved"], "—", "—",
                         "OK" if ok else "FAIL"))
        if not ok:
            fails.append((tid, "settle moves=%d want %s" % (res["moved"], t["settle"])))
        if VERBOSE:
            print("==", tid, t["name"])
            print(" before:", rows)
            print(" after :", b.render())
        continue
    r = sim.move_and_resolve(rows)
    segs = r["segs"]
    exp = t.get("expect", [])
    ok = len(segs) == len(exp)
    if ok:
        for got, want in zip(segs, exp):
            if got["main"] != want["main"] or got["counts"] != want["counts"]:
                ok = False
    if "energy" in t and r["energy"] != t["energy"]:
        ok = False
        fails.append((tid, "energy=%d want %d" % (r["energy"], t["energy"])))
    if "drag" in t and r["drag"] != t["drag"]:
        ok = False
        fails.append((tid, "drag=%d want %d" % (r["drag"], t["drag"])))
    portals = sum(s["portals"] for s in segs)
    if "portals" in t and portals != t["portals"]:
        ok = False
        fails.append((tid, "portals=%d want %d" % (portals, t["portals"])))
    if not ok:
        fails.append((tid, "segments got=%s want=%s" % ([s["counts"] for s in segs], [e["counts"] for e in exp])))
    cleared = sum(s["cleared"] for s in segs)
    rows_out.append((tid, t["name"], t["kind"], "%d×%d" % (W, H), segs_desc(segs), "清%d格" % cleared,
                     "能量%d" % r["energy"], ("滞重%d" % r["drag"]) if r["drag"] else "—", "OK" if ok else "FAIL"))
    if VERBOSE:
        print("==", tid, t["name"])
        print("\n".join("   " + x for x in r["before"]))
        print("   ↓", segs_desc(segs), "能量", r["energy"], "滞重", r["drag"])
        print("\n".join("   " + x for x in r["after"]))
    # 两拍定式
    for (bpos, bexp) in t.get("two_step", []):
        board = r["board"].copy()
        board.player = bpos
        segs2, energy2, drag2 = sim.resolve_at(board, bpos)
        ok2 = len(segs2) == len(bexp) and all(g["main"] == w["main"] and g["counts"] == w["counts"] for g, w in zip(segs2, bexp))
        rows_out.append((tid + "·2拍", t["name"] + "@B%s" % str(bpos), t["kind"], "%d×%d" % (W, H), segs_desc(segs2),
                         "清%d格" % sum(s["cleared"] for s in segs2), "能量%d" % energy2, "—", "OK" if ok2 else "FAIL"))
        if not ok2:
            fails.append((tid + "·2拍", "second move got=%s" % [s["counts"] for s in segs2]))
        if VERBOSE:
            print("   → 第二拍 @%s: %s" % (str(bpos), segs_desc(segs2)))

print("| 编号 | 名称 | 类型 | 尺寸 | 连击（主色×格数） | 收益 | 能量 | 其他 | 复算 |")
print("|---|---|---|---|---|---|---|---|---|")
for row in rows_out:
    print("| " + " | ".join(row) + " |")
print()
if fails:
    print("FAILED:")
    for f in fails:
        print("  ", f)
    sys.exit(1)
print("all %d templates passed (%d rows)" % (len(T), len(rows_out)))
