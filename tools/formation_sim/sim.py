#!/usr/bin/env python3
"""四消定式模拟器 —— BattleSystem.find_player_matches / clear_and_settle_matches /
settle_gravity / MovePlayerCommand._resolve_matches 的 1:1 移植，用于复算 docs/design/formation_patterns.md
里的每一条定式。

图例：
  b/o/p 普通色块（蓝/橙/紫）    B/O/P 污染色块（同色，清掉不产能、挂滞重 2 回合）
  1/2/3 传送门色块（蓝/橙/紫，按行序两两配对）   # 墙   v ^ < > 引力墙（箭头=吸力方向）
  L 岩浆（=墙）   X 死亡宝箱占位（=障碍）   ~ 水域   % 沼泽   F 火（动态地形，挡滑落）
  @ 主角（万能格）   . 空格（可走、无色）
"""
from __future__ import annotations

COLOR_ORDER = ["blue", "orange", "purple"]
CN = {"blue": "蓝", "orange": "橙", "purple": "紫"}
GLYPH = {"b": "blue", "o": "orange", "p": "purple", "B": "blue", "O": "orange", "P": "purple", "1": "blue", "2": "orange", "3": "purple"}
PULL = {"v": (0, 1), "^": (0, -1), "<": (-1, 0), ">": (1, 0)}
GRAVITY_RANGE = 10
MAX_CHAIN = 4
ENERGY_MAX = 10
PENALTY_TURNS = 2
STATUS_MAX = 6
TERRAIN_CHARS = {"~": "water", "%": "swamp", "L": "lava", "F": "fire"}


class Board:
    def __init__(self, rows):
        rows = [r for r in rows]
        w = len(rows[0])
        assert all(len(r) == w for r in rows), "rows must be equal width"
        self.rows = rows
        self.W, self.H = w, len(rows)
        self.walls, self.grav, self.terrain, self.charge = set(), {}, {}, {}
        self.penalty, self.portal, self.open_ports, self.chests = set(), {}, set(), set()
        self.player = None
        portal_cells = []
        for y, row in enumerate(rows):
            for x, ch in enumerate(row):
                p = (x, y)
                if ch == "#":
                    self.walls.add(p)
                elif ch in PULL:
                    self.walls.add(p)
                    self.grav[p] = ch
                elif ch == "X":
                    self.chests.add(p)
                elif ch in "^~%LF":
                    pass
                elif ch == "." :
                    pass
                elif ch == "@":
                    self.player = p
                elif ch in GLYPH:
                    self.charge[p] = GLYPH[ch]
                    if ch in "BOP":
                        self.penalty.add(p)
                    if ch in "123":
                        portal_cells.append(p)
                else:
                    raise ValueError("unknown glyph %r at %s" % (ch, p))
                if ch in TERRAIN_CHARS:
                    self.terrain[p] = TERRAIN_CHARS[ch]
        # 传送门按行序两两配对
        portal_cells.sort(key=lambda c: (c[1], c[0]))
        for i, c in enumerate(portal_cells):
            self.portal[c] = i // 2

    def inb(self, p):
        return 0 <= p[0] < self.W and 0 <= p[1] < self.H

    def blocked(self, p):
        return p in self.walls or p in self.chests

    def tile(self, p):
        return self.charge.get(p, "")

    def terrain_at(self, p):
        return self.terrain.get(p, "")

    def render(self):
        out = []
        for y in range(self.H):
            line = ""
            for x in range(self.W):
                p = (x, y)
                if self.player == p:
                    ch = "@"
                elif p in self.grav:
                    ch = self.grav[p]
                elif p in self.walls:
                    ch = "L" if self.terrain_at(p) == "lava" else "#"
                elif p in self.chests:
                    ch = "X"
                elif self.tile(p):
                    col = self.tile(p)
                    if p in self.penalty:
                        ch = {"blue": "B", "orange": "O", "purple": "P"}[col]
                    elif p in self.portal:
                        ch = {"blue": "1", "orange": "2", "purple": "3"}[col]
                    else:
                        ch = {"blue": "b", "orange": "o", "purple": "p"}[col]
                elif self.terrain_at(p):
                    ch = {"water": "~", "swamp": "%", "fire": "F", "lava": "L"}[self.terrain_at(p)]
                else:
                    ch = "."
                line += ch
            out.append(line)
        return out

    def copy(self):
        b = Board(list(self.rows))
        b.walls, b.grav, b.terrain, b.charge = set(self.walls), dict(self.grav), dict(self.terrain), dict(self.charge)
        b.penalty, b.portal, b.open_ports, b.chests = set(self.penalty), dict(self.portal), set(self.open_ports), set(self.chests)
        b.player = self.player
        return b


def find_player_matches(b: Board, pos):
    out = {}
    if not b.inb(pos) or b.blocked(pos):
        return out
    for color in COLOR_ORDER:
        cells = []
        for axis in ((1, 0), (0, 1)):
            run = []
            for sign in (-1, 1):
                cur = (pos[0] + axis[0] * sign, pos[1] + axis[1] * sign)
                while b.inb(cur) and not b.blocked(cur) and b.tile(cur) == color:
                    run.append(cur)
                    cur = (cur[0] + axis[0] * sign, cur[1] + axis[1] * sign)
            if len(run) < 3:
                continue
            for c in run:
                if c not in cells:
                    cells.append(c)
        if len(cells) >= 3:
            out[color] = cells
    return out


def gravity_pull_for(b: Board, pos, walls):
    best, best_pull = 0, (0, 0)
    for anchor, pull in walls:
        dx, dy = pos[0] - anchor[0], pos[1] - anchor[1]
        if pull[0] != 0:
            if dy != 0 or dx * pull[0] >= 0:
                continue
            dist = abs(dx)
        else:
            if dx != 0 or dy * pull[1] >= 0:
                continue
            dist = abs(dy)
        if dist < 1 or dist > GRAVITY_RANGE:
            continue
        if best == 0 or dist < best:
            best, best_pull = dist, pull
        elif dist == best:
            best_pull = (0, 0)
    return best_pull


def settle_gravity(b: Board):
    walls = [(p, PULL[k]) for p, k in b.grav.items()]
    if not walls:
        return {"moves": [], "moved": 0}
    origin = {p: p for p in b.charge}
    max_rounds = b.W + b.H + 4
    rounds, changed = 0, True
    while changed and rounds < max_rounds:
        changed = False
        rounds += 1
        for pos in sorted(b.charge.keys(), key=lambda c: (c[1], c[0])):
            color = b.tile(pos)
            if color == "":
                continue
            pull = gravity_pull_for(b, pos, walls)
            if pull == (0, 0):
                continue
            to = (pos[0] + pull[0], pos[1] + pull[1])
            if not b.inb(to) or b.blocked(to) or b.terrain_at(to) != "":
                continue
            if b.tile(to) != "":
                continue
            src = origin.get(pos, pos)
            del b.charge[pos]
            b.charge[to] = color
            # 污染 / 未开门标记跟着色块走
            if pos in b.penalty:
                b.penalty.discard(pos)
                b.penalty.add(to)
            if pos in b.portal:
                b.portal[to] = b.portal.pop(pos)
            if pos in origin:
                del origin[pos]
            origin[to] = src
            changed = True
    moves = []
    for to_pos, color in b.charge.items():
        src = origin.get(to_pos, to_pos)
        if src != to_pos:
            moves.append({"from": src, "to": to_pos, "color": color})
    return {"moves": moves, "moved": len(moves)}


def clear_and_settle(b: Board, matches, player_pos):
    cleared = {player_pos: True}
    color_counts = {}
    main_color = ""
    best = -1
    for color in COLOR_ORDER:
        if color not in matches:
            continue
        cells = matches[color]
        color_counts[color] = len(cells)
        if len(cells) > best:
            best = len(cells)
            main_color = color
        for c in cells:
            cleared[c] = True
    cleared_tiles = max(0, len(cleared) - 1)
    penalty_cells, portal_cells = [], []
    for cell in cleared:
        if cell in b.penalty:
            penalty_cells.append(cell)
        if cell in b.portal and cell not in b.open_ports:
            portal_cells.append(cell)
        b.charge.pop(cell, None)
        b.penalty.discard(cell)
        if cell in b.portal:
            b.open_ports.add(cell)
    penalty_cells.sort(key=lambda c: (c[1], c[0]))
    portal_cells.sort(key=lambda c: (c[1], c[0]))
    settled = settle_gravity(b)
    return {
        "cleared": cleared_tiles,
        "reward_tiles": max(0, cleared_tiles - len(penalty_cells)),
        "main_color": main_color,
        "color_counts": color_counts,
        "cleared_cells": sorted(cleared.keys(), key=lambda c: (c[1], c[0])),
        "penalty_cells": penalty_cells,
        "portal_cells": portal_cells,
        "moves": settled["moves"],
    }


def resolve_at(b: Board, at):
    """一次落地结算（含自然连击，最多 MAX_CHAIN 段）。返回 (segments, energy, drag)。"""
    segs, energy, drag = [], 0, 0
    for combo in range(1, MAX_CHAIN + 1):
        matches = find_player_matches(b, at)
        if not matches:
            break
        res = clear_and_settle(b, matches, at)
        gain = res["reward_tiles"]
        energy = min(ENERGY_MAX, energy + gain)
        drag = min(STATUS_MAX, drag + PENALTY_TURNS * len(res["penalty_cells"]))
        segs.append({
            "combo": combo, "counts": res["color_counts"], "main": res["main_color"],
            "cleared": res["cleared"], "gain": gain, "penalty": len(res["penalty_cells"]),
            "portals": len(res["portal_cells"]), "moves": res["moves"], "cells": res["cleared_cells"],
        })
    return segs, energy, drag


def move_and_resolve(rows, at=None, portal_dest=None):
    """把主角放到 at（默认 @ 位置）后做一次落地结算。返回 summary。"""
    b = Board(rows)
    if at is not None:
        b.player = at
    at = b.player
    if portal_dest is not None:
        at = portal_dest
        b.player = at
    before = b.render()
    segs, energy, drag = resolve_at(b, at)
    return {"before": before, "after": b.render(), "segs": segs, "energy": energy, "drag": drag, "board": b}


def fmt(rows):
    return "\n".join(rows)


if __name__ == "__main__":
    # 自检 1：作者 test_battle_logic.gd 的自然连击用例（应 2 段：橙 3 → 蓝 3，能量 6）
    rows = [
        "#######",
        "##o####",
        "#bpb.b>",
        "##o####",
        "##o####",
        "#######",
    ]
    b = Board(rows)
    b.charge.pop((2, 2), None)  # 主角落在原来 p 格上
    segs, energy, drag = resolve_at(b, (2, 2))
    assert len(segs) == 2, segs
    assert segs[0]["main"] == "orange" and segs[0]["cleared"] == 3, segs[0]
    assert segs[1]["main"] == "blue" and segs[1]["cleared"] == 3, segs[1]
    assert energy == 6, energy
    print("selftest 1 OK: 橙3 -> 蓝3, energy=6")

    # 自检 2：静态直三（端点）→ 3 格、+3 能量、主色蓝
    r = move_and_resolve(["@bbb"])
    assert len(r["segs"]) == 1 and r["segs"][0]["counts"] == {"blue": 3} and r["energy"] == 3, r["segs"]
    print("selftest 2 OK:", r["segs"][0]["counts"], "energy", r["energy"])

    # 自检 3：污染格不产能、挂滞重；主色并列按蓝>橙>紫
    # 自检 3：两侧颜色不同各自计数（蓝 2 不成立）；污染格不产能、挂滞重
    r = move_and_resolve(["bb@o.", "..p..", "..p.."])
    assert r["segs"] == [], r["segs"]
    r = move_and_resolve(["bb@ooo", "..p...", "..p..."])
    assert r["segs"][0]["counts"] == {"orange": 3}, r["segs"]
    r = move_and_resolve(["bB@b"])
    assert r["segs"][0]["counts"] == {"blue": 3} and r["energy"] == 2 and r["drag"] == 2, r
    print("selftest 3 OK")
