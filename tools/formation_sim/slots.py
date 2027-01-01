#!/usr/bin/env python3
"""把 20 张定式卡映射到 6×6 模数槽（开放世界单图版，§8）。

工作区 = 静态定式外框四边 +1 格隔离带；动态定式自带墙框不加。
槽 = 工作区宽、高各自向上取整到 6 的倍数（最小 6）。

运行：python slots.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import templates  # noqa: E402

MOD = 6


def work_rect(t):
    rows = t["rows"]
    w = max(len(r) for r in rows)
    h = len(rows)
    if t["kind"] == "static":
        return w + 2, h + 2
    return w, h


def slot(w, h, mod=MOD):
    return max(mod, math.ceil(w / mod) * mod), max(mod, math.ceil(h / mod) * mod)


def main():
    forms = [t for t in templates.T if t["kind"] != "anti"]
    slots = {}
    for t in forms:
        w, h = work_rect(t)
        slots.setdefault(slot(w, h), []).append(t["id"])

    print(f"模数 {MOD}x{MOD} -> {len(slots)} 种槽尺寸")
    for (sw, sh), ids in sorted(slots.items(), key=lambda kv: (-kv[0][0] * kv[0][1], -kv[0][0])):
        units = (sw // MOD) * (sh // MOD)
        print(f"  {sw}x{sh} 占 {units} 格 ({sw // MOD}x{sh // MOD}): {', '.join(ids)}")

    print("\n逐条明细（外框 / 工作区 / 槽）:")
    bad = 0
    for t in forms:
        rows = t["rows"]
        fw, fh = max(len(r) for r in rows), len(rows)
        ww, wh = work_rect(t)
        sw, sh = slot(ww, wh)
        ok = sw >= ww and sh >= wh
        bad += 0 if ok else 1
        print(f"  {t['id']:4} {fw}x{fh} -> 工作区 {ww}x{wh} -> 槽 {sw}x{sh} {'OK' if ok else 'FAIL'}")
    print(f"\n{len(forms) - bad}/{len(forms)} 放得下")


if __name__ == "__main__":
    main()
